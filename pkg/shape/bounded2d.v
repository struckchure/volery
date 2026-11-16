// 2D bounding volumes: `Aabb2d` and `BoundingCircle` (Bevy 0.20
// crates/bevy_shape/src/bounding/bounded2d/mod.rs). Bevy's `BoundingVolume`
// trait has associated types (`HalfSize` is `Vec2` for a box, `f32` for a
// circle), which a V interface cannot express, so its methods are methods
// with the same names on each volume. `IntersectsVolume<V>` is implemented
// several times per type; V cannot overload by argument type, so it is
// `intersects_aabb` / `intersects_circle`. `Bounded2d` is a V interface.
module shape

import volery.pkg.math
import volery.pkg.math.ops

// Bounded2d is a 2D shape with bounding volumes (Bevy's `Bounded2d`); every
// 2D primitive satisfies it (bounded2d_impls.v).
pub interface Bounded2d {
	aabb_2d(isometry math.Isometry2d) Aabb2d
	bounding_circle(isometry math.Isometry2d) BoundingCircle
}

// point_cloud_2d_center is the mean of `points` (bounded2d/mod.rs:16).
fn point_cloud_2d_center(points []math.Vec2) math.Vec2 {
	assert points.len > 0, 'cannot compute the center of an empty set of points'
	denom := f32(1.0) / f32(points.len)
	mut acc := math.vec2_zero
	for p in points {
		acc = acc + p
	}
	return acc.mul_scalar(denom)
}

// --- Aabb2d --------------------------------------------------------------------

// Aabb2d is a 2D axis-aligned bounding box (Bevy's `Aabb2d`).
pub struct Aabb2d {
pub mut:
	// min is the minimum, conventionally bottom-left, corner.
	min math.Vec2
	// max is the maximum, conventionally top-right, corner.
	max math.Vec2
}

// aabb2d creates an Aabb2d from its center and half-size (Bevy's
// `Aabb2d::new`); debug builds check the half-size is not negative.
pub fn aabb2d(center math.Vec2, half_size math.Vec2) Aabb2d {
	$if !prod {
		assert half_size.x >= 0 && half_size.y >= 0
	}
	return Aabb2d{
		min: center - half_size
		max: center + half_size
	}
}

// aabb2d_from_point_cloud is the smallest Aabb2d containing `points`
// transformed by `isometry`; panics on an empty array, as Bevy does.
pub fn aabb2d_from_point_cloud(isometry math.Isometry2d, points []math.Vec2) Aabb2d {
	assert points.len > 0, 'point cloud must contain at least one point for Aabb2d construction'
	first := isometry.rotation.mul_vec2(points[0])
	mut min := first
	mut max := first
	for i in 1 .. points.len {
		point := isometry.rotation.mul_vec2(points[i])
		min = point.min(min)
		max = point.max(max)
	}
	return Aabb2d{
		min: min + isometry.translation
		max: max + isometry.translation
	}
}

// bounding_circle returns the smallest BoundingCircle containing the box.
pub fn (a Aabb2d) bounding_circle() BoundingCircle {
	radius := a.min.distance(a.max) / 2.0
	return bounding_circle(a.center(), radius)
}

// closest_point returns the point of the box closest to `point` (the point
// itself when inside).
pub fn (a Aabb2d) closest_point(point math.Vec2) math.Vec2 {
	return point.clamp(a.min, a.max)
}

// center returns the center of the box.
pub fn (a Aabb2d) center() math.Vec2 {
	return (a.min + a.max).div_scalar(2.0)
}

// half_size returns the half-extents of the box.
pub fn (a Aabb2d) half_size() math.Vec2 {
	return (a.max - a.min).div_scalar(2.0)
}

// visible_area returns the area of the box (zero when inverted).
pub fn (a Aabb2d) visible_area() f32 {
	b := (a.max - a.min).max(math.vec2_zero)
	return b.x * b.y
}

// contains reports whether `other` lies inside the box.
pub fn (a Aabb2d) contains(other Aabb2d) bool {
	return other.min.x >= a.min.x && other.min.y >= a.min.y && other.max.x <= a.max.x
		&& other.max.y <= a.max.y
}

// merge returns the smallest box containing both boxes.
pub fn (a Aabb2d) merge(other Aabb2d) Aabb2d {
	return Aabb2d{
		min: a.min.min(other.min)
		max: a.max.max(other.max)
	}
}

// grow increases the size by `amount` in each direction.
pub fn (a Aabb2d) grow(amount math.Vec2) Aabb2d {
	b := Aabb2d{
		min: a.min - amount
		max: a.max + amount
	}
	$if !prod {
		assert b.min.x <= b.max.x && b.min.y <= b.max.y
	}
	return b
}

// shrink decreases the size by `amount` in each direction.
pub fn (a Aabb2d) shrink(amount math.Vec2) Aabb2d {
	b := Aabb2d{
		min: a.min + amount
		max: a.max - amount
	}
	$if !prod {
		assert b.min.x <= b.max.x && b.min.y <= b.max.y
	}
	return b
}

// scale_around_center scales the box around its center by `scale`.
pub fn (a Aabb2d) scale_around_center(scale math.Vec2) Aabb2d {
	b := Aabb2d{
		min: a.center() - (a.half_size() * scale)
		max: a.center() + (a.half_size() * scale)
	}
	$if !prod {
		assert b.min.x <= b.max.x && b.min.y <= b.max.y
	}
	return b
}

// transformed_by rotates the box around the origin, then translates it. The
// result encloses the rotated box, so repeated rotations grow it.
pub fn (a Aabb2d) transformed_by(translation math.Vec2, rotation math.Rot2) Aabb2d {
	mut b := a
	b.transform_by(translation, rotation)
	return b
}

// transform_by rotates the box around the origin, then translates it.
pub fn (mut a Aabb2d) transform_by(translation math.Vec2, rotation math.Rot2) {
	a.rotate_by(rotation)
	a.translate_by(translation)
}

// translated_by returns the box moved by `translation`.
pub fn (a Aabb2d) translated_by(translation math.Vec2) Aabb2d {
	mut b := a
	b.translate_by(translation)
	return b
}

// translate_by moves the box by `translation`.
pub fn (mut a Aabb2d) translate_by(translation math.Vec2) {
	a.min = a.min + translation
	a.max = a.max + translation
}

// rotated_by returns the box enclosing the box rotated around the origin.
pub fn (a Aabb2d) rotated_by(rotation math.Rot2) Aabb2d {
	mut b := a
	b.rotate_by(rotation)
	return b
}

// rotate_by replaces the box with the box enclosing it rotated around the
// origin.
pub fn (mut a Aabb2d) rotate_by(rotation math.Rot2) {
	rot_mat := rotation.to_mat2()
	half_size := rot_mat.abs().mul_vec2(a.half_size())
	b := aabb2d(rot_mat.mul_vec2(a.center()), half_size)
	a.min = b.min
	a.max = b.max
}

// intersects_aabb reports whether the boxes overlap (Bevy's
// `IntersectsVolume<Aabb2d>`).
pub fn (a Aabb2d) intersects_aabb(other Aabb2d) bool {
	x_overlaps := a.min.x <= other.max.x && a.max.x >= other.min.x
	y_overlaps := a.min.y <= other.max.y && a.max.y >= other.min.y
	return x_overlaps && y_overlaps
}

// intersects_circle reports whether the box and the circle overlap (Bevy's
// `IntersectsVolume<BoundingCircle>`).
pub fn (a Aabb2d) intersects_circle(circle BoundingCircle) bool {
	closest_point := a.closest_point(circle.center)
	distance_squared := circle.center.distance_squared(closest_point)
	radius_squared := ops.squared(circle.radius())
	return distance_squared <= radius_squared
}

// --- BoundingCircle ------------------------------------------------------------

// BoundingCircle is a bounding circle (Bevy's `BoundingCircle`).
pub struct BoundingCircle {
pub mut:
	center math.Vec2
	circle Circle
}

// bounding_circle creates a BoundingCircle (Bevy's `BoundingCircle::new`);
// debug builds check the radius is not negative.
pub fn bounding_circle(center math.Vec2, radius f32) BoundingCircle {
	$if !prod {
		assert radius >= 0
	}
	return BoundingCircle{
		center: center
		circle: Circle{radius}
	}
}

// bounding_circle_from_point_cloud returns a circle containing `points`
// transformed by `isometry`, centered on their mean (not always the smallest).
pub fn bounding_circle_from_point_cloud(isometry math.Isometry2d, points []math.Vec2) BoundingCircle {
	center := point_cloud_2d_center(points)
	mut radius_squared := f32(0.0)
	for point in points {
		distance_squared := point.distance_squared(center)
		if distance_squared > radius_squared {
			radius_squared = distance_squared
		}
	}
	return bounding_circle(isometry.mul_vec2(center), ops.sqrt(radius_squared))
}

// radius returns the radius.
pub fn (c BoundingCircle) radius() f32 {
	return c.circle.radius
}

// aabb_2d returns the smallest Aabb2d containing the circle.
pub fn (c BoundingCircle) aabb_2d() Aabb2d {
	r := math.vec2_splat(c.radius())
	return Aabb2d{
		min: c.center - r
		max: c.center + r
	}
}

// closest_point returns the point of the circle closest to `point` (the
// point itself when inside).
pub fn (c BoundingCircle) closest_point(point math.Vec2) math.Vec2 {
	return c.circle.closest_point(point - c.center) + c.center
}

// center returns the center (Bevy's `BoundingVolume::center`; also the field
// `center`), so code can call `center()` on either 2D volume.
pub fn (c BoundingCircle) center() math.Vec2 {
	return c.center
}

// half_size returns the radius (Bevy's `BoundingVolume::half_size`).
pub fn (c BoundingCircle) half_size() f32 {
	return c.radius()
}

// visible_area returns the area of the circle.
pub fn (c BoundingCircle) visible_area() f32 {
	return pi * c.radius() * c.radius()
}

// contains reports whether `other` lies inside the circle.
pub fn (c BoundingCircle) contains(other BoundingCircle) bool {
	diff := c.radius() - other.radius()
	return c.center.distance_squared(other.center) <= ops.copysign(ops.squared(diff), diff)
}

// merge returns the smallest circle containing both circles.
pub fn (c BoundingCircle) merge(other BoundingCircle) BoundingCircle {
	diff := other.center - c.center
	length := diff.length()
	if c.radius() >= length + other.radius() {
		return c
	}
	if other.radius() >= length + c.radius() {
		return other
	}
	dir := diff.div_scalar(length)
	return bounding_circle((c.center + other.center).div_scalar(2.0) +
		dir.mul_scalar((other.radius() - c.radius()) / 2.0), (length + c.radius() +
		other.radius()) / 2.0)
}

// grow increases the radius by `amount` (not negative).
pub fn (c BoundingCircle) grow(amount f32) BoundingCircle {
	$if !prod {
		assert amount >= 0
	}
	return bounding_circle(c.center, c.radius() + amount)
}

// shrink decreases the radius by `amount` (not negative, at most the radius).
pub fn (c BoundingCircle) shrink(amount f32) BoundingCircle {
	$if !prod {
		assert amount >= 0
		assert c.radius() >= amount
	}
	return bounding_circle(c.center, c.radius() - amount)
}

// scale_around_center scales the radius by `scale` (not negative).
pub fn (c BoundingCircle) scale_around_center(scale f32) BoundingCircle {
	$if !prod {
		assert scale >= 0
	}
	return bounding_circle(c.center, c.radius() * scale)
}

// transformed_by rotates the circle around the origin, then translates it.
pub fn (c BoundingCircle) transformed_by(translation math.Vec2, rotation math.Rot2) BoundingCircle {
	mut b := c
	b.transform_by(translation, rotation)
	return b
}

// transform_by rotates the circle around the origin, then translates it.
pub fn (mut c BoundingCircle) transform_by(translation math.Vec2, rotation math.Rot2) {
	c.rotate_by(rotation)
	c.translate_by(translation)
}

// translated_by returns the circle moved by `translation`.
pub fn (c BoundingCircle) translated_by(translation math.Vec2) BoundingCircle {
	mut b := c
	b.translate_by(translation)
	return b
}

// translate_by moves the circle by `translation`.
pub fn (mut c BoundingCircle) translate_by(translation math.Vec2) {
	c.center = c.center + translation
}

// rotated_by returns the circle rotated around the origin.
pub fn (c BoundingCircle) rotated_by(rotation math.Rot2) BoundingCircle {
	mut b := c
	b.rotate_by(rotation)
	return b
}

// rotate_by rotates the circle around the origin.
pub fn (mut c BoundingCircle) rotate_by(rotation math.Rot2) {
	c.center = rotation.mul_vec2(c.center)
}

// intersects_circle reports whether the circles overlap.
pub fn (c BoundingCircle) intersects_circle(other BoundingCircle) bool {
	center_distance_squared := c.center.distance_squared(other.center)
	radius_sum_squared := ops.squared(c.radius() + other.radius())
	return center_distance_squared <= radius_sum_squared
}

// intersects_aabb reports whether the circle and the box overlap.
pub fn (c BoundingCircle) intersects_aabb(aabb Aabb2d) bool {
	return aabb.intersects_circle(c)
}
