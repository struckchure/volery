// Ray and volume casts against 3D bounding volumes (Bevy 0.20
// crates/bevy_shape/src/bounding/raycast3d.rs). Bevy's `IntersectsVolume`
// impls are `intersects_aabb` / `intersects_sphere`. As in Bevy, a
// `RayCast3d` holds its origin and direction in `Vec3A` (`Dir3A`); build it
// from a `Ray3d` (`Vec3`, `Dir3`) with `ray_cast3d_from_ray`.
module shape

import volery.pkg.math
import volery.pkg.math.ops

// RayCast3d is a ray intersection test for 3D bounding volumes (Bevy's
// `RayCast3d`); build it with `ray_cast3d` or `ray_cast3d_from_ray`, which
// cache the reciprocal direction.
pub struct RayCast3d {
pub:
	// origin is the origin of the ray.
	origin math.Vec3A
	// direction is the direction of the ray.
	direction math.Dir3A
	// max is the maximum distance along the ray.
	max f32
mut:
	direction_recip math.Vec3A
}

// ray_cast3d creates a RayCast3d from an origin, a direction and a maximum
// distance (Bevy's `RayCast3d::new`).
pub fn ray_cast3d(origin math.Vec3A, direction math.Dir3A, max f32) RayCast3d {
	return RayCast3d{
		origin:          origin
		direction:       direction
		direction_recip: direction.as_vec3a().recip()
		max:             max
	}
}

// ray_cast3d_from_ray creates a RayCast3d from a ray and a maximum distance.
pub fn ray_cast3d_from_ray(ray Ray3d, max f32) RayCast3d {
	return ray_cast3d(ray.origin.to_vec3a(), ray.direction.to_dir3a(), max)
}

// direction_recip returns the cached reciprocal of the ray's direction.
pub fn (r RayCast3d) direction_recip() math.Vec3A {
	return r.direction_recip
}

// aabb_intersection_at returns the distance along the ray to `aabb`, or none
// (the slab test; 0 when the origin is inside).
pub fn (r RayCast3d) aabb_intersection_at(aabb Aabb3d) ?f32 {
	positive := r.direction.as_vec3a().signum().cmpgt(math.vec3a_zero)
	min := math.vec3a_select(positive, aabb.min, aabb.max)
	max := math.vec3a_select(positive, aabb.max, aabb.min)
	// The times per axis can be arbitrarily large or NaN (an axis the ray
	// does not move along); Rust's NaN-ignoring `max`/`min` (fmax/fmin), as
	// glam's `max_element` / `min_element` behave here (raycast3d.rs:61),
	// drop the NaN ones.
	tmin_v := (min - r.origin) * r.direction_recip
	tmax_v := (max - r.origin) * r.direction_recip
	tmin := fmax(fmax(fmax(tmin_v.x, tmin_v.y), tmin_v.z), 0.0)
	tmax := fmin(fmin(fmin(tmax_v.x, tmax_v.y), tmax_v.z), r.max)
	if tmin <= tmax {
		return tmin
	}
	return none
}

// sphere_intersection_at returns the distance along the ray to `sphere`, or
// none (0 when the origin is inside).
pub fn (r RayCast3d) sphere_intersection_at(sphere BoundingSphere) ?f32 {
	dir := r.direction.as_vec3a()
	offset := r.origin - sphere.center
	projected := offset.dot(dir)
	closest_point := offset - dir.mul_scalar(projected)
	distance_squared := ops.squared(sphere.radius()) - closest_point.length_squared()
	if distance_squared < 0.0
		|| ops.copysign(ops.squared(projected), -projected) < -distance_squared {
		return none
	}
	toi := -projected - ops.sqrt(distance_squared)
	if toi > r.max {
		return none
	}
	return fmax(toi, 0.0)
}

// intersects_aabb reports whether the ray hits `volume` within `max`.
pub fn (r RayCast3d) intersects_aabb(volume Aabb3d) bool {
	return r.aabb_intersection_at(volume) != none
}

// intersects_sphere reports whether the ray hits `volume` within `max`.
pub fn (r RayCast3d) intersects_sphere(volume BoundingSphere) bool {
	return r.sphere_intersection_at(volume) != none
}

// AabbCast3d casts an Aabb3d along a ray (Bevy's `AabbCast3d`).
pub struct AabbCast3d {
pub:
	// ray is the ray along which the box moves.
	ray RayCast3d
	// aabb is the box being cast.
	aabb Aabb3d
}

// aabb_cast3d creates an AabbCast3d from a box, an origin, a direction and a
// maximum distance.
pub fn aabb_cast3d(aabb Aabb3d, origin math.Vec3A, direction math.Dir3A, max f32) AabbCast3d {
	return AabbCast3d{
		ray:  ray_cast3d(origin, direction, max)
		aabb: aabb
	}
}

// aabb_cast3d_from_ray creates an AabbCast3d from a box, a ray and a maximum
// distance.
pub fn aabb_cast3d_from_ray(aabb Aabb3d, ray Ray3d, max f32) AabbCast3d {
	return AabbCast3d{
		ray:  ray_cast3d_from_ray(ray, max)
		aabb: aabb
	}
}

// aabb_collision_at returns the distance at which the cast box hits `aabb`,
// or none.
pub fn (c AabbCast3d) aabb_collision_at(aabb Aabb3d) ?f32 {
	mut target := aabb
	target.min = target.min - c.aabb.max
	target.max = target.max - c.aabb.min
	return c.ray.aabb_intersection_at(target)
}

// intersects_aabb reports whether the cast box hits `volume`.
pub fn (c AabbCast3d) intersects_aabb(volume Aabb3d) bool {
	return c.aabb_collision_at(volume) != none
}

// BoundingSphereCast casts a BoundingSphere along a ray (Bevy's
// `BoundingSphereCast`).
pub struct BoundingSphereCast {
pub:
	// ray is the ray along which the sphere moves.
	ray RayCast3d
	// sphere is the sphere being cast.
	sphere BoundingSphere
}

// bounding_sphere_cast creates a BoundingSphereCast from a sphere, an
// origin, a direction and a maximum distance.
pub fn bounding_sphere_cast(sphere BoundingSphere, origin math.Vec3A, direction math.Dir3A, max f32) BoundingSphereCast {
	return BoundingSphereCast{
		ray:    ray_cast3d(origin, direction, max)
		sphere: sphere
	}
}

// bounding_sphere_cast_from_ray creates a BoundingSphereCast from a sphere,
// a ray and a maximum distance.
pub fn bounding_sphere_cast_from_ray(sphere BoundingSphere, ray Ray3d, max f32) BoundingSphereCast {
	return BoundingSphereCast{
		ray:    ray_cast3d_from_ray(ray, max)
		sphere: sphere
	}
}

// sphere_collision_at returns the distance at which the cast sphere hits
// `sphere`, or none.
pub fn (c BoundingSphereCast) sphere_collision_at(sphere BoundingSphere) ?f32 {
	mut target := sphere
	target.center = target.center - c.sphere.center
	target.sphere.radius += c.sphere.radius()
	return c.ray.sphere_intersection_at(target)
}

// intersects_sphere reports whether the cast sphere hits `volume`.
pub fn (c BoundingSphereCast) intersects_sphere(volume BoundingSphere) bool {
	return c.sphere_collision_at(volume) != none
}
