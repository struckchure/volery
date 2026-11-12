// Ray and volume casts against 2D bounding volumes (Bevy 0.20
// crates/bevy_shape/src/bounding/raycast2d.rs). Bevy's `IntersectsVolume`
// impls are `intersects_aabb` / `intersects_circle`.
module shape

import volery.pkg.math
import volery.pkg.math.ops

// RayCast2d is a ray intersection test for 2D bounding volumes (Bevy's
// `RayCast2d`); build it with `ray_cast2d` or `ray_cast2d_from_ray`, which
// cache the reciprocal direction.
pub struct RayCast2d {
pub:
	// ray is the ray being cast.
	ray Ray2d
	// max is the maximum distance along the ray.
	max f32
mut:
	direction_recip math.Vec2
}

// ray_cast2d creates a RayCast2d from an origin, a direction and a maximum
// distance (Bevy's `RayCast2d::new`).
pub fn ray_cast2d(origin math.Vec2, direction math.Dir2, max f32) RayCast2d {
	return ray_cast2d_from_ray(Ray2d{
		origin:    origin
		direction: direction
	}, max)
}

// ray_cast2d_from_ray creates a RayCast2d from a ray and a maximum distance.
pub fn ray_cast2d_from_ray(ray Ray2d, max f32) RayCast2d {
	return RayCast2d{
		ray:             ray
		direction_recip: ray.direction.recip()
		max:             max
	}
}

// direction_recip returns the cached reciprocal of the ray's direction.
pub fn (r RayCast2d) direction_recip() math.Vec2 {
	return r.direction_recip
}

// aabb_intersection_at returns the distance along the ray to `aabb`, or none
// (the slab test; 0 when the origin is inside).
pub fn (r RayCast2d) aabb_intersection_at(aabb Aabb2d) ?f32 {
	min_x, max_x := if !is_sign_negative(r.ray.direction.x) {
		aabb.min.x, aabb.max.x
	} else {
		aabb.max.x, aabb.min.x
	}
	min_y, max_y := if !is_sign_negative(r.ray.direction.y) {
		aabb.min.y, aabb.max.y
	} else {
		aabb.max.y, aabb.min.y
	}
	// The times per axis can be arbitrarily large or NaN; Rust's NaN-ignoring
	// `max`/`min` (fmax/fmin) drop an axis the ray does not move along.
	tmin_x := (min_x - r.ray.origin.x) * r.direction_recip.x
	tmin_y := (min_y - r.ray.origin.y) * r.direction_recip.y
	tmax_x := (max_x - r.ray.origin.x) * r.direction_recip.x
	tmax_y := (max_y - r.ray.origin.y) * r.direction_recip.y
	tmin := fmax(fmax(tmin_x, tmin_y), 0.0)
	tmax := fmin(fmin(tmax_y, tmax_x), r.max)
	if tmin <= tmax {
		return tmin
	}
	return none
}

// circle_intersection_at returns the distance along the ray to `circle`, or
// none (0 when the origin is inside).
pub fn (r RayCast2d) circle_intersection_at(circle BoundingCircle) ?f32 {
	dir := r.ray.direction.as_vec2()
	offset := r.ray.origin - circle.center
	projected := offset.dot(dir)
	cross := offset.perp_dot(dir)
	distance_squared := ops.squared(circle.radius()) - ops.squared(cross)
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
pub fn (r RayCast2d) intersects_aabb(volume Aabb2d) bool {
	return r.aabb_intersection_at(volume) != none
}

// intersects_circle reports whether the ray hits `volume` within `max`.
pub fn (r RayCast2d) intersects_circle(volume BoundingCircle) bool {
	return r.circle_intersection_at(volume) != none
}

// AabbCast2d casts an Aabb2d along a ray (Bevy's `AabbCast2d`).
pub struct AabbCast2d {
pub:
	// ray is the ray along which the box moves.
	ray RayCast2d
	// aabb is the box being cast.
	aabb Aabb2d
}

// aabb_cast2d creates an AabbCast2d from a box, an origin, a direction and a
// maximum distance.
pub fn aabb_cast2d(aabb Aabb2d, origin math.Vec2, direction math.Dir2, max f32) AabbCast2d {
	return aabb_cast2d_from_ray(aabb, Ray2d{
		origin:    origin
		direction: direction
	}, max)
}

// aabb_cast2d_from_ray creates an AabbCast2d from a box, a ray and a maximum
// distance.
pub fn aabb_cast2d_from_ray(aabb Aabb2d, ray Ray2d, max f32) AabbCast2d {
	return AabbCast2d{
		ray:  ray_cast2d_from_ray(ray, max)
		aabb: aabb
	}
}

// aabb_collision_at returns the distance at which the cast box hits `aabb`,
// or none.
pub fn (c AabbCast2d) aabb_collision_at(aabb Aabb2d) ?f32 {
	mut target := aabb
	target.min = target.min - c.aabb.max
	target.max = target.max - c.aabb.min
	return c.ray.aabb_intersection_at(target)
}

// intersects_aabb reports whether the cast box hits `volume`.
pub fn (c AabbCast2d) intersects_aabb(volume Aabb2d) bool {
	return c.aabb_collision_at(volume) != none
}

// BoundingCircleCast casts a BoundingCircle along a ray (Bevy's
// `BoundingCircleCast`).
pub struct BoundingCircleCast {
pub:
	// ray is the ray along which the circle moves.
	ray RayCast2d
	// circle is the circle being cast.
	circle BoundingCircle
}

// bounding_circle_cast creates a BoundingCircleCast from a circle, an
// origin, a direction and a maximum distance.
pub fn bounding_circle_cast(circle BoundingCircle, origin math.Vec2, direction math.Dir2, max f32) BoundingCircleCast {
	return bounding_circle_cast_from_ray(circle, Ray2d{
		origin:    origin
		direction: direction
	}, max)
}

// bounding_circle_cast_from_ray creates a BoundingCircleCast from a circle,
// a ray and a maximum distance.
pub fn bounding_circle_cast_from_ray(circle BoundingCircle, ray Ray2d, max f32) BoundingCircleCast {
	return BoundingCircleCast{
		ray:    ray_cast2d_from_ray(ray, max)
		circle: circle
	}
}

// circle_collision_at returns the distance at which the cast circle hits
// `circle`, or none.
pub fn (c BoundingCircleCast) circle_collision_at(circle BoundingCircle) ?f32 {
	mut target := circle
	target.center = target.center - c.circle.center
	target.circle.radius += c.circle.radius()
	return c.ray.circle_intersection_at(target)
}

// intersects_circle reports whether the cast circle hits `volume`.
pub fn (c BoundingCircleCast) intersects_circle(volume BoundingCircle) bool {
	return c.circle_collision_at(volume) != none
}
