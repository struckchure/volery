module mesh

import volery.pkg.image
import volery.pkg.math
import volery.pkg.shape

fn wireframe_source() Mesh {
	mut m := Mesh.new(.triangle_list, image.RenderAssetUsages{})
	m.insert_attribute(attribute_position, float32x3([
		[f32(0), 0, 0]!,
		[f32(1), 0, 0]!,
		[f32(1), 1, 0]!,
		[f32(0), 1, 0]!,
	]))
	m.insert_attribute(attribute_uv_0, float32x2([
		[f32(0), 0]!,
		[f32(1), 0]!,
		[f32(1), 1]!,
		[f32(0), 1]!,
	]))
	m.insert_attribute(attribute_joint_index, uint16x4([
		[u16(1), 2, 3, 4]!,
		[u16(5), 6, 7, 8]!,
		[u16(9), 10, 11, 12]!,
		[u16(13), 14, 15, 16]!,
	]))
	custom := MeshVertexAttribute.new('Custom_Packed', first_custom_attribute_id, .unorm8x2)
	m.insert_attribute(custom, values_from_bytes(.unorm8x2, [u8(1), 2, 3, 4, 5, 6, 7, 8]))
	m.final_aabb = shape.Aabb3d{math.vec3a(0, 0, 0), math.vec3a(1, 1, 0)}
	return m
}

fn test_wireframe_indexed_u16_and_u32_preserve_every_attribute() {
	source := wireframe_source()
	order := [u32(0), 1, 2, 0, 2, 3]
	for indices in [indices_u16([u16(0), 1, 2, 0, 2, 3]), indices_u32(order)] {
		m := source.with_inserted_indices(indices)
		out := m.with_barycentric_wireframe()!
		assert out.primitive_topology == .triangle_list
		assert out.indices() == none
		assert out.count_vertices() == 6
		assert out.asset_usage == m.asset_usage
		assert out.final_aabb == m.final_aabb
		assert out.attributes().len == m.attributes().len + 1
		for a in m.attributes() {
			expanded := out.attribute(a.attribute)?
			assert expanded.format == a.values.format
			for i, vertex in order {
				assert expanded.vertex(i) == a.values.vertex(int(vertex))
			}
		}
		assert out.attribute(attribute_barycentric)?.as_float3()? == [
			[f32(1), 0, 0]!,
			[f32(0), 1, 0]!,
			[f32(0), 0, 1]!,
			[f32(1), 0, 0]!,
			[f32(0), 1, 0]!,
			[f32(0), 0, 1]!,
		]
		assert m.indices()?.to_u32() == order
		assert m.count_vertices() == 4
		assert !m.contains_attribute(attribute_barycentric.id)
	}
}

fn test_wireframe_nonindexed_degenerate_empty_and_independent_output() {
	mut m := Mesh.new(.triangle_list, image.RenderAssetUsages{})
	// Geometry is irrelevant to the corner assignment; degenerate triangles
	// still get three distinct basis vectors.
	m.insert_attribute(attribute_position, float32x3([
		[f32(1), 1, 1]!,
		[f32(1), 1, 1]!,
		[f32(1), 1, 1]!,
	]))
	out := m.with_barycentric_wireframe()!
	assert out.indices() == none
	assert out.attribute(attribute_position)? == m.attribute(attribute_position)?
	assert out.attribute(attribute_barycentric)?.as_float3()? == [
		[f32(1), 0, 0]!,
		[f32(0), 1, 0]!,
		[f32(0), 0, 1]!,
	]
	// Mutating a returned byte slice must not mutate the source's storage.
	mut bytes := out.attribute(attribute_position)?.get_bytes()
	bytes[0] ^= 0xff
	assert out.attribute(attribute_position)?.get_bytes()[0] != m.attribute(attribute_position)?.get_bytes()[0]
	empty := Mesh{}.with_barycentric_wireframe()!
	assert empty.count_vertices() == 0
	assert empty.attribute(attribute_barycentric)?.data.len == 0
	indexed_empty := Mesh{}.with_inserted_indices(indices_u32([])).with_barycentric_wireframe()!
	assert indexed_empty.indices() == none && indexed_empty.count_vertices() == 0
}

fn test_wireframe_rejects_invalid_meshes_without_mutating_source() {
	for topology in [PrimitiveTopology.point_list, .line_list, .line_strip, .triangle_strip] {
		if _ := Mesh.new(topology, image.RenderAssetUsages{}).with_barycentric_wireframe() {
			assert false
		}
	}
	source := wireframe_source()
	for indices in [
		indices_u16([u16(0), 1]),
		indices_u32([u32(0), 1, 4]),
		indices_u32([u32(0), 1, 0xffffffff]),
	] {
		m := source.with_inserted_indices(indices)
		if _ := m.with_barycentric_wireframe() {
			assert false
		}
		assert m.indices()? == indices
		assert m.count_vertices() == 4
	}
	if _ := source.with_barycentric_wireframe() { // four nonindexed vertices
		assert false
	}
	mut malformed := Mesh{}
	malformed.insert_attribute(attribute_position, values_from_bytes(.float32x3, [u8(1)]))
	if _ := malformed.with_barycentric_wireframe() {
		assert false
	}
	mut unequal := source.with_inserted_indices(indices_u32([u32(0), 1, 2]))
	unequal.insert_attribute(attribute_uv_0, float32x2([[f32(0), 0]!]))
	if _ := unequal.with_barycentric_wireframe() {
		assert false
	}
	mut collision := Mesh{}
	collision.insert_attribute(attribute_barycentric, float32x3([]))
	if _ := collision.with_barycentric_wireframe() {
		assert false
	}
	if _ := Mesh{}.with_inserted_indices(indices_u16([u16(0), 0, 0])).with_barycentric_wireframe() {
		assert false
	}
}
