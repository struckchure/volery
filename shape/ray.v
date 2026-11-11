// Rays (Bevy 0.20 `bevy_shape/src/ray.rs`). T7a adds `Ray2d`, which
// `Segment2d` needs; T7b adds `Ray3d`.
module shape

import volery.math
import volery.math.ops

// Ray2d is a half-line from `origin` along `direction` (Bevy's `Ray2d`).
pub struct Ray2d {
pub mut:
	origin    math.Vec2
	direction math.Dir2
}

// ray2d creates a ray.
pub fn ray2d(origin math.Vec2, direction math.Dir2) Ray2d {
	return Ray2d{origin, direction}
}

// get_point returns the point `distance` along the ray.
pub fn (r Ray2d) get_point(distance f32) math.Vec2 {
	return r.origin + r.direction.Vec2.mul_scalar(distance)
}

// intersect_plane returns the distance along the ray to the plane through
// `plane_origin`, or none if the ray is parallel to it or points away.
pub fn (r Ray2d) intersect_plane(plane_origin math.Vec2, plane Plane2d) ?f32 {
	denominator := plane.normal.Vec2.dot(r.direction.Vec2)
	if ops.abs(denominator) > f32_epsilon {
		distance := (plane_origin - r.origin).dot(plane.normal.Vec2) / denominator
		if distance > f32_epsilon {
			return distance
		}
	}
	return none
}

// plane_intersection_point returns the point where the ray meets the plane,
// or none.
pub fn (r Ray2d) plane_intersection_point(plane_origin math.Vec2, plane Plane2d) ?math.Vec2 {
	distance := r.intersect_plane(plane_origin, plane)?
	return r.get_point(distance)
}
