// Bevy 0.20 crates/bevy_shape/src/polygon.rs tests, plus degenerate cases
// that exercise the sweep line's equal-key behaviour.
module shape

import volery.pkg.math

fn v2(x f32, y f32) math.Vec2 {
	return math.vec2(x, y)
}

// polygon.rs:303
fn test_complex_polygon() {
	// A square with one side punching through the opposite side.
	mut verts := [math.vec2_zero, math.vec2_x, math.vec2_one, math.vec2_y, v2(2.0, 0.5)]
	assert !is_polygon_simple(verts)
	// A square with a vertex from one side touching the opposite side.
	verts = [math.vec2_zero, math.vec2_x, math.vec2_one, math.vec2_y, v2(1.0, 0.5)]
	assert !is_polygon_simple(verts)
	// A square with one side touching the opposite side.
	verts = [math.vec2_zero, math.vec2_x, math.vec2_one, math.vec2_y, v2(1.0, 0.6), v2(1.0, 0.4)]
	assert !is_polygon_simple(verts)
	// Four points lying on a line
	verts = [math.vec2_one, v2(3.0, 2.0), v2(5.0, 3.0), math.vec2_neg_x]
	assert !is_polygon_simple(verts)
	// Three points lying on a line
	verts = [math.vec2_one, v2(3.0, 2.0), math.vec2_neg_x]
	assert !is_polygon_simple(verts)
	// Two identical points and one other point
	verts = [math.vec2_one, math.vec2_one, math.vec2_neg_x]
	assert !is_polygon_simple(verts)
	// Two triangles with one shared side
	verts = [math.vec2_zero, math.vec2_x, math.vec2_y, math.vec2_one, math.vec2_x, math.vec2_y]
	assert !is_polygon_simple(verts)
}

// polygon.rs:341
fn test_simple_polygon() {
	// A square
	verts := [math.vec2_zero, math.vec2_x, math.vec2_one, math.vec2_y]
	assert is_polygon_simple(verts)
	empty := []math.Vec2{}
	assert is_polygon_simple(empty)
}

// Our own: shapes with several edges at the same heights (equal sweep-line
// keys) and a bow-tie.
fn test_polygon_simplicity_more_shapes() {
	// An L shape: simple, several horizontal edges.
	assert is_polygon_simple([v2(0, 0), v2(2, 0), v2(2, 1), v2(1, 1), v2(1, 2), v2(0, 2)])
	// A regular octagon: simple.
	assert is_polygon_simple(regular_polygon(1.0, 8).vertices(0.0))
	// A bow-tie: its two long edges cross.
	assert !is_polygon_simple([v2(0, 0), v2(2, 2), v2(2, 0), v2(0, 2)])
	// Two vertices only: simple by definition.
	assert is_polygon_simple([v2(0, 0), v2(1, 1)])
}

fn test_total_cmp() {
	nan := math.f32_nan
	neg_zero := f32(0) * f32(-1)
	assert total_cmp(neg_zero, f32(0.0)) == -1
	assert total_cmp(f32(0.0), neg_zero) == 1
	assert total_cmp(f32(1), f32(1)) == 0
	assert total_cmp(f32(-1), f32(1)) == -1
	assert total_cmp(math.f32_infinity, nan) == -1
	assert total_cmp(math.f32_neg_infinity, f32(-1e38)) == -1
}
