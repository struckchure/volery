// Bevy 0.20 crates/bevy_shape/src/bounding/raycast3d.rs tests, with Bevy's
// names, values and tolerance (EPSILON = 0.001). Bevy passes `Vec3` origins
// and `Dir3` directions (`impl Into<Vec3A>` / `Into<Dir3A>`); here they are
// `Vec3A` / `Dir3A`.
module shape

import volery.pkg.math
import volery.pkg.math.ops

const cast3_epsilon = f32(0.001)

fn r3(x f32, y f32, z f32) math.Vec3A {
	return math.vec3a(x, y, z)
}

fn dir3a_xyz(x f32, y f32, z f32) math.Dir3A {
	return math.dir3a_from_xyz(x, y, z) or { panic(err) }
}

fn inverted_ray3(test RayCast3d) RayCast3d {
	return ray_cast3d(test.origin, test.direction.neg(), test.max)
}

struct RaySphereCase {
	test     RayCast3d
	volume   BoundingSphere
	expected f32
}

struct RayAabb3Case {
	test     RayCast3d
	volume   Aabb3d
	expected f32
}

// raycast3d.rs:206
fn test_ray_intersection_sphere_hits() {
	mut cases := []RaySphereCase{}
	// Hit the center of a centered bounding sphere.
	cases << RaySphereCase{ray_cast3d(math.vec3a_y.mul_scalar(-5.0), math.dir3a_y, 90.0), bounding_sphere(math.vec3a_zero, 1.0), 4.0}
	// Hit the center of a centered bounding sphere, but from the other side.
	cases << RaySphereCase{ray_cast3d(math.vec3a_y.mul_scalar(5.0), math.dir3a_y.neg(), 90.0), bounding_sphere(math.vec3a_zero, 1.0), 4.0}
	// Hit the center of an offset sphere.
	cases << RaySphereCase{ray_cast3d(math.vec3a_zero, math.dir3a_y, 90.0), bounding_sphere(math.vec3a_y.mul_scalar(3.0), 2.0), 1.0}
	// Just barely hit the sphere before the max distance.
	cases << RaySphereCase{ray_cast3d(math.vec3a_x, math.dir3a_y, 1.0), bounding_sphere(r3(1.0, 1.0, 0.0), 0.01), 0.99}
	// Hit a sphere off-center.
	cases << RaySphereCase{ray_cast3d(math.vec3a_x, math.dir3a_y, 90.0), bounding_sphere(math.vec3a_y.mul_scalar(5.0), 2.0), 3.268}
	// Barely hit a sphere on the side.
	cases << RaySphereCase{ray_cast3d(math.vec3a_x.mul_scalar(0.99999), math.dir3a_y, 90.0), bounding_sphere(math.vec3a_y.mul_scalar(5.0), 1.0), 4.996}
	for c in cases {
		assert c.test.intersects_sphere(c.volume), 'expected distance ${c.expected}'
		actual := c.test.sphere_intersection_at(c.volume) or { panic('no hit') }
		assert ops.abs(actual - c.expected) < cast3_epsilon, 'expected ${c.expected}, got ${actual}'
		assert !inverted_ray3(c.test).intersects_sphere(c.volume), 'expected distance ${c.expected}'
	}
}

// raycast3d.rs:264
fn test_ray_intersection_sphere_misses() {
	mut cases := []RaySphereCase{}
	// The ray doesn't go in the right direction.
	cases << RaySphereCase{ray_cast3d(math.vec3a_zero, math.dir3a_x, 90.0), bounding_sphere(math.vec3a_y.mul_scalar(2.0), 1.0), 0}
	// The ray's alignment isn't enough to hit the sphere.
	cases << RaySphereCase{ray_cast3d(math.vec3a_zero, dir3a_xyz(1.0, 1.0, 1.0), 90.0), bounding_sphere(math.vec3a_y.mul_scalar(2.0), 1.0), 0}
	// The ray's maximum distance isn't high enough.
	cases << RaySphereCase{ray_cast3d(math.vec3a_zero, math.dir3a_y, 0.5), bounding_sphere(math.vec3a_y.mul_scalar(2.0), 1.0), 0}
	for c in cases {
		assert !c.test.intersects_sphere(c.volume)
	}
}

fn inside_origins() []math.Vec3A {
	return [math.vec3a_x, math.vec3a_y, math.vec3a_one, math.vec3a_zero]
}

fn inside_directions() []math.Dir3A {
	return [math.dir3a_x, math.dir3a_y, math.dir3a_z, math.dir3a_x.neg(), math.dir3a_y.neg(),
		math.dir3a_z.neg()]
}

// raycast3d.rs:290
fn test_ray_intersection_sphere_inside() {
	volume := bounding_sphere(math.vec3a_splat(0.5), 1.0)
	for origin in inside_origins() {
		for direction in inside_directions() {
			for max in [f32(0.0), 1.0, 900.0] {
				test := ray_cast3d(origin, direction, max)
				assert test.intersects_sphere(volume), 'origin ${origin}, direction ${direction}, max ${max}'
				actual := test.sphere_intersection_at(volume) or { panic('no hit') }
				assert actual == 0.0, 'origin ${origin}, direction ${direction}, max ${max}'
			}
		}
	}
}

// raycast3d.rs:314
fn test_ray_intersection_aabb_hits() {
	mut cases := []RayAabb3Case{}
	// Hit the center of a centered aabb.
	cases << RayAabb3Case{ray_cast3d(math.vec3a_y.mul_scalar(-5.0), math.dir3a_y, 90.0), aabb3d(math.vec3a_zero, math.vec3a_one), 4.0}
	// Hit the center of a centered aabb, but from the other side.
	cases << RayAabb3Case{ray_cast3d(math.vec3a_y.mul_scalar(5.0), math.dir3a_y.neg(), 90.0), aabb3d(math.vec3a_zero, math.vec3a_one), 4.0}
	// Hit the center of an offset aabb.
	cases << RayAabb3Case{ray_cast3d(math.vec3a_zero, math.dir3a_y, 90.0), aabb3d(math.vec3a_y.mul_scalar(3.0), math.vec3a_splat(2.0)), 1.0}
	// Just barely hit the aabb before the max distance.
	cases << RayAabb3Case{ray_cast3d(math.vec3a_x, math.dir3a_y, 1.0), aabb3d(r3(1.0, 1.0, 0.0), math.vec3a_splat(0.01)), 0.99}
	// Hit an aabb off-center.
	cases << RayAabb3Case{ray_cast3d(math.vec3a_x, math.dir3a_y, 90.0), aabb3d(math.vec3a_y.mul_scalar(5.0), math.vec3a_splat(2.0)), 3.0}
	// Barely hit an aabb on corner.
	cases << RayAabb3Case{ray_cast3d(math.vec3a_x.mul_scalar(-0.001), dir3a_xyz(1.0, 1.0, 1.0), 90.0), aabb3d(math.vec3a_y.mul_scalar(2.0), math.vec3a_one), 1.732}
	for c in cases {
		assert c.test.intersects_aabb(c.volume), 'expected distance ${c.expected}'
		actual := c.test.aabb_intersection_at(c.volume) or { panic('no hit') }
		assert ops.abs(actual - c.expected) < cast3_epsilon, 'expected ${c.expected}, got ${actual}'
		assert !inverted_ray3(c.test).intersects_aabb(c.volume), 'expected distance ${c.expected}'
	}
}

// raycast3d.rs:372
fn test_ray_intersection_aabb_misses() {
	mut cases := []RayAabb3Case{}
	// The ray doesn't go in the right direction.
	cases << RayAabb3Case{ray_cast3d(math.vec3a_zero, math.dir3a_x, 90.0), aabb3d(math.vec3a_y.mul_scalar(2.0), math.vec3a_one), 0}
	// The ray's alignment isn't enough to hit the aabb.
	cases << RayAabb3Case{ray_cast3d(math.vec3a_zero, dir3a_xyz(1.0, 0.99, 1.0), 90.0), aabb3d(math.vec3a_y.mul_scalar(2.0), math.vec3a_one), 0}
	// The ray's maximum distance isn't high enough.
	cases << RayAabb3Case{ray_cast3d(math.vec3a_zero, math.dir3a_y, 0.5), aabb3d(math.vec3a_y.mul_scalar(2.0), math.vec3a_one), 0}
	for c in cases {
		assert !c.test.intersects_aabb(c.volume)
	}
}

// raycast3d.rs:398
fn test_ray_intersection_aabb_inside() {
	volume := aabb3d(math.vec3a_splat(0.5), math.vec3a_one)
	for origin in inside_origins() {
		for direction in inside_directions() {
			for max in [f32(0.0), 1.0, 900.0] {
				test := ray_cast3d(origin, direction, max)
				assert test.intersects_aabb(volume), 'origin ${origin}, direction ${direction}, max ${max}'
				actual := test.aabb_intersection_at(volume) or { panic('no hit') }
				assert actual == 0.0, 'origin ${origin}, direction ${direction}, max ${max}'
			}
		}
	}
}

// raycast3d.rs:422
fn test_aabb_cast_hits() {
	mut cases := []AabbCast3dCase{}
	// Hit the center of the aabb, that a ray would've also hit.
	cases << AabbCast3dCase{aabb_cast3d(aabb3d(math.vec3a_zero, math.vec3a_one), math.vec3a_zero, math.dir3a_y, 90.0), aabb3d(math.vec3a_y.mul_scalar(5.0), math.vec3a_one), 3.0}
	// Hit the center of the aabb, but from the other side.
	cases << AabbCast3dCase{aabb_cast3d(aabb3d(math.vec3a_zero, math.vec3a_one), math.vec3a_y.mul_scalar(10.0), math.dir3a_y.neg(), 90.0), aabb3d(math.vec3a_y.mul_scalar(5.0), math.vec3a_one), 3.0}
	// Hit the edge of the aabb, that a ray would've missed.
	cases << AabbCast3dCase{aabb_cast3d(aabb3d(math.vec3a_zero, math.vec3a_one), math.vec3a_x.mul_scalar(1.5), math.dir3a_y, 90.0), aabb3d(math.vec3a_y.mul_scalar(5.0), math.vec3a_one), 3.0}
	// Hit the edge of the aabb, by casting an off-center AABB.
	cases << AabbCast3dCase{aabb_cast3d(aabb3d(math.vec3a_x.mul_scalar(-2.0), math.vec3a_one), math.vec3a_x.mul_scalar(3.0), math.dir3a_y, 90.0), aabb3d(math.vec3a_y.mul_scalar(5.0), math.vec3a_one), 3.0}
	for c in cases {
		assert c.test.intersects_aabb(c.volume), 'expected distance ${c.expected}'
		actual := c.test.aabb_collision_at(c.volume) or { panic('no hit') }
		assert ops.abs(actual - c.expected) < cast3_epsilon, 'expected ${c.expected}, got ${actual}'
		assert !inverted_ray3(c.test.ray).intersects_aabb(c.volume), 'expected distance ${c.expected}'
	}
}

struct AabbCast3dCase {
	test     AabbCast3d
	volume   Aabb3d
	expected f32
}

struct SphereCastCase {
	test     BoundingSphereCast
	volume   BoundingSphere
	expected f32
}

// raycast3d.rs:483
fn test_sphere_cast_hits() {
	mut cases := []SphereCastCase{}
	// Hit the center of the bounding sphere, that a ray would've also hit.
	cases << SphereCastCase{bounding_sphere_cast(bounding_sphere(math.vec3a_zero, 1.0), math.vec3a_zero, math.dir3a_y, 90.0), bounding_sphere(math.vec3a_y.mul_scalar(5.0), 1.0), 3.0}
	// Hit the center of the bounding sphere, but from the other side.
	cases << SphereCastCase{bounding_sphere_cast(bounding_sphere(math.vec3a_zero, 1.0), math.vec3a_y.mul_scalar(10.0), math.dir3a_y.neg(), 90.0), bounding_sphere(math.vec3a_y.mul_scalar(5.0), 1.0), 3.0}
	// Hit the bounding sphere off-center, that a ray would've missed.
	cases << SphereCastCase{bounding_sphere_cast(bounding_sphere(math.vec3a_zero, 1.0), math.vec3a_x.mul_scalar(1.5), math.dir3a_y, 90.0), bounding_sphere(math.vec3a_y.mul_scalar(5.0), 1.0), 3.677}
	// Hit the bounding sphere off-center, by casting a sphere that is off-center.
	cases << SphereCastCase{bounding_sphere_cast(bounding_sphere(math.vec3a_x.mul_scalar(-1.5), 1.0), math.vec3a_x.mul_scalar(3.0), math.dir3a_y, 90.0), bounding_sphere(math.vec3a_y.mul_scalar(5.0), 1.0), 3.677}
	for c in cases {
		assert c.test.intersects_sphere(c.volume), 'expected distance ${c.expected}'
		actual := c.test.sphere_collision_at(c.volume) or { panic('no hit') }
		assert ops.abs(actual - c.expected) < cast3_epsilon, 'expected ${c.expected}, got ${actual}'
		assert !inverted_ray3(c.test.ray).intersects_sphere(c.volume), 'expected distance ${c.expected}'
	}
}

// --- beyond Bevy -----------------------------------------------------------------

// A ray parallel to two axes still hits a box it passes through: the NaN
// slab times of those axes are ignored (spec §3.4, raycast3d.rs:61), and the
// constructors from a Ray3d agree with the direct ones.
fn test_ray_cast3d_axis_parallel_and_from_ray() {
	b := aabb3d(r3(0.0, 0.0, 5.0), math.vec3a_one)
	// The origin lies on the box's min x and y planes, so 0 * inf is NaN there.
	test := ray_cast3d(r3(-1.0, -1.0, 0.0), math.dir3a_z, 90.0)
	assert test.direction_recip().x == math.f32_infinity
	got := test.aabb_intersection_at(b) or { panic('no hit') }
	assert got == 4.0
	ray := Ray3d{
		origin:    math.vec3(-1.0, -1.0, 0.0)
		direction: math.dir3_z
	}
	from_ray := ray_cast3d_from_ray(ray, 90.0)
	assert from_ray.origin == test.origin
	assert from_ray.direction_recip() == test.direction_recip()
	assert (aabb_cast3d_from_ray(aabb3d(math.vec3a_zero, math.vec3a_one), ray, 90.0).aabb_collision_at(b) or {
		panic('no hit')
	}) == 3.0
	sc := bounding_sphere_cast_from_ray(bounding_sphere(math.vec3a_zero, 1.0), ray, 90.0)
	assert sc.intersects_sphere(bounding_sphere(r3(-1.0, -1.0, 5.0), 1.0))
}
