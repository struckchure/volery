// Module mesh is Volery's counterpart of Bevy 0.20.1's `bevy_mesh`: the
// `Mesh` asset (topology, vertex attributes, indices), packed vertex
// buffers and their layouts, normals, and meshing of `volery.shape`
// primitives. Spec: docs/phases/phase-05-window-input-render-core.md.
module mesh

import volery.pkg.image
import volery.pkg.math
import volery.pkg.shape
import volery.pkg.transform

// PrimitiveTopology is how vertices form primitives (wgpu's
// `PrimitiveTopology`).
pub enum PrimitiveTopology {
	point_list
	line_list
	line_strip
	triangle_list
	triangle_strip
}

// MeshAttributeData is one attribute and its values.
pub struct MeshAttributeData {
pub:
	attribute MeshVertexAttribute
	values    VertexAttributeValues
}

// Mesh is a mesh asset (Bevy's `Mesh`). Attributes are kept sorted by id,
// as Bevy's `BTreeMap`, so packing order is the id order.
pub struct Mesh {
pub mut:
	primitive_topology PrimitiveTopology = .triangle_list
	asset_usage        image.RenderAssetUsages
	// final_aabb is set by `take_gpu_data` (Bevy keeps it once the data
	// moved to the render world).
	final_aabb ?shape.Aabb3d
	// morph_targets are the vertex displacements of each morph target,
	// target by target, vertex by vertex (Bevy's `morph_targets`), and
	// morph_target_names their names (Bevy's `morph_target_names`).
	morph_targets      []MorphAttributes
	morph_target_names []string
mut:
	attributes []MeshAttributeData
	indices    ?Indices
}

// set_morph_targets sets the displacements, `count_vertices()` per target
// (Bevy's `set_morph_targets`).
pub fn (mut m Mesh) set_morph_targets(targets []MorphAttributes) ! {
	vc := m.count_vertices()
	if vc > 0 && targets.len % vc != 0 {
		return error('morph targets: ${targets.len} displacements for ${vc} vertices')
	}
	if vc > 0 && targets.len / vc > max_morph_weights {
		return error('Bevy only supports up to ${max_morph_weights} morph targets (individual poses), tried to create a model with ${targets.len / vc} morph targets')
	}
	if vc * morph_component_count > max_morph_texture_width * max_morph_texture_width {
		return error('Too many vertex components in morph target, max is ${max_morph_texture_width * max_morph_texture_width}, got ${vc}×${morph_component_count} = ${vc * morph_component_count}')
	}
	m.morph_targets = targets.clone()
}

// has_morph_targets reports whether the mesh has morph targets.
pub fn (m &Mesh) has_morph_targets() bool {
	return m.morph_targets.len > 0
}

// morph_target_count is the number of morph targets.
pub fn (m &Mesh) morph_target_count() int {
	vc := m.count_vertices()
	return if vc == 0 { 0 } else { m.morph_targets.len / vc }
}

// set_morph_target_names names the targets (Bevy's `set_morph_target_names`).
pub fn (mut m Mesh) set_morph_target_names(names []string) {
	m.morph_target_names = names.clone()
}

// Mesh.new returns an empty mesh.
pub fn Mesh.new(topology PrimitiveTopology, usage image.RenderAssetUsages) Mesh {
	return Mesh{
		primitive_topology: topology
		asset_usage:        usage
	}
}

// try_insert_attribute sets attribute `attr` to `values`, failing when the
// format differs from the attribute's (Bevy panics).
pub fn (mut m Mesh) try_insert_attribute(attr MeshVertexAttribute, values VertexAttributeValues) ! {
	if values.format != attr.format {
		return error('Failed to insert attribute. Invalid attribute format for ${attr.name}. Given format is ${values.format} but expected ${attr.format}')
	}
	d := MeshAttributeData{attr, values}
	for i, a in m.attributes {
		if a.attribute.id == attr.id {
			m.attributes[i] = d
			return
		}
		if a.attribute.id > attr.id {
			m.attributes.insert(i, d)
			return
		}
	}
	m.attributes << d
}

// insert_attribute sets attribute `attr` to `values`; it panics when the
// format differs from the attribute's, as Bevy does.
pub fn (mut m Mesh) insert_attribute(attr MeshVertexAttribute, values VertexAttributeValues) {
	m.try_insert_attribute(attr, values) or { panic(err) }
}

// with_inserted_attribute returns the mesh with attribute `attr` set.
pub fn (m Mesh) with_inserted_attribute(attr MeshVertexAttribute, values VertexAttributeValues) Mesh {
	mut out := m
	out.attributes = m.attributes.clone()
	out.insert_attribute(attr, values)
	return out
}

// remove_attribute removes attribute `id` and returns its values.
pub fn (mut m Mesh) remove_attribute(id MeshVertexAttributeId) ?VertexAttributeValues {
	for i, a in m.attributes {
		if a.attribute.id == id {
			m.attributes.delete(i)
			return a.values
		}
	}
	return none
}

// contains_attribute reports whether the mesh has attribute `id`.
pub fn (m &Mesh) contains_attribute(id MeshVertexAttributeId) bool {
	for a in m.attributes {
		if a.attribute.id == id {
			return true
		}
	}
	return false
}

// attribute returns the values of attribute `attr`.
pub fn (m &Mesh) attribute(attr MeshVertexAttribute) ?VertexAttributeValues {
	return m.attribute_by_id(attr.id)
}

// attribute_by_id returns the values of attribute `id`.
pub fn (m &Mesh) attribute_by_id(id MeshVertexAttributeId) ?VertexAttributeValues {
	for a in m.attributes {
		if a.attribute.id == id {
			return a.values
		}
	}
	return none
}

// attributes returns the attributes, in id order.
pub fn (m &Mesh) attributes() []MeshAttributeData {
	return m.attributes
}

// insert_indices sets the index buffer.
pub fn (mut m Mesh) insert_indices(i Indices) {
	m.indices = i
}

// with_inserted_indices returns the mesh with index buffer `i`.
pub fn (m Mesh) with_inserted_indices(i Indices) Mesh {
	mut out := m
	out.indices = i
	return out
}

// indices returns the index buffer, if any.
pub fn (m &Mesh) indices() ?Indices {
	return m.indices
}

// remove_indices removes the index buffer and returns it.
pub fn (mut m Mesh) remove_indices() ?Indices {
	i := m.indices?
	m.indices = none
	return i
}

// count_vertices returns the vertex count: the shortest attribute's length
// (Bevy warns when they differ).
pub fn (m &Mesh) count_vertices() int {
	mut n := -1
	for a in m.attributes {
		l := a.values.len()
		if n < 0 || l < n {
			n = l
		}
	}
	return if n < 0 { 0 } else { n }
}

// get_vertex_size returns the size of one packed vertex in bytes.
pub fn (m &Mesh) get_vertex_size() u64 {
	mut s := u64(0)
	for a in m.attributes {
		s += u64(a.attribute.format.size())
	}
	return s
}

// get_vertex_buffer_size returns the packed vertex buffer's size.
pub fn (m &Mesh) get_vertex_buffer_size() u64 {
	return m.get_vertex_size() * u64(m.count_vertices())
}

// get_vertex_buffer_data returns the attributes interleaved per vertex, in
// id order (Bevy's `create_packed_vertex_buffer_data`).
pub fn (m &Mesh) get_vertex_buffer_data() []u8 {
	stride := int(m.get_vertex_size())
	n := m.count_vertices()
	mut out := []u8{len: stride * n}
	mut offset := 0
	for a in m.attributes {
		s := a.attribute.format.size()
		for v in 0 .. n {
			unsafe { vmemcpy(&out[v * stride + offset], &a.values.data[v * s], s) }
		}
		offset += s
	}
	return out
}

// get_index_buffer_bytes returns the index buffer's bytes, if indexed.
pub fn (m &Mesh) get_index_buffer_bytes() ?[]u8 {
	i := m.indices?
	return i.get_bytes()
}

// get_mesh_vertex_buffer_layout returns the packed buffer's layout, with
// shader locations in attribute order (Bevy's
// `get_mesh_vertex_buffer_layout`); intern it in `MeshVertexBufferLayouts`.
pub fn (m &Mesh) get_mesh_vertex_buffer_layout() MeshVertexBufferLayout {
	mut ids := []MeshVertexAttributeId{}
	mut attrs := []VertexAttribute{}
	mut offset := u64(0)
	for i, a in m.attributes {
		ids << a.attribute.id
		attrs << VertexAttribute{
			format:          a.attribute.format
			offset:          offset
			shader_location: u32(i)
		}
		offset += u64(a.attribute.format.size())
	}
	return MeshVertexBufferLayout{
		attribute_ids: ids
		layout:        VertexBufferLayout{
			array_stride: offset
			step_mode:    .vertex
			attributes:   attrs
		}
	}
}

// duplicate_vertices un-indexes the mesh: every index gets its own vertex
// (Bevy's `duplicate_vertices`).
pub fn (mut m Mesh) duplicate_vertices() {
	ind := m.remove_indices() or { return }
	idx := ind.to_u32()
	for i, a in m.attributes {
		s := a.attribute.format.size()
		mut data := []u8{len: idx.len * s}
		for j, k in idx {
			unsafe { vmemcpy(&data[j * s], &a.values.data[int(k) * s], s) }
		}
		m.attributes[i] = MeshAttributeData{a.attribute, VertexAttributeValues{a.values.format, data}}
	}
}

// merge_duplicate_vertices merges vertices whose attributes are all equal
// and adds the index buffer that rebuilds the mesh; it fails on an indexed
// mesh (Bevy's `merge_duplicate_vertices`).
pub fn (mut m Mesh) merge_duplicate_vertices() ! {
	if _ := m.indices {
		return error('Mesh already has indices')
	}
	n := m.count_vertices()
	mut seen := map[string]u32{}
	mut new_data := [][]u8{len: m.attributes.len}
	mut indices := []u32{cap: n}
	mut count := u32(0)
	for v in 0 .. n {
		mut key := []u8{}
		for a in m.attributes {
			key << a.values.vertex(v)
		}
		k := key.bytestr()
		if idx := seen[k] {
			indices << idx
			continue
		}
		seen[k] = count
		indices << count
		count++
		for i, a in m.attributes {
			new_data[i] << a.values.vertex(v)
		}
	}
	for i, a in m.attributes {
		m.attributes[i] = MeshAttributeData{a.attribute, VertexAttributeValues{a.values.format, new_data[i]}}
	}
	m.indices = indices_u32(indices)
}

fn positions3(m &Mesh) ![][3]f32 {
	v := m.attribute(attribute_position) or { return error('Mesh has no position attribute') }
	return v.as_float3() or {
		return error('`Mesh::ATTRIBUTE_POSITION` vertex attributes should be of type `float3`')
	}
}

fn v3(a [3]f32) math.Vec3 {
	return math.Vec3{a[0], a[1], a[2]}
}

fn arr3(v math.Vec3) [3]f32 {
	return [v.x, v.y, v.z]!
}

// triangle_normal returns the unit normal of triangle abc, or zero.
pub fn triangle_normal(a [3]f32, b [3]f32, c [3]f32) [3]f32 {
	return arr3((v3(b) - v3(a)).cross(v3(c) - v3(a)).normalize_or_zero())
}

// triangle_area_normal returns the normal of triangle abc scaled by twice
// its area.
pub fn triangle_area_normal(a [3]f32, b [3]f32, c [3]f32) [3]f32 {
	return arr3((v3(b) - v3(a)).cross(v3(c) - v3(a)))
}

// compute_normals computes flat normals for an un-indexed mesh and smooth
// ones for an indexed mesh; it panics unless the topology is a triangle
// list.
pub fn (mut m Mesh) compute_normals() {
	if _ := m.indices {
		m.compute_smooth_normals()
	} else {
		m.compute_flat_normals()
	}
}

// compute_flat_normals gives each triangle's vertices its face normal; it
// panics on an indexed mesh or another topology, as Bevy does.
pub fn (mut m Mesh) compute_flat_normals() {
	if _ := m.indices {
		panic("`compute_flat_normals` can't work on indexed geometry. Consider calling either `Mesh::compute_smooth_normals` or `Mesh::duplicate_vertices` followed by `Mesh::compute_flat_normals`.")
	}
	if m.primitive_topology != .triangle_list {
		panic('`compute_flat_normals` can only work on `TriangleList`s')
	}
	p := positions3(m) or { panic(err) }
	mut normals := [][3]f32{cap: p.len}
	for t := 0; t + 2 < p.len; t += 3 {
		n := triangle_normal(p[t], p[t + 1], p[t + 2])
		normals << n
		normals << n
		normals << n
	}
	m.insert_attribute(attribute_normal, float32x3(normals))
}

// compute_smooth_normals averages face normals at shared vertices,
// weighted by the triangle's angle at the vertex (Bevy's
// `compute_smooth_normals`); it panics unless the mesh is an indexed
// triangle list.
pub fn (mut m Mesh) compute_smooth_normals() {
	m.compute_custom_smooth_normals(fn (t [3]int, p [][3]f32, mut normals []math.Vec3) {
		pa := v3(p[t[0]])
		pb := v3(p[t[1]])
		pc := v3(p[t[2]])
		ab := pb - pa
		ba := pa - pb
		bc := pc - pb
		cb := pb - pc
		ca := pa - pc
		ac := pc - pa
		eps := f32(1.1920929e-07)
		wa := if ab.length_squared() * ac.length_squared() > eps {
			ab.angle_between(ac)
		} else {
			f32(0)
		}
		wb := if ba.length_squared() * bc.length_squared() > eps {
			ba.angle_between(bc)
		} else {
			f32(0)
		}
		wc := if ca.length_squared() * cb.length_squared() > eps {
			ca.angle_between(cb)
		} else {
			f32(0)
		}
		n := v3(triangle_normal(p[t[0]], p[t[1]], p[t[2]]))
		normals[t[0]] = normals[t[0]] + n.mul_scalar(wa)
		normals[t[1]] = normals[t[1]] + n.mul_scalar(wb)
		normals[t[2]] = normals[t[2]] + n.mul_scalar(wc)
	})
}

// compute_area_weighted_normals averages face normals at shared vertices,
// weighted by the triangles' areas.
pub fn (mut m Mesh) compute_area_weighted_normals() {
	m.compute_custom_smooth_normals(fn (t [3]int, p [][3]f32, mut normals []math.Vec3) {
		n := v3(triangle_area_normal(p[t[0]], p[t[1]], p[t[2]]))
		for i in t {
			normals[i] = normals[i] + n
		}
	})
}

// compute_custom_smooth_normals calls `per_triangle` for each triangle to
// accumulate normals, then normalises them (Bevy's
// `compute_custom_smooth_normals`).
pub fn (mut m Mesh) compute_custom_smooth_normals(per_triangle fn (t [3]int, positions [][3]f32, mut normals []math.Vec3)) {
	if m.primitive_topology != .triangle_list {
		panic('smooth normals can only be computed on `TriangleList`s')
	}
	ind := m.indices or { panic('smooth normals can only be computed on indexed meshes') }
	p := positions3(m) or { panic(err) }
	mut normals := []math.Vec3{len: p.len}
	idx := ind.to_u32()
	for t := 0; t + 2 < idx.len; t += 3 {
		per_triangle([int(idx[t]), int(idx[t + 1]), int(idx[t + 2])]!, p, mut normals)
	}
	m.insert_attribute(attribute_normal, float32x3(normals.map(arr3(it.normalize_or_zero()))))
}

// with_computed_normals returns the mesh with `compute_normals` applied.
pub fn (m Mesh) with_computed_normals() Mesh {
	mut out := m.clone_mesh()
	out.compute_normals()
	return out
}

// clone_mesh returns a deep copy.
pub fn (m &Mesh) clone_mesh() Mesh {
	mut out := *m
	out.attributes = m.attributes.clone()
	out.morph_targets = m.morph_targets.clone()
	out.morph_target_names = m.morph_target_names.clone()
	return out
}

// MeshWindingInvertError is why `invert_winding` failed.
pub enum MeshWindingInvertError {
	wrong_topology     // a point list has no winding
	abrupt_indices_end // the index count does not fit the topology
}

// invert_winding reverses the winding of the mesh's primitives (Bevy's
// `invert_winding`): triangle lists swap two vertices per triangle, lines
// and strips are reversed.
pub fn (mut m Mesh) invert_winding() ! {
	mut ind := m.indices or { return }
	mut idx := ind.to_u32()
	match m.primitive_topology {
		.point_list {
			return error(MeshWindingInvertError.wrong_topology.str())
		}
		.triangle_list {
			if idx.len % 3 != 0 {
				return error(MeshWindingInvertError.abrupt_indices_end.str())
			}
			for t := 0; t < idx.len; t += 3 {
				idx[t + 1], idx[t + 2] = idx[t + 2], idx[t + 1]
			}
		}
		.line_list {
			if idx.len % 2 != 0 {
				return error(MeshWindingInvertError.abrupt_indices_end.str())
			}
			idx.reverse_in_place()
		}
		.triangle_strip, .line_strip {
			idx.reverse_in_place()
		}
	}
	m.indices = if ind.format == .uint16 {
		indices_u16(idx.map(u16(it)))
	} else {
		indices_u32(idx)
	}
}

// with_inverted_winding returns the mesh with `invert_winding` applied.
pub fn (m Mesh) with_inverted_winding() !Mesh {
	mut out := m.clone_mesh()
	out.invert_winding()!
	return out
}

fn scale_normal(n math.Vec3, scale_recip math.Vec3) math.Vec3 {
	mut s := [n.x, n.y, n.z]!
	r := [scale_recip.x, scale_recip.y, scale_recip.z]!
	mut finite := true
	for i in 0 .. 3 {
		s[i] = if s[i] == 0 { f32(0) } else { s[i] * r[i] }
		if !math.Vec3{s[i], 0, 0}.is_finite() {
			finite = false
		}
	}
	v := math.Vec3{s[0], s[1], s[2]}
	if finite {
		return v.normalize_or_zero()
	}
	mut o := [f32(0), 0, 0]!
	for i in 0 .. 3 {
		if !math.Vec3{s[i], 0, 0}.is_finite() {
			o[i] = if s[i] < 0 { f32(-1) } else { f32(1) }
		}
	}
	return math.Vec3{o[0], o[1], o[2]}.normalize()
}

// transform_by transforms positions, normals and tangents in place (Bevy's
// `transform_by`); normals account for non-uniform scale.
pub fn (mut m Mesh) transform_by(t transform.Transform) {
	scale_recip := math.Vec3{1 / t.scale.x, 1 / t.scale.y, 1 / t.scale.z}
	if p := m.attribute(attribute_position) {
		if ps := p.as_float3() {
			m.insert_attribute(attribute_position, float32x3(ps.map(arr3(t.transform_point(v3(it))))))
		}
	}
	if t.rotation.is_near_identity() && t.scale.x == t.scale.y && t.scale.y == t.scale.z {
		return
	}
	if n := m.attribute(attribute_normal) {
		if ns := n.as_float3() {
			m.insert_attribute(attribute_normal, float32x3(ns.map(arr3(t.rotation.mul_vec3(scale_normal(v3(it),
				scale_recip))))))
		}
	}
	if tn := m.attribute(attribute_tangent) {
		if ts := tn.as_float4() {
			mut out := [][4]f32{cap: ts.len}
			for tg in ts {
				sc := math.Vec3{tg[0] * t.scale.x, tg[1] * t.scale.y, tg[2] * t.scale.z}
				r := t.rotation.mul_vec3(sc.normalize_or_zero())
				out << [r.x, r.y, r.z, tg[3]]!
			}
			m.insert_attribute(attribute_tangent, float32x4(out))
		}
	}
}

// transformed_by returns the mesh transformed by `t`.
pub fn (m Mesh) transformed_by(t transform.Transform) Mesh {
	mut out := m.clone_mesh()
	out.transform_by(t)
	return out
}

// translate_by moves the positions by `v`.
pub fn (mut m Mesh) translate_by(v math.Vec3) {
	m.transform_by(transform.from_translation(v))
}

// rotate_by rotates positions, normals and tangents by `r`.
pub fn (mut m Mesh) rotate_by(r math.Quat) {
	m.transform_by(transform.from_rotation(r))
}

// scale_by scales positions, normals and tangents by `s`.
pub fn (mut m Mesh) scale_by(s math.Vec3) {
	m.transform_by(transform.from_scale(s))
}

// triangles returns the mesh's triangles (Bevy's `triangles`), for
// triangle lists and strips, indexed or not.
pub fn (m &Mesh) triangles() ![]shape.Triangle3d {
	p := positions3(m)!
	idx := if ind := m.indices {
		ind.to_u32()
	} else {
		[]u32{len: p.len, init: u32(index)}
	}
	mut out := []shape.Triangle3d{}
	match m.primitive_topology {
		.triangle_list {
			if idx.len % 3 != 0 {
				return error('Mesh has a number of indices that is not a multiple of 3')
			}
			for t := 0; t < idx.len; t += 3 {
				out << shape.triangle3d(v3(p[idx[t]]), v3(p[idx[t + 1]]), v3(p[idx[t + 2]]))
			}
		}
		.triangle_strip {
			for t := 0; t + 2 < idx.len; t++ {
				if t % 2 == 0 {
					out << shape.triangle3d(v3(p[idx[t]]), v3(p[idx[t + 1]]), v3(p[idx[t + 2]]))
				} else {
					out << shape.triangle3d(v3(p[idx[t + 1]]), v3(p[idx[t]]), v3(p[idx[t + 2]]))
				}
			}
		}
		else {
			return error('Mesh has an incompatible primitive topology')
		}
	}
	return out
}

// compute_aabb returns the bounding box of the positions, if there are
// any (Bevy's `compute_aabb`).
pub fn (m &Mesh) compute_aabb() ?shape.Aabb3d {
	p := positions3(m) or { return none }
	if p.len == 0 {
		return none
	}
	mut mn := v3(p[0])
	mut mx := mn
	for q in p {
		mn = mn.min(v3(q))
		mx = mx.max(v3(q))
	}
	return shape.aabb3d_from_min_max(math.vec3a(mn.x, mn.y, mn.z), math.vec3a(mx.x, mx.y,
		mx.z))
}

// take_gpu_data returns the mesh with its bounding box computed into
// `final_aabb` (Bevy's `take_gpu_data`, which also moves the data out of
// the main world).
pub fn (m &Mesh) take_gpu_data() !Mesh {
	mut out := m.clone_mesh()
	out.final_aabb = m.compute_aabb()
	return out
}
