module mesh

import volery.pkg.math
import volery.pkg.math.ops
import volery.pkg.shape

// Meshing of the remaining 2D `volery.shape` primitives (Bevy's
// `primitives/dim2.rs`). Every mesh lies in the XY plane facing +Z; vertex
// order, UVs, indices and default resolutions follow Bevy.

const normal_z = [f32(0), 0, 1]!

fn flat_normals(n int) [][3]f32 {
	return [][3]f32{len: n, init: normal_z}
}

fn line_mesh(positions [][3]f32, indices []u32) Mesh {
	return Mesh.new(.line_list, image_default_usage())
		.with_inserted_attribute(attribute_position, float32x3(positions))
		.with_inserted_indices(indices_u32(indices))
}

// CircularMeshOptions are the vertex count of a circular sector or segment's
// arc and its UV mask rotation (Bevy's `CircularMeshUvMode::Mask { angle }`):
// the UVs map the shape onto a circle texture rotated by `uv_angle` radians.
@[params]
pub struct CircularMeshOptions {
pub:
	resolution u32 = 32
	uv_angle   f32
}

// arc_fan returns the arc's `resolution` vertices and UVs, from the right
// endpoint to the left one (shared by sector and segment).
fn arc_fan(arc shape.Arc2d, o CircularMeshOptions, mut p [][3]f32, mut uv [][2]f32) {
	first_angle := pi32 / 2 - arc.half_angle
	last_angle := pi32 / 2 + arc.half_angle
	last_i := f32(o.resolution - 1)
	for i in u32(0) .. o.resolution {
		angle := math.lerp(first_angle, last_angle, f32(i) / last_i)
		vertex := math.vec2_from_angle(angle).mul_scalar(arc.radius)
		t := math.vec2_from_angle(-(angle + o.uv_angle))
		p << [vertex.x, vertex.y, 0]!
		uv << [t.x * 0.5 + 0.5, t.y * 0.5 + 0.5]!
	}
}

fn arc_fan_indices(resolution u32) []u32 {
	mut idx := []u32{cap: int(resolution - 1) * 3}
	for i in u32(1) .. resolution {
		idx << [u32(0), i, i + 1]
	}
	return idx
}

// circular_sector meshes a circular sector as a fan from the centre
// (Bevy's `CircularSectorMeshBuilder`): `resolution + 1` vertices.
pub fn circular_sector(s shape.CircularSector, o CircularMeshOptions) Mesh {
	mut p := [][3]f32{cap: int(o.resolution + 1)}
	mut uv := [][2]f32{cap: int(o.resolution + 1)}
	p << [f32(0), 0, 0]!
	uv << [f32(0.5), 0.5]!
	arc_fan(s.arc, o, mut p, mut uv)
	return triangle_mesh(p, flat_normals(p.len), uv, arc_fan_indices(o.resolution))
}

// circular_segment meshes a circular segment as a fan from the chord
// midpoint (Bevy's `CircularSegmentMeshBuilder`): `resolution + 1` vertices.
pub fn circular_segment(s shape.CircularSegment, o CircularMeshOptions) Mesh {
	mut p := [][3]f32{cap: int(o.resolution + 1)}
	mut uv := [][2]f32{cap: int(o.resolution + 1)}
	mid := s.chord_midpoint()
	p << [mid.x, mid.y, 0]!
	t := math.vec2_from_angle(-o.uv_angle - pi32 / 2)
	k := f32(0.5) * (s.apothem() / s.radius())
	uv << [t.x * k + 0.5, t.y * k + 0.5]!
	arc_fan(s.arc, o, mut p, mut uv)
	return triangle_mesh(p, flat_normals(p.len), uv, arc_fan_indices(o.resolution))
}

// convex_polygon meshes a convex polygon as a fan from its first vertex,
// with UVs spanning its bounding box (Bevy's `ConvexPolygonMeshBuilder`).
pub fn convex_polygon(c shape.ConvexPolygon) Mesh {
	vs := c.vertices()
	mut mn := math.vec2_splat(math.f32_infinity)
	mut mx := math.vec2_splat(math.f32_neg_infinity)
	for v in vs {
		mn = mn.min(v)
		mx = mx.max(v)
	}
	size := (mx - mn).max(math.vec2_splat(math.f32_epsilon))
	mut p := [][3]f32{cap: vs.len}
	mut uv := [][2]f32{cap: vs.len}
	for v in vs {
		p << [v.x, v.y, 0]!
		t := (v - mn) / size
		uv << [t.x, t.y]!
	}
	mut idx := []u32{}
	for i in u32(2) .. u32(vs.len) {
		idx << [u32(0), i - 1, i]
	}
	return triangle_mesh(p, flat_normals(vs.len), uv, idx)
}

// regular_polygon meshes a regular polygon as an ellipse with `sides`
// vertices, the first at the top (Bevy's `RegularPolygonMeshBuilder`).
pub fn regular_polygon(r shape.RegularPolygon) Mesh {
	rr := r.circumcircle.radius
	return ellipse(shape.Ellipse{math.Vec2{rr, rr}}, resolution: r.sides)
}

// annulus meshes a ring between two circles (Bevy's `AnnulusMeshBuilder`):
// `(resolution + 1) * 2` vertices alternating inner and outer, the seam
// duplicated; U runs inner (0) to outer (1), V around the ring.
pub fn annulus(a shape.Annulus, o CircleMeshOptions) Mesh {
	res := o.resolution
	inner := a.inner_circle.radius
	outer := a.outer_circle.radius
	n := int(res + 1) * 2
	mut p := [][3]f32{cap: n}
	mut uv := [][2]f32{cap: n}
	step := 2 * pi32 / f32(res)
	for i in u32(0) .. res + 1 {
		theta := pi32 / 2 + f32(i % res) * step
		sin, cos := ops.sin_cos(theta)
		p << [cos * inner, sin * inner, 0]!
		p << [cos * outer, sin * outer, 0]!
		v := f32(i) / f32(res)
		uv << [f32(0), v]!
		uv << [f32(1), v]!
	}
	mut idx := []u32{cap: int(res) * 6}
	for i in u32(0) .. res {
		iv := 2 * i
		ov := 2 * i + 1
		idx << [iv, ov, ov + 2, ov + 2, iv + 2, iv]
	}
	return triangle_mesh(p, flat_normals(n), uv, idx)
}

// rhombus meshes a rhombus (Bevy's `RhombusMeshBuilder`).
pub fn rhombus(r shape.Rhombus) Mesh {
	h := r.half_diagonals.x
	v := r.half_diagonals.y
	p := [[h, f32(0), 0]!, [f32(0), v, 0]!, [-h, f32(0), 0]!, [f32(0), -v, 0]!]
	uv := [[f32(1), 0.5]!, [f32(0.5), 0]!, [f32(0), 0.5]!, [f32(0.5), 1]!]
	return triangle_mesh(p, flat_normals(4), uv, [u32(2), 0, 1, 2, 3, 0])
}

// triangle2d meshes a triangle facing +Z, reversing the indices of a
// clockwise triangle (Bevy's `Triangle2dMeshBuilder`).
pub fn triangle2d(t shape.Triangle2d) Mesh {
	a := t.vertices[0]
	b := t.vertices[1]
	c := t.vertices[2]
	t3 := shape.Triangle3d{[math.Vec3{a.x, a.y, 0}, math.Vec3{b.x, b.y, 0}, math.Vec3{c.x, c.y, 0}]!}
	p := [arr3(t3.vertices[0]), arr3(t3.vertices[1]), arr3(t3.vertices[2])]
	uvs := triangle_uv_coords(t3)
	idx := if t.winding_order() == .counter_clockwise {
		[u32(0), 1, 2]
	} else {
		[u32(2), 1, 0]
	}
	return triangle_mesh(p, flat_normals(3), uvs[..], idx)
}

// Capsule2dMeshOptions is the vertex count of each semicircle.
@[params]
pub struct Capsule2dMeshOptions {
pub:
	resolution u32 = 16
}

// capsule2d meshes a 2D capsule as two semicircle fans joined by the
// rectangle between them (Bevy's `Capsule2dMeshBuilder`): `2 * resolution`
// vertices.
pub fn capsule2d(c shape.Capsule2d, o Capsule2dMeshOptions) Mesh {
	res := o.resolution
	vertex_count := 2 * res
	mut p := [][3]f32{cap: int(vertex_count)}
	mut uv := [][2]f32{cap: int(vertex_count)}
	mut idx := []u32{cap: int(res - 2) * 6 + 6}
	radius := c.radius
	step := 2 * pi32 / f32(vertex_count)
	// Bevy offsets by half a step when the vertex count is even (always).
	start_angle := if vertex_count % 2 == 0 { step / 2 } else { f32(0) }
	radius_frac := c.radius / (c.half_length + c.radius)
	// Top semicircle.
	for i in u32(0) .. res {
		theta := start_angle + f32(i) * step
		sin, cos := ops.sin_cos(theta)
		p << [cos * radius, sin * radius + c.half_length, 0]!
		uv << [f32(0.5) * (cos + 1), radius_frac * (1 - f32(0.5) * (sin + 1))]!
	}
	for i in u32(1) .. res - 1 {
		idx << [u32(0), i, i + 1]
	}
	// The left half of the rectangle.
	idx << [u32(0), res - 1, res]
	// Bottom semicircle.
	for i in res .. vertex_count {
		theta := start_angle + f32(i) * step
		sin, cos := ops.sin_cos(theta)
		p << [cos * radius, sin * radius - c.half_length, 0]!
		uv << [f32(0.5) * (cos + 1), 1 - radius_frac * f32(0.5) * (sin + 1)]!
	}
	for i in u32(1) .. res - 1 {
		idx << [res, res + i, res + i + 1]
	}
	// The right half of the rectangle.
	idx << [res, vertex_count - 1, 0]
	return triangle_mesh(p, flat_normals(int(vertex_count)), uv, idx)
}

// segment2d meshes a segment as a line list (Bevy's `Segment2dMeshBuilder`).
pub fn segment2d(s shape.Segment2d) Mesh {
	a := s.vertices[0]
	b := s.vertices[1]
	return line_mesh([[a.x, a.y, f32(0)]!, [b.x, b.y, f32(0)]!], [u32(0), 1])
}

// polyline2d meshes a polyline as a line list (Bevy's
// `Polyline2dMeshBuilder`).
pub fn polyline2d(pl shape.Polyline2d) Mesh {
	mut p := [][3]f32{cap: pl.vertices.len}
	for v in pl.vertices {
		p << [v.x, v.y, 0]!
	}
	return line_mesh(p, polyline_indices(pl.vertices.len))
}

fn polyline_indices(n int) []u32 {
	mut idx := []u32{cap: (n - 1) * 2}
	for i in u32(0) .. u32(n - 1) {
		idx << [i, i + 1]
	}
	return idx
}
