// Bevy 0.20 crates/bevy_shape/src/ray.rs tests for `Ray2d` and `Ray3d`.
module shape

import volery.pkg.math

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

fn v3(x f32, y f32, z f32) math.Vec3 {
	return math.vec3(x, y, z)
}

// ray.rs:170
fn test_intersect_plane_3d() {
	ray := ray3d(math.vec3_zero, math.dir3_z)

	// Orthogonal, and test that an inverse plane_normal has the same result
	assert ray.intersect_plane(math.vec3_z, infinite_plane3d(math.vec3_z))? == 1.0
	assert ray.intersect_plane(math.vec3_z, infinite_plane3d(math.vec3_neg_z))? == 1.0
	assert ray.intersect_plane(math.vec3_neg_z, infinite_plane3d(math.vec3_z)) == none
	assert ray.intersect_plane(math.vec3_neg_z, infinite_plane3d(math.vec3_neg_z)) == none

	// Diagonal
	assert ray.intersect_plane(math.vec3_z, infinite_plane3d(math.vec3_one))? == 1.0
	assert ray.intersect_plane(math.vec3_neg_z, infinite_plane3d(math.vec3_one)) == none

	// Parallel
	assert ray.intersect_plane(math.vec3_x, infinite_plane3d(math.vec3_x)) == none

	// Parallel with simulated rounding error
	assert ray.intersect_plane(math.vec3_x, infinite_plane3d(math.vec3_x + math.vec3_z.mul_scalar(f32_epsilon))) == none
}

// Our own: the point form.
fn test_plane_intersection_point_3d() {
	ray := ray3d(v3(1.0, 2.0, 0.0), math.dir3_z)
	assert ray.plane_intersection_point(v3(0.0, 0.0, 3.0), infinite_plane3d(math.vec3_z))? == v3(1.0,
		2.0, 3.0)
	assert ray.get_point(2.0) == v3(1.0, 2.0, 2.0)
	assert segment3d_from_ray_and_length(ray, 1.0).point2() == v3(1.0, 2.0, 1.0)
}
