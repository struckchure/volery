module gltf

import os
import math
import encoding.base64
import x.json2
import volery.pkg.mesh

fn fixture() []u8 {
	return os.read_bytes(os.join_path(os.dir(@FILE), 'testdata', 'triangle.gltf')) or {
		panic(err)
	}
}

fn test_embedded_triangle_to_existing_mesh() {
	g := parse(fixture(), map[string][]u8{}) or { panic(err) }
	assert g.meshes.len == 1
	p := g.meshes[0].primitives[0]
	assert p.mesh.count_vertices() == 3
	positions := p.mesh.attribute(mesh.attribute_position) or { panic('missing position') }
	values := positions.as_float3() or { panic('wrong format') }
	assert values == [[f32(0), 0, 0]!, [f32(1), 0, 0]!, [f32(0), 1, 0]!]
	indices := p.mesh.indices() or { panic('missing indices') }
	assert indices.to_u32() == [u32(0), 1, 2]
	assert p.material == -1
	assert g.default_scene == 0
	assert g.nodes[0].mesh == 0
}

fn put_le32(mut bytes []u8, value u32) {
	bytes << [u8(value), u8(value >> 8), u8(value >> 16), u8(value >> 24)]
}

fn make_glb(text string, binary []u8) []u8 {
	mut json_bytes := text.bytes()
	for json_bytes.len % 4 != 0 {
		json_bytes << ` `
	}
	mut bin := binary.clone()
	for bin.len % 4 != 0 {
		bin << 0
	}
	mut out := 'glTF'.bytes()
	put_le32(mut out, 2)
	put_le32(mut out, u32(12 + 8 + json_bytes.len + if bin.len > 0 { 8 + bin.len } else { 0 }))
	put_le32(mut out, u32(json_bytes.len))
	put_le32(mut out, 0x4e4f534a)
	out << json_bytes
	if bin.len > 0 {
		put_le32(mut out, u32(bin.len))
		put_le32(mut out, 0x004e4942)
		out << bin
	}
	return out
}

fn test_glb_binary_and_padding() {
	text := '{"asset":{"version":"2.0"},"buffers":[{"byteLength":3}],"bufferViews":[{"buffer":0,"byteLength":3}],"accessors":[{"bufferView":0,"componentType":5121,"count":3,"type":"SCALAR"}]}'
	g := parse(make_glb(text, [u8(1), 2, 3]), map[string][]u8{}) or { panic(err) }
	assert g.meshes.len == 0
	mut bad := make_glb(text, [u8(1), 2, 3])
	bad[8] = 0
	if _ := parse(bad, map[string][]u8{}) {
		assert false, 'bad GLB length accepted'
	}
	for n in 0 .. 20 {
		if _ := parse(bad[..n], map[string][]u8{}) {
			assert false, 'truncated header accepted'
		}
	}
}

fn test_glb_triangle_with_bin_chunk() ! {
	text := fixture().bytestr().replace('"uri": "data:application/octet-stream;base64,AAAAAAAAAAAAAAAAAACAPwAAAAAAAAAAAAAAAAAAgD8AAAAA", ', '')
	bin := base64.decode('AAAAAAAAAAAAAAAAAACAPwAAAAAAAAAAAAAAAAAAgD8AAAAA')
	g := parse(make_glb(text, bin), map[string][]u8{})!
	assert g.meshes[0].primitives[0].mesh.count_vertices() == 3
	assert g.scenes[0].nodes == [0]
}

fn test_strided_normalized_and_sparse_accessors() {
	root := json2.decode[map[string]json2.Any]('{"accessors":[
		{"bufferView":0,"componentType":5120,"normalized":true,"count":2,"type":"VEC2"},
		{"componentType":5126,"count":3,"type":"VEC3","sparse":{"count":1,"indices":{"bufferView":1,"componentType":5121},"values":{"bufferView":2}}}
	]}') or { panic(err) }
	mut bytes := [u8(0x80), 0x7f, 99, 99, 0, 64, 99, 99, 1, 0, 0, 0]
	for v in [f32(2), 3, 4] {
		put_le32(mut bytes, math.f32_bits(v))
	}
	r := Reader{
		buffers:   [bytes]
		views:     [BufferView{0, 0, 8, 4}, BufferView{0, 8, 1, 0}, BufferView{0, 12, 12, 0}]
		accessors: json_array(root, 'accessors') or { panic(err) }
	}
	a := r.read_accessor(0) or { panic(err) }
	assert a.values[0..3] == [f64(-1), 1, 0]
	assert math.abs(a.values[3] - 64.0 / 127.0) < 0.000001
	s := r.read_accessor(1) or { panic(err) }
	assert s.values == [f64(0), 0, 0, 2, 3, 4, 0, 0, 0]
}

fn test_matrix_column_padding_and_u32_precision() {
	r := Reader{
		buffers:   [[u8(1), 2, 3, 0, 4, 5, 6, 0, 7, 8, 9, 0, 255, 255, 255, 255]]
		views:     [BufferView{0, 0, 12, 0}, BufferView{0, 12, 4, 0}]
		accessors: json2.decode[[]json2.Any]('[{"bufferView":0,"componentType":5121,"count":1,"type":"MAT3"},{"bufferView":1,"componentType":5125,"count":1,"type":"SCALAR"}]') or { panic(err) }
	}
	assert (r.read_accessor(0) or { panic(err) }).values == [f64(1), 2, 3, 4, 5, 6, 7, 8, 9]
	assert (r.read_accessor(1) or { panic(err) }).values == [f64(4294967295)]
}

fn test_resource_validation() {
	assert (resource('data:application/octet-stream,%00%ff+', {}) or { panic(err) }) == [
		u8(0),
		255,
		`+`,
	]
	for uri in ['data:;base64,!!!=', 'data:;base64,A===', 'data:;base64,AA=A', 'data:,%', 'missing.bin'] {
		if _ := resource(uri, {}) {
			assert false, 'accepted ${uri}'
		}
	}
	for uri in ['../buffer.bin', '%2e%2e/escape.bin', '/absolute.bin', 'https://host/x', 'C:%5cx',
		'a%00b'] {
		if _ := local_uri(uri) {
			assert false, 'accepted ${uri}'
		}
	}
	assert (local_uri('tiny%20buffer.bin') or { panic(err) }) == 'tiny buffer.bin'
}

fn test_invalid_documents_return_errors() {
	for text in [
		'{}',
		'{"asset":{"version":"1.0"}}',
		'{"asset":{"version":"2.0"},"extensionsUsed":["KHR_draco_mesh_compression"],"extensionsRequired":["KHR_draco_mesh_compression"]}',
		'{"asset":{"version":"2.0"},"buffers":[{"byteLength":1}]}',
		'{"asset":{"version":"2.0"},"bufferViews":[{"buffer":0,"byteLength":1}]}',
		'{"asset":{"version":"2.0"},"accessors":[{"componentType":5126,"type":"VEC3","count":2147483647}]}',
		'{"asset":{"version":"2.0"},"accessors":[{"componentType":5126,"type":"SCALAR","count":1,"normalized":true}]}',
		'{"asset":{"version":"2.0"},"accessors":[{"componentType":5126,"type":"SCALAR","count":-1}]}',
		'{"asset":{"version":"2.0"},"meshes":[{"primitives":[{"attributes":{"POSITION":0}}]}]}',
		'{"asset":{"version":"2.0"},"accessors":[{"componentType":5126,"type":"MAT4","count":1048576},{"componentType":5126,"type":"SCALAR","count":1}]}',
	] {
		if _ := parse(text.bytes(), map[string][]u8{}) {
			assert false, 'accepted invalid document ${text}'
		}
	}
}

fn test_primitive_modes_and_bounds_validation() ! {
	text := fixture().bytestr()
	for mode in [2, 6] {
		g := parse(text.replace('"indices": 1', '"indices": 1, "mode": ${mode}').bytes(),
			map[string][]u8{})!
		m := g.meshes[0].primitives[0].mesh
		indices := m.indices() or { panic('missing converted indices') }
		assert indices.to_u32() == if mode == 2 {
			[u32(0), 1, 1, 2, 2, 0]
		} else {
			[u32(0), 1, 2]
		}
	}
	unindexed := parse(text.replace(', "indices": 1', '').bytes(), map[string][]u8{})!
	assert unindexed.meshes[0].primitives[0].mesh.indices() == none
	for invalid in [
		text.replace('"min": [0, 0, 0], ', ''),
		text.replace('"max": [1, 1, 0]', '"max": [0, 1, 0]'),
		text.replace('"max": [1, 1, 0]', '"max": [1, 1]'),
		text.replace('"indices": 1', '"indices": 1, "mode": 1'),
	] {
		if _ := parse(invalid.bytes(), map[string][]u8{}) {
			assert false, 'invalid primitive accepted'
		}
	}
}

fn test_sparse_invalid_indices_and_accessor_ranges() ! {
	for index_bytes in [[u8(1), 1], [u8(2), 0], [u8(0), 3]] {
		r := Reader{
			buffers:   [index_bytes, [u8(1), 2]]
			views:     [BufferView{0, 0, 2, 0}, BufferView{1, 0, 2, 0}]
			accessors: json2.decode[[]json2.Any]('[{"componentType":5121,"type":"SCALAR","count":3,"sparse":{"count":2,"indices":{"bufferView":0,"componentType":5121},"values":{"bufferView":1}}}]')!
		}
		if _ := r.read_accessor(0) {
			assert false, 'invalid sparse index sequence accepted'
		}
	}
	for accessor in [
		'{"bufferView":0,"componentType":5126,"type":"VEC3","count":2}',
		'{"bufferView":0,"componentType":5126,"type":"VEC3","count":1,"byteOffset":1}',
		'{"bufferView":0,"componentType":5126,"type":"SCALAR","count":1,"min":[1],"max":[0]}',
	] {
		r := Reader{
			buffers:   [[]u8{len: 12}]
			views:     [BufferView{0, 0, 12, 0}]
			accessors: [json2.decode[json2.Any](accessor)!]
		}
		if _ := r.read_accessor(0) {
			assert false, 'invalid accessor accepted'
		}
	}
}

fn test_standard_attribute_formats_and_higher_sets() ! {
	mut m := mesh.Mesh{}
	insert_column(mut m, 'COLOR_0', AccessorData{
		count:          1
		kind:           'VEC3'
		components:     3
		component_type: 5121
		normalized:     true
		values:         [f64(1), 0.5, 0]
	})!
	colours := m.attribute(mesh.attribute_color) or { panic('missing color') }
	assert (colours.as_float4() or { panic('wrong format') }) == [[f32(1), 0.5, 0, 1]!]
	for semantic in ['TEXCOORD_2', 'COLOR_1', 'JOINTS_1', 'WEIGHTS_1', 'TANGENT', 'not_custom'] {
		if _ := insert_column(mut m, semantic, AccessorData{
			count:          1
			kind:           'SCALAR'
			components:     1
			component_type: 5126
			values:         [f64(0)]
		}) {
			assert false, 'invalid standard attribute accepted'
		}
	}
}

fn test_mixed_morph_primitives_and_node_weights() ! {
	text := fixture().bytestr().replace('"primitives": [{"attributes": {"POSITION": 0}, "indices": 1}]',
		'"primitives": [{"attributes":{"POSITION":0},"indices":1},{"attributes":{"POSITION":0},"targets":[{"POSITION":0}]}], "weights":[0]')
	g := parse(text.replace('"mesh": 0', '"mesh": 0, "weights": [0.25]').bytes(),
		map[string][]u8{})!
	assert g.meshes[0].primitives.len == 2
	assert g.meshes[0].primitives[0].targets.len == 0
	assert g.meshes[0].primitives[1].targets.len == 1
	assert mesh_morph_count(g.meshes[0])! == 1
	assert g.nodes[0].weights == [f32(0.25)]
	for invalid in [
		text.replace('"mesh": 0', '"mesh": 0, "weights": []'),
		text.replace('"mesh": 0', '"mesh": 0, "weights": [0, 1]'),
		text.replace('"mesh": 0', '"weights": [0]'),
		text.replace('"weights":[0]', '"weights":[]'),
		text.replace('"indices":1}', '"indices":1,"targets":[{"POSITION":0},{"POSITION":0}]}'),
	] {
		if _ := parse(invalid.bytes(), map[string][]u8{}) {
			assert false, 'invalid morph weights/count accepted'
		}
	}
}
