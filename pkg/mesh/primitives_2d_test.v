module mesh

import volery.pkg.math
import volery.pkg.math.ops
import volery.pkg.shape

// Checks of the 2D primitive builders, with ports of the tests in Bevy's
// `primitives/dim2.rs`.

fn p2_close(a f32, b f32) bool {
	d := a - b
	return d < 1e-5 && d > -1e-5
}

fn p2_eq3(a [3]f32, b [3]f32) bool {
	return p2_close(a[0], b[0]) && p2_close(a[1], b[1]) && p2_close(a[2], b[2])
}

fn p2_eq2(a [2]f32, b [2]f32) bool {
	return p2_close(a[0], b[0]) && p2_close(a[1], b[1])
}

// p2_check asserts the vertex and index counts, indices in range, and
// unit +Z normals on every vertex.
fn p2_check(m Mesh, vertices int, indices int) {
	assert m.primitive_topology == .triangle_list
	assert m.count_vertices() == vertices
	idx := m.indices() or { panic('no indices') }
	assert idx.len() == indices
	for i in idx.to_u32() {
		assert i < u32(vertices)
	}
	ns := m.attribute(attribute_normal) or { panic('no normals') }.as_float3() or { panic('') }
	assert ns.len == vertices
	for n in ns {
		assert n == [f32(0), 0, 1]!
	}
	uvs := m.attribute(attribute_uv_0) or { panic('no uvs') }.as_float2() or { panic('') }
	assert uvs.len == vertices
}

fn p2_pos(m Mesh) [][3]f32 {
	return m.attribute(attribute_position) or { panic('') }.as_float3() or { panic('') }
}

fn p2_uv(m Mesh) [][2]f32 {
	return m.attribute(attribute_uv_0) or { panic('') }.as_float2() or { panic('') }
}

fn p2_idx(m Mesh) []u32 {
	return (m.indices() or { panic('') }).to_u32()
}

fn test_circular_sector_mesh() {
	m := circular_sector(shape.CircularSector{})
	p2_check(m, 33, 93)
	p := p2_pos(m)
	uv := p2_uv(m)
	assert p[0] == [f32(0), 0, 0]!
	assert uv[0] == [f32(0.5), 0.5]!
	// Default half angle 2π/3: the arc starts at -π/6 and ends at 7π/6.
	assert p2_eq3(p[1], [f32(0.4330127), -0.25, 0]!)
	assert p2_eq3(p[32], [f32(-0.4330127), -0.25, 0]!)
	assert p2_eq2(uv[1], [f32(0.9330127), 0.75]!)
	assert p2_idx(m)[..6] == [u32(0), 1, 2, 0, 2, 3]
	// Rotating the UV mask by π/2 rotates the UVs.
	r := circular_sector(shape.CircularSector{}, resolution: 3, uv_angle: pi32 / 2)
	p2_check(r, 4, 6)
	assert p2_eq2(p2_uv(r)[1], [f32(0.75), 0.0669873]!)
}

fn test_circular_segment_mesh() {
	m := circular_segment(shape.CircularSegment{})
	p2_check(m, 33, 93)
	p := p2_pos(m)
	// A major segment: the chord midpoint lies below the centre.
	assert p2_eq3(p[0], [f32(0), -0.25, 0]!)
	assert p2_eq2(p2_uv(m)[0], [f32(0.5), 0.75]!)
	assert p2_eq3(p[1], [f32(0.4330127), -0.25, 0]!)
}

fn test_annulus_mesh() {
	m := annulus(shape.Annulus{})
	p2_check(m, 66, 192)
	p := p2_pos(m)
	uv := p2_uv(m)
	assert p2_eq3(p[0], [f32(0), 0.5, 0]!)
	assert p2_eq3(p[1], [f32(0), 1, 0]!)
	// The seam vertices repeat the first ones with V = 1.
	assert p2_eq3(p[64], p[0]) && p2_eq3(p[65], p[1])
	assert uv[0] == [f32(0), 0]! && uv[1] == [f32(1), 0]! && uv[65] == [f32(1), 1]!
	assert p2_idx(m)[..6] == [u32(0), 1, 3, 3, 2, 0]
}

// Bevy's `test_annulus`.
fn test_annulus_distinct_positions() {
	m := annulus(shape.annulus(1.0, 1.2), resolution: 16)
	mut seen := map[string]bool{}
	for v in p2_pos(m) {
		seen['${v[0]},${v[1]},${v[2]}'] = true
	}
	assert seen.len == 32
}

fn test_rhombus_mesh() {
	m := rhombus(shape.rhombus(2, 4))
	p2_check(m, 4, 6)
	assert p2_pos(m) == [[f32(1), 0, 0]!, [f32(0), 2, 0]!, [f32(-1), 0, 0]!, [f32(0), -2, 0]!]
	assert p2_uv(m) == [[f32(1), 0.5]!, [f32(0.5), 0]!, [f32(0), 0.5]!, [f32(0.5), 1]!]
	assert p2_idx(m) == [u32(2), 0, 1, 2, 3, 0]
}

fn test_triangle2d_mesh() {
	m := triangle2d(shape.Triangle2d{})
	p2_check(m, 3, 3)
	assert p2_pos(m) == [[f32(0), 0.5, 0]!, [f32(-0.5), -0.5, 0]!, [f32(0.5), -0.5, 0]!]
	// The default triangle is counter-clockwise.
	assert p2_idx(m) == [u32(0), 1, 2]
	// a → b runs along U and c projects to 0.6 of it (an acute triangle).
	uv := p2_uv(m)
	assert uv[0] == [f32(0), 0]! && uv[1] == [f32(1), 0]! && p2_eq2(uv[2], [f32(0.6), 1]!)
	cw := triangle2d(shape.Triangle2d{}.reversed())
	p2_check(cw, 3, 3)
	assert p2_idx(cw) == [u32(2), 1, 0]
}

// Bevy's `test_regular_polygon`.
fn test_regular_polygon_mesh() {
	m := regular_polygon(shape.regular_polygon(7, 4))
	p2_check(m, 4, 6)
	p := p2_pos(m)
	uv := p2_uv(m)
	want_p := [[f32(0), 7, 0]!, [f32(-7), 0, 0]!, [f32(0), -7, 0]!, [f32(7), 0, 0]!]
	want_uv := [[f32(0.5), 0]!, [f32(0), 0.5]!, [f32(0.5), 1]!, [f32(1), 0.5]!]
	for i in 0 .. 4 {
		assert p2_eq3(p[i], want_p[i])
		assert p2_eq2(uv[i], want_uv[i])
	}
	p2_check(regular_polygon(shape.RegularPolygon{}), 6, 12)
}

// Bevy's `test_convex_polygon`.
fn test_convex_polygon_mesh() {
	poly := shape.convex_polygon([math.Vec2{-2, -1}, math.Vec2{2, -1}, math.Vec2{1, 3},
		math.Vec2{-1, 2}])!
	m := convex_polygon(poly)
	p2_check(m, 4, 6)
	assert p2_pos(m) == [[f32(-2), -1, 0]!, [f32(2), -1, 0]!, [f32(1), 3, 0]!, [f32(-1), 2, 0]!]
	assert p2_uv(m) == [[f32(0), 0]!, [f32(1), 0]!, [f32(0.75), 1]!, [f32(0.25), 0.75]!]
	assert p2_idx(m) == [u32(0), 1, 2, 0, 2, 3]
}

fn test_capsule2d_mesh() {
	m := capsule2d(shape.Capsule2d{})
	p2_check(m, 32, 90)
	p := p2_pos(m)
	uv := p2_uv(m)
	// The first vertex sits half a step (π/32) above +X on the top circle.
	theta := pi32 / 32
	assert p2_eq3(p[0], [f32(0.5) * ops.cos(theta), f32(0.5) * ops.sin(theta) + 0.5, 0]!)
	// Vertex 16 is the first of the bottom semicircle, just past -X.
	assert p2_eq3(p[16], [f32(-0.5) * ops.cos(theta), f32(-0.5) * ops.sin(theta) - 0.5, 0]!)
	// radius_frac = 0.5: the top cap's UVs fill V in [0, 0.5].
	assert p2_eq2(uv[0], [f32(0.5) * (ops.cos(theta) + 1), 0.5 * (1 - 0.5 * (ops.sin(theta) + 1))]!)
	for t in uv {
		assert t[1] >= 0 && t[1] <= 1
	}
	idx := p2_idx(m)
	assert idx[42..45] == [u32(0), 15, 16]
	assert idx[87..90] == [u32(16), 31, 0]
}

fn test_line_meshes_2d() {
	s := segment2d(shape.Segment2d{})
	assert s.primitive_topology == .line_list
	assert p2_pos(s) == [[f32(-0.5), 0, 0]!, [f32(0.5), 0, 0]!]
	assert p2_idx(s) == [u32(0), 1]
	pl := polyline2d(shape.Polyline2d{
		vertices: [math.Vec2{0, 0}, math.Vec2{1, 0}, math.Vec2{1, 1}]
	})
	assert pl.count_vertices() == 3
	assert p2_idx(pl) == [u32(0), 1, 1, 2]
}
