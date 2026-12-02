module mesh

import volery.pkg.math
import volery.pkg.math.ops
import volery.pkg.shape

// Checks of the 3D primitive builders, with ports of the tests in Bevy's
// `primitives/dim3/*.rs`.

fn p3_close(a f32, b f32) bool {
	d := a - b
	return d < 1e-5 && d > -1e-5
}

fn p3_eq3(a [3]f32, b [3]f32) bool {
	return p3_close(a[0], b[0]) && p3_close(a[1], b[1]) && p3_close(a[2], b[2])
}

fn p3_eq2(a [2]f32, b [2]f32) bool {
	return p3_close(a[0], b[0]) && p3_close(a[1], b[1])
}

fn p3_pos(m Mesh) [][3]f32 {
	return m.attribute(attribute_position) or { panic('') }.as_float3() or { panic('') }
}

fn p3_nrm(m Mesh) [][3]f32 {
	return m.attribute(attribute_normal) or { panic('') }.as_float3() or { panic('') }
}

fn p3_uv(m Mesh) [][2]f32 {
	return m.attribute(attribute_uv_0) or { panic('') }.as_float2() or { panic('') }
}

fn p3_idx(m Mesh) []u32 {
	return (m.indices() or { panic('') }).to_u32()
}

// p3_check asserts the vertex and index counts, indices in range, and unit
// normals on every vertex except those listed in `zero_normals`.
fn p3_check(m Mesh, vertices int, indices int, zero_normals []int) {
	assert m.primitive_topology == .triangle_list
	assert m.count_vertices() == vertices
	idx := p3_idx(m)
	assert idx.len == indices
	for i in idx {
		assert i < u32(vertices)
	}
	ns := p3_nrm(m)
	assert ns.len == vertices
	assert p3_uv(m).len == vertices
	for i, n in ns {
		len := math.Vec3{n[0], n[1], n[2]}.length()
		if i in zero_normals {
			assert len == 0
		} else {
			assert p3_close(len, 1)
		}
	}
}

fn test_cylinder_mesh() {
	m := cylinder(shape.Cylinder{})
	p3_check(m, 130, 372, [])
	p := p3_pos(m)
	n := p3_nrm(m)
	uv := p3_uv(m)
	assert p[0] == [f32(0.5), -0.5, 0]! && n[0] == [f32(1), 0, 0]! && uv[0] == [
		f32(0),
		0,
	]!
	assert p3_eq3(p[33], [f32(0.5), 0.5, 0]!) && uv[33] == [f32(0), 1]!
	assert p3_eq3(p[32], p[0]) && uv[32] == [f32(1), 0]!
	// Top cap, then bottom cap.
	assert p3_eq3(p[66], [f32(0.5), 0.5, 0]!) && n[66] == [f32(0), 1, 0]!
	assert uv[66] == [f32(1), 0.5]!
	assert p3_eq3(p[98], [f32(0.5), -0.5, 0]!) && n[98] == [f32(0), -1, 0]!
	idx := p3_idx(m)
	assert idx[..6] == [u32(0), 33, 1, 33, 34, 1]
	assert idx[192..195] == [u32(66), 68, 67]
	assert idx[282..285] == [u32(98), 99, 100]

	p3_check(cylinder(shape.Cylinder{}, caps: false), 66, 192, [])
	p3_check(cylinder(shape.Cylinder{}, resolution: 4, segments: 3), 28, 84, [])
	bottom := p3_pos(cylinder(shape.cylinder(1, 2), anchor: .bottom))
	assert bottom[0][1] == 0
	top := p3_pos(cylinder(shape.cylinder(1, 2), anchor: .top))
	assert top[0][1] == -2
}

// Bevy's `cone_mesh`.
fn test_cone_mesh() {
	m := cone(shape.Cone{
		radius: 0.5
		height: 1
	}, resolution: 4)
	p3_check(m, 9, 18, [0])
	want_p := [
		[f32(0), 0.5, 0]!,
		[f32(0.5), -0.5, 0]!,
		[f32(0), -0.5, 0.5]!,
		[f32(-0.5), -0.5, 0]!,
		[f32(0), -0.5, -0.5]!,
		[f32(0.5), -0.5, 0]!,
		[f32(0), -0.5, 0.5]!,
		[f32(-0.5), -0.5, 0]!,
		[f32(0), -0.5, -0.5]!,
	]
	pn := math.Vec2{0.5, -1}.perp().normalize()
	x := pn.x
	y := pn.y
	want_n := [
		[f32(0), 0, 0]!,
		[x, y, 0]!,
		[f32(0), y, x]!,
		[-x, y, 0]!,
		[f32(0), y, -x]!,
		[f32(0), -1, 0]!,
		[f32(0), -1, 0]!,
		[f32(0), -1, 0]!,
		[f32(0), -1, 0]!,
	]
	p := p3_pos(m)
	n := p3_nrm(m)
	for i in 0 .. 9 {
		assert p3_eq3(p[i], want_p[i])
		assert p3_eq3(n[i], want_n[i])
	}
	assert p3_idx(m) == [u32(0), 2, 1, 0, 3, 2, 0, 4, 3, 0, 1, 4, 5, 6, 7, 5, 7, 8]

	p3_check(cone(shape.Cone{}), 65, 186, [0])
	tip := p3_pos(cone(shape.Cone{}, anchor: .tip))
	assert tip[0][1] == 0
	base := p3_pos(cone(shape.Cone{}, anchor: .base))
	assert base[1][1] == 0
}

fn test_conical_frustum_mesh() {
	m := conical_frustum(shape.ConicalFrustum{})
	p3_check(m, 130, 372, [])
	p := p3_pos(m)
	n := p3_nrm(m)
	assert p[0] == [f32(0.5), -0.25, 0]!
	assert p3_eq3(p[33], [f32(0.25), 0.25, 0]!)
	assert p3_eq3(n[0], [f32(0.8944272), 0.4472136, 0]!)
	assert p3_eq3(p[66], [f32(0.25), 0.25, 0]!) && n[66] == [f32(0), 1, 0]!
	assert p3_eq3(p[98], [f32(0.5), -0.25, 0]!) && n[98] == [f32(0), -1, 0]!
	p3_check(conical_frustum(shape.ConicalFrustum{}, resolution: 4, segments: 3), 28, 84,
		[])
}

fn test_torus_mesh() {
	m := torus(shape.Torus{})
	p3_check(m, 825, 4608, [])
	p := p3_pos(m)
	n := p3_nrm(m)
	uv := p3_uv(m)
	assert p[0] == [f32(1), 0, 0]! && n[0] == [f32(1), 0, 0]! && uv[0] == [f32(0), 0]!
	// A quarter way round the tube: on top of it.
	assert p3_eq3(p[6], [f32(0.75), 0.25, 0]!) && p3_eq3(n[6], [f32(0), 1, 0]!)
	assert uv[6] == [f32(0), 0.25]!
	assert uv[824] == [f32(1), 1]!
	assert p3_idx(m)[..6] == [u32(0), 1, 25, 1, 26, 25]
	half := torus(shape.Torus{}, angle_end: pi32, major_resolution: 8, minor_resolution: 4)
	p3_check(half, 45, 192, [])
	assert p3_eq3(p3_pos(half)[40], [f32(-1), 0, 0]!)
}

fn test_capsule3d_mesh() {
	m := capsule3d(shape.Capsule3d{})
	p3_check(m, 592, 3072, [])
	p := p3_pos(m)
	n := p3_nrm(m)
	uv := p3_uv(m)
	// North pole fan, then hemisphere rows, the equators and the south.
	assert p[0] == [f32(0), 1, 0]! && n[0] == [f32(0), 1, 0]!
	assert uv[0] == [f32(1) - 0.5 / 32, 1]!
	s := ops.sin(pi32 / 16)
	c := ops.cos(pi32 / 16)
	assert p3_eq3(p[32], [f32(0.5) * s, 0.5 + 0.5 * c, 0]!)
	assert p3_eq3(n[32], [s, c, 0]!)
	// Aspect profile: radius / (2 * half_length + 2 * radius) = 0.25.
	assert p3_eq3(p[263], [f32(0.5), 0.5, 0]!) && p3_eq3(n[263], [f32(1), 0, 0]!)
	assert uv[263] == [f32(1), 0.75]!
	assert p3_eq3(p[296], [f32(0.5), -0.5, 0]!) && uv[296] == [f32(1), 0.25]!
	assert p[560] == [f32(0), -1, 0]! && n[560] == [f32(0), -1, 0]!
	idx := p3_idx(m)
	assert idx[..3] == [u32(0), 32, 33]
	assert idx[3072 - 96..3072 - 93] == [u32(560), 528, 527]

	ringed := capsule3d(shape.Capsule3d{}, rings: 2)
	p3_check(ringed, 658, 3456, [])
	// The cylinder rings split the cylinder into thirds.
	assert p3_eq3(p3_pos(ringed)[296], [f32(0.5), 0.5 - f32(1) / 3, 0]!)
	uniform := p3_uv(capsule3d(shape.Capsule3d{}, uv_profile: .uniform))
	assert p3_eq2(uniform[263], [f32(1), 1 - f32(8) / 17]!)
	fixed := p3_uv(capsule3d(shape.Capsule3d{}, uv_profile: .fixed))
	assert p3_eq2(fixed[296], [f32(1), f32(1) / 3]!)
}

// Bevy's `uv_test` in `triangle3d.rs`.
fn test_triangle_uv_coords() {
	mut t := shape.triangle3d(math.Vec3{0, 0, 0}, math.Vec3{2, 0, 0}, math.Vec3{-1, 1, 0})
	mut uv := triangle_uv_coords(t)
	assert uv == [[f32(1) / 3, 0]!, [f32(1), 0]!, [f32(0), 1]!]!
	t.vertices[2] = math.Vec3{3, 1, 0}
	uv = triangle_uv_coords(t)
	assert uv == [[f32(0), 0]!, [f32(2) / 3, 0]!, [f32(1), 1]!]!
	t.vertices[2] = math.Vec3{2, 1, 0}
	uv = triangle_uv_coords(t)
	assert uv == [[f32(0), 0]!, [f32(1), 0]!, [f32(1), 1]!]!
}

fn test_tetrahedron_mesh() {
	for tet in [shape.Tetrahedron{},
		shape.tetrahedron(math.Vec3{0, 0, 0}, math.Vec3{1, 0, 0}, math.Vec3{0, 1, 0}, math.Vec3{0, 0, 1})] {
		m := tetrahedron(tet)
		p3_check(m, 12, 12, [])
		assert p3_idx(m) == []u32{len: 12, init: u32(index)}
		p := p3_pos(m)
		n := p3_nrm(m)
		centroid := tet.centroid()
		for f in 0 .. 4 {
			a := math.Vec3{p[3 * f][0], p[3 * f][1], p[3 * f][2]}
			// Every face points away from the centroid.
			nn := math.Vec3{n[3 * f][0], n[3 * f][1], n[3 * f][2]}
			assert nn.dot(a - centroid) > 0
		}
	}
	// The default tetrahedron is negatively oriented, so its first face
	// (b, c, d) is reversed to (d, c, b).
	m := tetrahedron(shape.Tetrahedron{})
	p := p3_pos(m)
	assert p[..3] == [[f32(0.5), -0.5, -0.5]!, [f32(-0.5), -0.5, 0.5]!, [f32(-0.5), 0.5, -0.5]!]
	// Regular faces are acute: c maps to the middle of the top edge.
	uv := p3_uv(m)
	assert uv[0] == [f32(0), 0]! && uv[1] == [f32(1), 0]! && p3_eq2(uv[2], [f32(0.5), 1]!)
}

// Bevy's `segment3d_mesh_builder`.
fn test_line_meshes_3d() {
	s := segment3d(shape.segment3d(math.Vec3{}, math.Vec3{1, 0, 0}))
	assert s.primitive_topology == .line_list
	assert s.count_vertices() == 2
	assert p3_idx(s).len == 2
	pl := polyline3d(shape.polyline3d_with_subdivisions(math.Vec3{}, math.Vec3{3, 0, 0},
		2))
	assert pl.primitive_topology == .line_list
	assert pl.count_vertices() == 4
	assert p3_idx(pl) == [u32(0), 1, 1, 2, 2, 3]
	assert p3_pos(pl)[2] == [f32(2), 0, 0]!
}
