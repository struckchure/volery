module mesh

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.image
import volery.pkg.math
import volery.pkg.shape
import volery.pkg.transform

// Ports of `bevy_mesh` tests: `mesh.rs` (core), `index.rs`, and checks of
// the primitive builders.

fn new_mesh(t PrimitiveTopology) Mesh {
	return Mesh.new(t, image.RenderAssetUsages{})
}

fn test_panic_invalid_format() {
	mut m := new_mesh(.triangle_list)
	if _ := m.try_insert_attribute(attribute_uv_0, float32x3([[f32(0), 0, 0]!])) {
		assert false
	}
}

fn approx3(a [3]f32, b [3]f32) bool {
	for i in 0 .. 3 {
		d := a[i] - b[i]
		if d > 1e-6 || d < -1e-6 {
			return false
		}
	}
	return true
}

fn n3(x f32, y f32, z f32) [3]f32 {
	return arr3(math.Vec3{x, y, z}.normalize())
}

fn test_transform_mesh() {
	m := new_mesh(.triangle_list).with_inserted_attribute(attribute_position, float32x3([
		[f32(-1), -1, 2]!,
		[f32(1), -1, 2]!,
		[f32(0), 1, 2]!,
	])).with_inserted_attribute(attribute_normal, float32x3([n3(-1, -1, 1), n3(1, -1, 1),
		[f32(0), 0, 1]!])).with_inserted_attribute(attribute_uv_0, float32x2([
		[f32(0), 0]!,
		[f32(1), 0]!,
		[f32(0.5), 1]!,
	]))
	t := transform.from_translation(math.vec3_splat(-2)).with_scale(math.Vec3{2, 0, -1})
	out := m.transformed_by(t)
	p := out.attribute(attribute_position)?.as_float3()?
	assert p == [[f32(-4), -2, -4]!, [f32(0), -2, -4]!, [f32(-2), -2, -4]!]
	n := out.attribute(attribute_normal)?.as_float3()?
	assert approx3(n[0], [f32(0), -1, 0]!)
	assert approx3(n[1], [f32(0), -1, 0]!)
	assert approx3(n[2], [f32(0), 0, -1]!)
	assert out.attribute(attribute_uv_0)?.as_float2()? == [[f32(0), 0]!, [f32(1), 0]!, [f32(0.5),
		1]!]
}

fn test_point_list_mesh_invert_winding() {
	m := new_mesh(.point_list).with_inserted_indices(indices_u32([]))
	if _ := m.with_inverted_winding() {
		assert false
	} else {
		assert err.msg() == 'wrong_topology'
	}
}

fn test_line_list_mesh_invert_winding() {
	m := new_mesh(.line_list).with_inserted_indices(indices_u32([u32(0), 1, 1, 2, 2, 3]))
	assert m.with_inverted_winding()!.indices()?.to_u32() == [u32(3), 2, 2, 1, 1, 0]
}

fn test_line_list_mesh_invert_winding_fail() {
	m := new_mesh(.line_list).with_inserted_indices(indices_u32([u32(0), 1, 1]))
	if _ := m.with_inverted_winding() {
		assert false
	} else {
		assert err.msg() == 'abrupt_indices_end'
	}
}

fn test_line_strip_mesh_invert_winding() {
	m := new_mesh(.line_strip).with_inserted_indices(indices_u32([u32(0), 1, 2, 3]))
	assert m.with_inverted_winding()!.indices()?.to_u32() == [u32(3), 2, 1, 0]
}

fn test_triangle_list_mesh_invert_winding() {
	m := new_mesh(.triangle_list).with_inserted_indices(indices_u32([u32(0), 3, 1, 1, 3, 2]))
	assert m.with_inverted_winding()!.indices()?.to_u32() == [u32(0), 1, 3, 1, 2, 3]
}

fn test_triangle_list_mesh_invert_winding_fail() {
	m := new_mesh(.triangle_list).with_inserted_indices(indices_u32([u32(0), 3, 1, 2]))
	if _ := m.with_inverted_winding() {
		assert false
	}
}

fn test_triangle_strip_mesh_invert_winding() {
	m := new_mesh(.triangle_strip).with_inserted_indices(indices_u32([u32(0), 1, 2, 3]))
	assert m.with_inverted_winding()!.indices()?.to_u32() == [u32(3), 2, 1, 0]
}

fn test_compute_area_weighted_normals() {
	mut m := new_mesh(.triangle_list)
	m.insert_attribute(attribute_position, float32x3([[f32(0), 0, 0]!, [f32(1), 0, 0]!,
		[f32(0), 1, 0]!, [f32(0), 0, 1]!]))
	m.insert_indices(indices_u16([u16(0), 1, 2, 0, 2, 3]))
	m.compute_area_weighted_normals()
	n := m.attribute(attribute_normal)?.as_float3()?
	assert n.len == 4
	assert approx3(n[0], n3(1, 0, 1))
	assert n[1] == [f32(0), 0, 1]!
	assert approx3(n[2], n3(1, 0, 1))
	assert n[3] == [f32(1), 0, 0]!
}

fn test_compute_area_weighted_normals_proportionate() {
	mut m := new_mesh(.triangle_list)
	m.insert_attribute(attribute_position, float32x3([[f32(0), 0, 0]!, [f32(2), 0, 0]!,
		[f32(0), 1, 0]!, [f32(0), 0, 1]!]))
	m.insert_indices(indices_u16([u16(0), 1, 2, 0, 2, 3]))
	m.compute_area_weighted_normals()
	n := m.attribute(attribute_normal)?.as_float3()?
	assert approx3(n[0], n3(1, 0, 2))
	assert n[1] == [f32(0), 0, 1]!
	assert approx3(n[2], n3(1, 0, 2))
	assert n[3] == [f32(1), 0, 0]!
}

fn test_compute_angle_weighted_normals() {
	verts := [[f32(1), 1, 1]!, [f32(-1), 1, 1]!, [f32(-1), -1, 1]!, [f32(1), -1, 1]!, [f32(1),
		1, -1]!, [f32(-1), 1, -1]!, [f32(-1), -1, -1]!, [f32(1), -1, -1]!]
	mut m := new_mesh(.triangle_list)
	m.insert_attribute(attribute_position, float32x3(verts))
	m.insert_indices(indices_u16([u16(0), 1, 2, 2, 3, 0, 5, 4, 7, 7, 6, 5, 1, 5, 6, 6, 2, 1, 4,
		0, 3, 3, 7, 4, 4, 5, 1, 1, 0, 4, 3, 2, 6, 6, 7, 3]))
	m.compute_smooth_normals()
	for nn in m.attribute(attribute_normal)?.as_float3()? {
		for c in nn {
			a := if c < 0 { -c } else { c }
			assert a >= f32(0.57735026) - 1.2e-7 && a <= f32(0.57735026) + 1.2e-7
		}
	}
}

fn test_flat_normals() {
	mut m := new_mesh(.triangle_list)
	m.insert_attribute(attribute_position, float32x3([[f32(0), 0, 0]!, [f32(1), 0, 0]!,
		[f32(0), 1, 0]!]))
	m.compute_normals()
	assert m.attribute(attribute_normal)?.as_float3()? == [][3]f32{len: 3, init: [
		f32(0),
		0,
		1,
	]!}
}

fn same_tri(t shape.Triangle3d, a math.Vec3, b math.Vec3, c math.Vec3) bool {
	return eqv(t.vertices[0], a) && eqv(t.vertices[1], b) && eqv(t.vertices[2], c)
}

fn eqv(a math.Vec3, b math.Vec3) bool {
	return a.x == b.x && a.y == b.y && a.z == b.z
}

fn test_triangles_from_triangle_list() {
	mut m := new_mesh(.triangle_list)
	m.insert_attribute(attribute_position, float32x3([[f32(0), 0, 0]!, [f32(1), 0, 0]!,
		[f32(1), 1, 0]!, [f32(0), 1, 0]!]))
	m.insert_indices(indices_u32([u32(0), 1, 2, 2, 3, 0]))
	tris := m.triangles()!
	assert tris.len == 2
	assert same_tri(tris[0], math.Vec3{0, 0, 0}, math.Vec3{1, 0, 0}, math.Vec3{1, 1, 0})
	assert same_tri(tris[1], math.Vec3{1, 1, 0}, math.Vec3{0, 1, 0}, math.Vec3{0, 0, 0})
}

fn test_triangles_from_triangle_strip() {
	mut m := new_mesh(.triangle_strip)
	p := [math.Vec3{0, 0, 0}, math.Vec3{1, 0, 0}, math.Vec3{0, 1, 0}, math.Vec3{1, 1, 0},
		math.Vec3{0, 2, 0}, math.Vec3{1, 2, 0}]
	m.insert_attribute(attribute_position, float32x3(p.map(arr3(it))))
	m.insert_indices(indices_u32([u32(0), 1, 2, 3, 4, 5]))
	tris := m.triangles()!
	assert tris.len == 4
	assert same_tri(tris[0], p[0], p[1], p[2])
	assert same_tri(tris[1], p[2], p[1], p[3])
	assert same_tri(tris[2], p[2], p[3], p[4])
	assert same_tri(tris[3], p[4], p[3], p[5])
}

fn test_take_gpu_data_calculates_aabb() {
	mut m := new_mesh(.triangle_list)
	m.insert_attribute(attribute_position, float32x3([[f32(-0.5), 0, 0]!, [f32(-1), 0, 0]!,
		[f32(-1), -1, 0]!, [f32(-0.5), -1, 0]!]))
	m.insert_indices(indices_u32([u32(0), 1, 2, 2, 3, 0]))
	m = m.take_gpu_data()!
	aabb := m.final_aabb?
	assert aabb.min.to_array() == [f32(-1), -1, 0]!
	assert aabb.max.to_array() == [f32(-0.5), 0, 0]!
}

fn test_merge_duplicate_vertices() {
	mut m := new_mesh(.triangle_list)
	positions := [[f32(0), 0, 0]!, [f32(1), 0, 0]!, [f32(1), 1, 0]!, [f32(1), 1, 0]!, [f32(0),
		1, 0]!, [f32(0), 0, 0]!]
	uvs := [[f32(0), 0]!, [f32(1), 0]!, [f32(1), 1]!, [f32(1), 1]!, [f32(0), 1]!, [f32(0), 0.5]!]
	m.insert_attribute(attribute_position, float32x3(positions))
	m.insert_attribute(attribute_uv_0, float32x2(uvs))
	m.merge_duplicate_vertices()!
	assert m.indices()?.len() == 6
	assert m.attribute(attribute_position)?.len() == 5
	assert m.attribute(attribute_uv_0)?.len() == 5
	m.duplicate_vertices()
	if _ := m.indices() {
		assert false
	}
	assert m.attribute(attribute_position)?.as_float3()? == positions
	assert m.attribute(attribute_uv_0)?.as_float2()? == uvs
}

fn test_indices_push() {
	mut i := indices_u16([])
	i.push(10)
	assert i.format == .uint16
	assert i.to_u32() == [u32(10)]
	i.push(0x10000)
	assert i.format == .uint32
	assert i.to_u32() == [u32(10), 0x10000]
	i.push(20)
	i.push(0x20000)
	assert i.to_u32() == [u32(10), 0x10000, 20, 0x20000]
}

fn test_indices_extend() {
	mut i := indices_u16([])
	i.extend([u32(10), 11])
	assert i.format == .uint16
	i.extend([u32(12), 0x10013, 0x10014])
	assert i.format == .uint32
	i.extend([u32(15), 0x10016])
	assert i.to_u32() == [u32(10), 11, 12, 0x10013, 0x10014, 15, 0x10016]
}

fn test_packed_buffer_and_layout() {
	m := cuboid(shape.Cuboid{})
	assert m.count_vertices() == 24
	l := m.get_mesh_vertex_buffer_layout()
	assert l.attribute_ids == [u64(0), 1, 2]
	assert l.layout.array_stride == 32
	assert l.layout.attributes.map(it.offset) == [u64(0), 12, 24]
	data := m.get_vertex_buffer_data()
	assert data.len == 24 * 32
	// Vertex 1's normal starts at byte 32 + 12.
	nz := unsafe { *(&f32(&data[32 + 12 + 8])) }
	assert nz == 1
	sub := l.get_layout([attribute_position.at_shader_location(0),
		attribute_uv_0.at_shader_location(1)])!
	assert sub.attributes.map(it.offset) == [u64(0), 24]
	if _ := l.get_layout([attribute_tangent.at_shader_location(3)]) {
		assert false
	}
	mut ls := MeshVertexBufferLayouts{}
	a := ls.insert(l)
	b := ls.insert(sphere(shape.Sphere{}).get_mesh_vertex_buffer_layout())
	assert a == b && ls.len() == 1
	assert m.get_index_buffer_bytes()?.len == 36 * 4
}

fn test_custom_attribute_ids_sort() {
	custom := MeshVertexAttribute.new('Vertex_Blend', first_custom_attribute_id, .float32)
	m := new_mesh(.triangle_list).with_inserted_attribute(custom, float32([f32(1)])).with_inserted_attribute(attribute_position,
		float32x3([[f32(0), 0, 0]!]))
	assert m.attributes().map(it.attribute.id) == [u64(0), 8]
	assert m.get_vertex_size() == 16
}

fn test_primitives() {
	s := sphere(shape.Sphere{1}, sectors: 8, stacks: 4)
	assert s.count_vertices() == 9 * 5
	assert s.indices()?.len() == (8 * 4 * 2 - 2 * 8) * 3
	aabb := s.compute_aabb()?
	assert aabb.max.z == 1
	pl := plane(shape.Plane3d{})
	assert pl.count_vertices() == 4 && pl.indices()?.len() == 6
	c := circle(shape.Circle{}, resolution: 6)
	assert c.count_vertices() == 6 && c.indices()?.len() == 12
	assert approx3(c.attribute(attribute_position)?.as_float3()?[0], [f32(0), 0.5, 0]!)
	r := rectangle(shape.Rectangle{})
	assert r.count_vertices() == 4
	cb := cuboid(shape.cuboid(2, 4, 6))
	cbb := cb.compute_aabb()?
	assert cbb.max.to_array() == [f32(1), 2, 3]!
	t := triangle3d(shape.Triangle3d{})
	assert t.attribute(attribute_normal)?.as_float3()?[0] == [f32(0), 0, 1]!
}

fn test_mesh_plugin_and_mesh3d() {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(MeshPlugin{})
	mut w := a.world_mut()
	mut meshes := w.resource_mut[asset.Assets[Mesh]]()
	h := meshes.get_mut().add(cuboid(shape.Cuboid{}))
	e := w.spawn(Mesh3d{h})
	assert w.get[transform.Transform](e) != none
	assert w.resource[asset.Assets[Mesh]]().get(h.id)?.count_vertices() == 24
}
