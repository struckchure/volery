// Bevy 0.20 crates/bevy_shape/src/bounding/raycast2d.rs tests, with Bevy's
// names, values and tolerance (EPSILON = 0.001).
module shape

import volery.pkg.math
import volery.pkg.math.ops

const cast_epsilon = f32(0.001)

fn rv2(x f32, y f32) math.Vec2 {
	return math.vec2(x, y)
}

fn dir_xy(x f32, y f32) math.Dir2 {
	return math.dir2_from_xy(x, y) or { panic(err) }
}

struct RayCircleCase {
	test     RayCast2d
	volume   BoundingCircle
	expected f32
}

struct RayAabbCase {
	test     RayCast2d
	volume   Aabb2d
	expected f32
}

// raycast2d.rs:194
fn test_ray_intersection_circle_hits() {
	mut cases := []RayCircleCase{}
	// Hit the center of a centered bounding circle.
	cases << RayCircleCase{ray_cast2d(math.vec2_y.mul_scalar(-5.0), math.dir2_y, 90.0), bounding_circle(math.vec2_zero, 1.0), 4.0}
	// Hit the center of a centered bounding circle, but from the other side.
	cases << RayCircleCase{ray_cast2d(math.vec2_y.mul_scalar(5.0), math.dir2_y.neg(), 90.0), bounding_circle(math.vec2_zero, 1.0), 4.0}
	// Hit the center of an offset circle.
	cases << RayCircleCase{ray_cast2d(math.vec2_zero, math.dir2_y, 90.0), bounding_circle(math.vec2_y.mul_scalar(3.0), 2.0), 1.0}
	// Just barely hit the circle before the max distance.
	cases << RayCircleCase{ray_cast2d(math.vec2_x, math.dir2_y, 1.0), bounding_circle(math.vec2_one, 0.01), 0.99}
	// Hit a circle off-center.
	cases << RayCircleCase{ray_cast2d(math.vec2_x, math.dir2_y, 90.0), bounding_circle(math.vec2_y.mul_scalar(5.0), 2.0), 3.268}
	// Barely hit a circle on the side.
	cases << RayCircleCase{ray_cast2d(math.vec2_x.mul_scalar(0.99999), math.dir2_y, 90.0), bounding_circle(math.vec2_y.mul_scalar(5.0), 1.0), 4.996}
	for c in cases {
		assert c.test.intersects_circle(c.volume), '${c.expected}'
		actual := c.test.circle_intersection_at(c.volume) or { panic('no hit') }
		assert ops.abs(actual - c.expected) < cast_epsilon, '${c.expected} ${actual}'
		inverted := ray_cast2d(c.test.ray.origin, c.test.ray.direction.neg(), c.test.max)
		assert !inverted.intersects_circle(c.volume), '${c.expected}'
	}
}

// raycast2d.rs:252
fn test_ray_intersection_circle_misses() {
	mut cases := []RayCircleCase{}
	// The ray doesn't go in the right direction.
	cases << RayCircleCase{ray_cast2d(math.vec2_zero, math.dir2_x, 90.0), bounding_circle(math.vec2_y.mul_scalar(2.0), 1.0), 0}
	// Ray's alignment isn't enough to hit the circle.
	cases << RayCircleCase{ray_cast2d(math.vec2_zero, dir_xy(1.0, 1.0), 90.0), bounding_circle(math.vec2_y.mul_scalar(2.0), 1.0), 0}
	// The ray's maximum distance isn't high enough.
	cases << RayCircleCase{ray_cast2d(math.vec2_zero, math.dir2_y, 0.5), bounding_circle(math.vec2_y.mul_scalar(2.0), 1.0), 0}
	for c in cases {
		assert !c.test.intersects_circle(c.volume)
	}
}

// raycast2d.rs:278
fn test_ray_intersection_circle_inside() {
	volume := bounding_circle(math.vec2_splat(0.5), 1.0)
	for origin in [math.vec2_x, math.vec2_y, math.vec2_one, math.vec2_zero] {
		for direction in [math.dir2_x, math.dir2_y, math.dir2_x.neg(), math.dir2_y.neg()] {
			for max in [f32(0.0), 1.0, 900.0] {
				t := ray_cast2d(origin, direction, max)
				assert t.intersects_circle(volume), '${origin} ${direction} ${max}'
				actual := t.circle_intersection_at(volume) or { panic('no hit') }
				assert actual == 0.0, '${origin} ${direction} ${max}'
			}
		}
	}
}

// raycast2d.rs:302
fn test_ray_intersection_aabb_hits() {
	mut cases := []RayAabbCase{}
	// Hit the center of a centered aabb.
	cases << RayAabbCase{ray_cast2d(math.vec2_y.mul_scalar(-5.0), math.dir2_y, 90.0), aabb2d(math.vec2_zero, math.vec2_one), 4.0}
	// Hit the center of a centered aabb, but from the other side.
	cases << RayAabbCase{ray_cast2d(math.vec2_y.mul_scalar(5.0), math.dir2_y.neg(), 90.0), aabb2d(math.vec2_zero, math.vec2_one), 4.0}
	// Hit the center of an offset aabb.
	cases << RayAabbCase{ray_cast2d(math.vec2_zero, math.dir2_y, 90.0), aabb2d(math.vec2_y.mul_scalar(3.0), math.vec2_splat(2.0)), 1.0}
	// Just barely hit the aabb before the max distance.
	cases << RayAabbCase{ray_cast2d(math.vec2_x, math.dir2_y, 1.0), aabb2d(math.vec2_one, math.vec2_splat(0.01)), 0.99}
	// Hit an aabb off-center.
	cases << RayAabbCase{ray_cast2d(math.vec2_x, math.dir2_y, 90.0), aabb2d(math.vec2_y.mul_scalar(5.0), math.vec2_splat(2.0)), 3.0}
	// Barely hit an aabb on corner.
	cases << RayAabbCase{ray_cast2d(math.vec2_x.mul_scalar(-0.001), dir_xy(1.0, 1.0), 90.0), aabb2d(math.vec2_y.mul_scalar(2.0), math.vec2_one), 1.414}
	for c in cases {
		assert c.test.intersects_aabb(c.volume), '${c.expected}'
		actual := c.test.aabb_intersection_at(c.volume) or { panic('no hit') }
		assert ops.abs(actual - c.expected) < cast_epsilon, '${c.expected} ${actual}'
		inverted := ray_cast2d(c.test.ray.origin, c.test.ray.direction.neg(), c.test.max)
		assert !inverted.intersects_aabb(c.volume), '${c.expected}'
	}
}

// raycast2d.rs:360
fn test_ray_intersection_aabb_misses() {
	mut cases := []RayAabbCase{}
	// The ray doesn't go in the right direction.
	cases << RayAabbCase{ray_cast2d(math.vec2_zero, math.dir2_x, 90.0), aabb2d(math.vec2_y.mul_scalar(2.0), math.vec2_one), 0}
	// Ray's alignment isn't enough to hit the aabb.
	cases << RayAabbCase{ray_cast2d(math.vec2_zero, dir_xy(1.0, 0.99), 90.0), aabb2d(math.vec2_y.mul_scalar(2.0), math.vec2_one), 0}
	// The ray's maximum distance isn't high enough.
	cases << RayAabbCase{ray_cast2d(math.vec2_zero, math.dir2_y, 0.5), aabb2d(math.vec2_y.mul_scalar(2.0), math.vec2_one), 0}
	for c in cases {
		assert !c.test.intersects_aabb(c.volume)
	}
}

// raycast2d.rs:386
fn test_ray_intersection_aabb_inside() {
	volume := aabb2d(math.vec2_splat(0.5), math.vec2_one)
	for origin in [math.vec2_x, math.vec2_y, math.vec2_one, math.vec2_zero] {
		for direction in [math.dir2_x, math.dir2_y, math.dir2_x.neg(), math.dir2_y.neg()] {
			for max in [f32(0.0), 1.0, 900.0] {
				t := ray_cast2d(origin, direction, max)
				assert t.intersects_aabb(volume), '${origin} ${direction} ${max}'
				actual := t.aabb_intersection_at(volume) or { panic('no hit') }
				assert actual == 0.0, '${origin} ${direction} ${max}'
			}
		}
	}
}

struct AabbCastCase {
	test     AabbCast2d
	volume   Aabb2d
	expected f32
}

// raycast2d.rs:410
fn test_aabb_cast_hits() {
	mut cases := []AabbCastCase{}
	// Hit the center of the aabb, that a ray would've also hit.
	cases << AabbCastCase{aabb_cast2d(aabb2d(math.vec2_zero, math.vec2_one), math.vec2_zero, math.dir2_y, 90.0), aabb2d(math.vec2_y.mul_scalar(5.0), math.vec2_one), 3.0}
	// Hit the center of the aabb, but from the other side.
	cases << AabbCastCase{aabb_cast2d(aabb2d(math.vec2_zero, math.vec2_one), math.vec2_y.mul_scalar(10.0), math.dir2_y.neg(), 90.0), aabb2d(math.vec2_y.mul_scalar(5.0),
		math.vec2_one), 3.0}
	// Hit the edge of the aabb, that a ray would've missed.
	cases << AabbCastCase{aabb_cast2d(aabb2d(math.vec2_zero, math.vec2_one), math.vec2_x.mul_scalar(1.5), math.dir2_y, 90.0), aabb2d(math.vec2_y.mul_scalar(5.0),
		math.vec2_one), 3.0}
	// Hit the edge of the aabb, by casting an off-center AABB.
	cases << AabbCastCase{aabb_cast2d(aabb2d(math.vec2_x.mul_scalar(-2.0), math.vec2_one), math.vec2_x.mul_scalar(3.0), math.dir2_y, 90.0), aabb2d(math.vec2_y.mul_scalar(5.0),
		math.vec2_one), 3.0}
	for c in cases {
		assert c.test.intersects_aabb(c.volume), '${c.expected}'
		actual := c.test.aabb_collision_at(c.volume) or { panic('no hit') }
		assert ops.abs(actual - c.expected) < cast_epsilon, '${c.expected} ${actual}'
		inverted := ray_cast2d(c.test.ray.ray.origin, c.test.ray.ray.direction.neg(), c.test.ray.max)
		assert !inverted.intersects_aabb(c.volume), '${c.expected}'
	}
}

struct CircleCastCase {
	test     BoundingCircleCast
	volume   BoundingCircle
	expected f32
}

// raycast2d.rs:472
fn test_circle_cast_hits() {
	mut cases := []CircleCastCase{}
	// Hit the center of the bounding circle, that a ray would've also hit.
	cases << CircleCastCase{bounding_circle_cast(bounding_circle(math.vec2_zero, 1.0), math.vec2_zero, math.dir2_y, 90.0), bounding_circle(math.vec2_y.mul_scalar(5.0),
		1.0), 3.0}
	// Hit the center of the bounding circle, but from the other side.
	cases << CircleCastCase{bounding_circle_cast(bounding_circle(math.vec2_zero, 1.0), math.vec2_y.mul_scalar(10.0), math.dir2_y.neg(), 90.0), bounding_circle(math.vec2_y.mul_scalar(5.0),
		1.0), 3.0}
	// Hit the bounding circle off-center, that a ray would've missed.
	cases << CircleCastCase{bounding_circle_cast(bounding_circle(math.vec2_zero, 1.0), math.vec2_x.mul_scalar(1.5), math.dir2_y, 90.0), bounding_circle(math.vec2_y.mul_scalar(5.0),
		1.0), 3.677}
	// Hit the bounding circle off-center, by casting a circle that is
	// off-center.
	cases << CircleCastCase{bounding_circle_cast(bounding_circle(math.vec2_x.mul_scalar(-1.5),
		1.0), math.vec2_x.mul_scalar(3.0), math.dir2_y, 90.0), bounding_circle(math.vec2_y.mul_scalar(5.0),
		1.0), 3.677}
	for c in cases {
		assert c.test.intersects_circle(c.volume), '${c.expected}'
		actual := c.test.circle_collision_at(c.volume) or { panic('no hit') }
		assert ops.abs(actual - c.expected) < cast_epsilon, '${c.expected} ${actual}'
		inverted := ray_cast2d(c.test.ray.ray.origin, c.test.ray.ray.direction.neg(), c.test.ray.max)
		assert !inverted.intersects_circle(c.volume), '${c.expected}'
	}
}

// --- our own -------------------------------------------------------------------

// The cached reciprocal direction; a ray parallel to an axis has an infinite
// component, which the NaN-ignoring slab test handles (spec §3.4).
fn test_ray_cast2d_direction_recip_and_axis_parallel() {
	t := ray_cast2d_from_ray(ray2d(rv2(0.0, -5.0), math.dir2_y), 90.0)
	assert t.direction_recip() == rv2(math.f32_infinity, 1.0)
	// The ray runs along x = 1, the box's right edge: (inf * 0) is NaN, ignored.
	edge := Aabb2d{
		min: rv2(-1.0, -1.0)
		max: rv2(1.0, 1.0)
	}
	hit := ray_cast2d(rv2(1.0, -5.0), math.dir2_y, 90.0).aabb_intersection_at(edge) or {
		panic('no hit')
	}
	assert hit == 4.0
	// A cast from inside both volumes reports 0.
	assert aabb_cast2d_from_ray(aabb2d(math.vec2_zero, math.vec2_one), ray2d(math.vec2_zero,
		math.dir2_x), 1.0).aabb_collision_at(aabb2d(math.vec2_zero, math.vec2_one)) or { -1 } == 0.0
	assert bounding_circle_cast_from_ray(bounding_circle(math.vec2_zero, 1.0), ray2d(math.vec2_zero,
		math.dir2_x), 1.0).circle_collision_at(bounding_circle(math.vec2_zero, 1.0)) or { -1 } == 0.0
}
