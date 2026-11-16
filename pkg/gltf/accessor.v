module gltf

import math
import x.json2

struct BufferView {
	buffer int
	offset int
	length int
	stride int
}

struct Reader {
mut:
	buffers   [][]u8
	views     []BufferView
	accessors []json2.Any
	decoded   []AccessorData
}

// AccessorData is a dense, normalized column in element-major order.
// f64 exactly represents all glTF integer components, including u32 indices.
pub struct AccessorData {
pub:
	count          int
	components     int
	component_type int
	kind           string
	normalized     bool
	values         []f64
	// Bounds are in source component units, before normalization.
	min []f64
	max []f64
}

fn boolean(o map[string]json2.Any, key string, default_value bool) !bool {
	v := o[key] or { return default_value }
	if v is bool {
		return v
	}
	return error('gltf: ${key} must be a boolean')
}

fn (r &Reader) view_bytes(index int) ![]u8 {
	check_index(index, r.views.len, 'bufferView')!
	v := r.views[index]
	return r.buffers[v.buffer][v.offset..v.offset + v.length].clone()
}

fn component_size(component int) !int {
	return match component {
		5120, 5121 { 1 }
		5122, 5123 { 2 }
		5125, 5126 { 4 }
		else { return error('gltf: invalid accessor componentType ${component}') }
	}
}

fn dimensions(kind string) !(int, int) {
	return match kind {
		'SCALAR' { 1, 1 }
		'VEC2' { 1, 2 }
		'VEC3' { 1, 3 }
		'VEC4' { 1, 4 }
		'MAT2' { 2, 2 }
		'MAT3' { 3, 3 }
		'MAT4' { 4, 4 }
		else { return error('gltf: invalid accessor type `${kind}`') }
	}
}

fn scalar(bytes []u8, offset int, component int, normalized bool) !f64 {
	mut v := f64(0)
	match component {
		5120 { v = f64(i8(bytes[offset])) }
		5121 { v = f64(bytes[offset]) }
		5122 { v = f64(i16(u16(bytes[offset]) | u16(bytes[offset + 1]) << 8)) }
		5123 { v = f64(u16(bytes[offset]) | u16(bytes[offset + 1]) << 8) }
		5125 { v = f64(le32(bytes, offset)) }
		5126 { v = f64(math.f32_from_bits(le32(bytes, offset))) }
		else { return error('gltf: invalid component type') }
	}
	if math.is_nan(v) || math.is_inf(v, 0) {
		return error('gltf: non-finite accessor value')
	}
	if normalized {
		v = match component {
			5120 { math.max(v / 127.0, -1.0) }
			5121 { v / 255.0 }
			5122 { math.max(v / 32767.0, -1.0) }
			5123 { v / 65535.0 }
			else { return error('gltf: normalized requires byte or short components') }
		}
	}
	return v
}

// column reads matrices with glTF's four-byte column padding, and strided
// attributes without unsafe pointer casts. All arithmetic is checked in i64.
fn (r &Reader) column(view int, offset int, count int, component int, columns int, rows int, normalized bool, packed bool) ![]f64 {
	check_index(view, r.views.len, 'accessor.bufferView')!
	v := r.views[view]
	size := component_size(component)!
	column_size := if columns > 1 { (rows * size + 3) / 4 * 4 } else { rows * size }
	element_size := columns * column_size
	stride := if v.stride == 0 { element_size } else { v.stride }
	if packed && v.stride != 0 {
		return error('gltf: sparse bufferViews must not have byteStride')
	}
	if offset < 0 || (v.offset + offset) % size != 0 || offset % size != 0
		|| (columns > 1 && (v.offset + offset) % 4 != 0)
		|| stride < element_size || stride % size != 0
		|| i64(offset) + i64(count - 1) * stride + element_size > v.length {
		return error('gltf: accessor exceeds bufferView or has invalid alignment/stride')
	}
	mut out := []f64{cap: count * columns * rows}
	for i in 0 .. count {
		for c in 0 .. columns {
			for row in 0 .. rows {
				p := v.offset + offset + i * stride + c * column_size + row * size
				out << scalar(r.buffers[v.buffer], p, component, normalized)!
			}
		}
	}
	return out
}

fn (r &Reader) vertex_column(index int) !AccessorData {
	a := r.read_accessor(index)!
	raw := object(r.accessors[index])!
	view := integer(raw, 'bufferView', -1)!
	if view != -1 {
		v := r.views[view]
		offset := integer(raw, 'byteOffset', 0)!
		size := component_size(a.component_type)!
		if (v.offset + offset) % 4 != 0
			|| (a.count > 1 && v.stride == 0 && a.components * size % 4 != 0) {
			return error('gltf: vertex attributes require four-byte alignment')
		}
	}
	return a
}

fn (r &Reader) nonvertex_column(index int) !AccessorData {
	a := r.read_accessor(index)!
	raw := object(r.accessors[index])!
	view := integer(raw, 'bufferView', -1)!
	if view != -1 && r.views[view].stride != 0 {
		return error('gltf: non-vertex accessors must not have byteStride')
	}
	return a
}

fn (r &Reader) read_accessor(index int) !AccessorData {
	check_index(index, r.accessors.len, 'accessor')!
	if index < r.decoded.len {
		return r.decoded[index]
	}
	a := object(r.accessors[index])!
	count := integer(a, 'count', -1)!
	component := integer(a, 'componentType', -1)!
	component_size(component)!
	kind := text(a, 'type', '')!
	columns, rows := dimensions(kind)!
	n := columns * rows
	// Bound allocations even for sparse-only, all-zero accessors. Applications
	// should partition larger assets; this reader never trusts JSON counts.
	if count < 1 || i64(count) * n > 16777216 {
		return error('gltf: accessor count outside supported allocation limit')
	}
	normalized := boolean(a, 'normalized', false)!
	if normalized && component !in [5120, 5121, 5122, 5123] {
		return error('gltf: invalid normalized componentType')
	}
	view := integer(a, 'bufferView', -1)!
	offset := integer(a, 'byteOffset', 0)!
	mut values := []f64{}
	if view == -1 {
		if offset != 0 {
			return error('gltf: accessor without bufferView cannot have byteOffset')
		}
		values = []f64{len: count * n}
	} else {
		values = r.column(view, offset, count, component, columns, rows, normalized, false)!
	}
	if sparse_value := a['sparse'] {
		s := object(sparse_value)!
		sparse_count := integer(s, 'count', -1)!
		if sparse_count < 1 || sparse_count > count {
			return error('gltf: invalid sparse count')
		}
		indices := object(s['indices'] or { return error('gltf: missing sparse indices') })!
		index_type := integer(indices, 'componentType', -1)!
		if index_type !in [5121, 5123, 5125] {
			return error('gltf: invalid sparse index componentType')
		}
		idx := r.column(integer(indices, 'bufferView', -1)!, integer(indices, 'byteOffset', 0)!,
			sparse_count, index_type, 1, 1, false, true)!
		sv := object(s['values'] or { return error('gltf: missing sparse values') })!
		replacements := r.column(integer(sv, 'bufferView', -1)!, integer(sv, 'byteOffset', 0)!,
			sparse_count, component, columns, rows, normalized, true)!
		mut previous := -1
		for i, value in idx {
			if value >= count || value <= previous {
				return error('gltf: sparse indices must be increasing and in range')
			}
			destination := int(value)
			for k in 0 .. n {
				values[destination * n + k] = replacements[i * n + k]
			}
			previous = destination
		}
	}
	min_values := accessor_bounds(a, 'min', n, component)!
	max_values := accessor_bounds(a, 'max', n, component)!
	if min_values.len != 0 && max_values.len != 0 {
		for i in 0 .. n {
			if min_values[i] > max_values[i] {
				return error('gltf: accessor min exceeds max')
			}
		}
	}
	for i, value in values {
		k := i % n
		if (min_values.len != 0 && value < decoded_bound(min_values[k], component, normalized))
			|| (max_values.len != 0 && value > decoded_bound(max_values[k], component, normalized)) {
			return error('gltf: accessor value outside declared bounds')
		}
	}
	return AccessorData{
		count:          count
		components:     n
		component_type: component
		kind:           kind
		normalized:     normalized
		values:         values
		min:            min_values
		max:            max_values
	}
}

fn decoded_bound(value f64, component int, normalized bool) f64 {
	if component == 5126 {
		return f64(f32(value))
	}
	if !normalized {
		return value
	}
	return match component {
		5120 { math.max(value / 127.0, -1.0) }
		5121 { value / 255.0 }
		5122 { math.max(value / 32767.0, -1.0) }
		5123 { value / 65535.0 }
		else { value }
	}
}

fn accessor_bounds(obj map[string]json2.Any, key string, n int, component int) ![]f64 {
	if key !in obj {
		return []f64{}
	}
	items := json_array(obj, key)!
	if items.len != n {
		return error('gltf: accessor ${key} has incorrect component count')
	}
	mut out := []f64{cap: n}
	for item in items {
		value := meta_number(item, 'accessor.${key}')!
		if component != 5126 {
			lo, hi := match component {
				5120 { f64(-128), f64(127) }
				5121 { f64(0), f64(255) }
				5122 { f64(-32768), f64(32767) }
				5123 { f64(0), f64(65535) }
				else { f64(0), f64(4294967295) }
			}
			if value < lo || value > hi || value != math.floor(value) {
				return error('gltf: accessor ${key} outside component range')
			}
		}
		out << value
	}
	return out
}
