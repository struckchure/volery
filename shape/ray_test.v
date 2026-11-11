// Bevy 0.20 crates/bevy_shape/src/ray.rs tests for `Ray2d` (T7b adds `Ray3d`'s).
module shape

import volery.math

fn v2(x f32, y f32) math.Vec2 {
	return math.vec2(x, y)
}

// ray.rs:132
fn test_intersect_plane_2d() {
	ray := ray2d(math.vec2_zero, math.dir2_y)

	// Orthogonal, and test that an inverse plane_normal has the same result
	assert ray.intersect_plane(math.vec2_y, plane2d(math.vec2_y))? == 1.0
	assert ray.intersect_plane(math.vec2_y, plane2d(math.vec2_neg_y))? == 1.0
	assert ray.intersect_plane(math.vec2_neg_y, plane2d(math.vec2_y)) == none
	assert ray.intersect_plane(math.vec2_neg_y, plane2d(math.vec2_neg_y)) == none

	// Diagonal
	assert ray.intersect_plane(math.vec2_y, plane2d(math.vec2_one))? == 1.0
	assert ray.intersect_plane(math.vec2_neg_y, plane2d(math.vec2_one)) == none

	// Parallel
	assert ray.intersect_plane(math.vec2_x, plane2d(math.vec2_x)) == none

	// Parallel with simulated rounding error
	assert ray.intersect_plane(math.vec2_x, plane2d(math.vec2_x + math.vec2_y.mul_scalar(f32_epsilon))) == none
}

// Our own: the point form.
fn test_plane_intersection_point_2d() {
	ray := ray2d(v2(1.0, 0.0), math.dir2_y)
	assert ray.plane_intersection_point(v2(0.0, 3.0), plane2d(math.vec2_y))? == v2(1.0, 3.0)
	assert ray.get_point(2.0) == v2(1.0, 2.0)
}
