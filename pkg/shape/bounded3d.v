// 3D bounding volumes: `Aabb3d` and `BoundingSphere` (Bevy 0.20
// crates/bevy_shape/src/bounding/bounded3d/mod.rs). As in bounded2d.v,
// Bevy's `BoundingVolume` trait (associated types: `HalfSize` is `Vec3A` for
// a box, `f32` for a sphere) becomes methods with the same names on each
// volume, and `IntersectsVolume<V>` becomes `intersects_aabb` /
// `intersects_sphere`. `Bounded3d` is a V interface. Both volumes work in
// `Vec3A`, as Bevy's do; Bevy's `impl Into<Vec3A>` parameters take a `Vec3A`
// (convert a `Vec3` with `to_vec3a()`).
module shape

import volery.pkg.math
import volery.pkg.math.ops

// Bounded3d is a 3D shape with bounding volumes (Bevy's `Bounded3d`); every
// 3D primitive Bevy bounds satisfies it (bounded3d_impls.v), and so does an
// `Extrusion[T]` of a 2D shape with the extrusion methods
// (bounded3d_extrusion.v).
pub interface Bounded3d {
	aabb_3d(isometry math.Isometry3d) Aabb3d
	bounding_sphere(isometry math.Isometry3d) BoundingSphere
}

// point_cloud_3d_center is the mean of `points` (bounded3d/mod.rs:23).
fn point_cloud_3d_center(points []math.Vec3A) math.Vec3A {
	assert points.len > 0, 'cannot compute the center of an empty set of points'
	mut acc := math.vec3a_zero
	for p in points {
		acc = acc + p
	}
	return acc.div_scalar(f32(points.len))
}

// to_vec3a_points converts `points` to `Vec3A` (Bevy's `impl Into<Vec3A>`
// iterators over `Vec3`).
fn to_vec3a_points(points []math.Vec3) []math.Vec3A {
	mut out := []math.Vec3A{cap: points.len}
	for p in points {
		out << p.to_vec3a()
	}
	return out
}

// --- Aabb3d --------------------------------------------------------------------

// Aabb3d is a 3D axis-aligned bounding box (Bevy's `Aabb3d`).
pub struct Aabb3d {
pub mut:
	// min is the minimum corner of the box.
	min math.Vec3A
	// max is the maximum corner of the box.
	max math.Vec3A
}

// aabb3d creates an Aabb3d from its center and half-size (Bevy's
// `Aabb3d::new`); debug builds check the half-size is not negative.
pub fn aabb3d(center math.Vec3A, half_size math.Vec3A) Aabb3d {
	$if !prod {
		assert half_size.x >= 0 && half_size.y >= 0 && half_size.z >= 0
	}
	return Aabb3d{
		min: center - half_size
		max: center + half_size
	}
}

// aabb3d_from_min_max creates an Aabb3d from its corners (Bevy's
// `Aabb3d::from_min_max`); debug builds check `min <= max`.
pub fn aabb3d_from_min_max(min math.Vec3A, max math.Vec3A) Aabb3d {
	$if !prod {
		assert min.x <= max.x && min.y <= max.y && min.z <= max.z
	}
	return Aabb3d{
		min: min
		max: max
	}
}

// aabb3d_from_point_cloud is the smallest Aabb3d containing `points`
// transformed by `isometry`; panics on an empty array, as Bevy does.
pub fn aabb3d_from_point_cloud(isometry math.Isometry3d, points []math.Vec3A) Aabb3d {
	assert points.len > 0, 'point cloud must contain at least one point for Aabb3d construction'
	first := isometry.rotation.mul_vec3a(points[0])
	mut min := first
	mut max := first
	for i in 1 .. points.len {
		point := isometry.rotation.mul_vec3a(points[i])
		min = point.min(min)
		max = point.max(max)
	}
	return Aabb3d{
		min: min + isometry.translation
		max: max + isometry.translation
	}
}

// aabb3d_from_cuboid is the box of a cuboid at the origin (Bevy's
// `From<Cuboid> for Aabb3d`).
pub fn aabb3d_from_cuboid(value Cuboid) Aabb3d {
	return Aabb3d{
		min: value.half_size.neg().to_vec3a()
		max: value.half_size.to_vec3a()
	}
}

// bounding_sphere returns the smallest BoundingSphere containing the box.
pub fn (a Aabb3d) bounding_sphere() BoundingSphere {
	radius := a.min.distance(a.max) / 2.0
	return bounding_sphere(a.center(), radius)
}

// closest_point returns the point of the box closest to `point` (the point
// itself when inside).
pub fn (a Aabb3d) closest_point(point math.Vec3A) math.Vec3A {
	return point.clamp(a.min, a.max)
}

// center returns the center of the box.
pub fn (a Aabb3d) center() math.Vec3A {
	return (a.min + a.max).div_scalar(2.0)
}

// half_size returns the half-extents of the box.
pub fn (a Aabb3d) half_size() math.Vec3A {
	return (a.max - a.min).div_scalar(2.0)
}

// visible_area returns half the surface area of the box (zero when
// inverted), Bevy's surface-area heuristic.
pub fn (a Aabb3d) visible_area() f32 {
	b := (a.max - a.min).max(math.vec3a_zero)
	return b.x * (b.y + b.z) + b.y * b.z
}

// contains reports whether `other` lies inside the box.
pub fn (a Aabb3d) contains(other Aabb3d) bool {
	return other.min.cmpge(a.min).all() && other.max.cmple(a.max).all()
}

// merge returns the smallest box containing both boxes.
pub fn (a Aabb3d) merge(other Aabb3d) Aabb3d {
	return Aabb3d{
		min: a.min.min(other.min)
		max: a.max.max(other.max)
	}
}

// grow increases the size by `amount` in each direction.
pub fn (a Aabb3d) grow(amount math.Vec3A) Aabb3d {
	b := Aabb3d{
		min: a.min - amount
		max: a.max + amount
	}
	$if !prod {
		assert b.min.cmple(b.max).all()
	}
	return b
}

// shrink decreases the size by `amount` in each direction.
pub fn (a Aabb3d) shrink(amount math.Vec3A) Aabb3d {
	b := Aabb3d{
		min: a.min + amount
		max: a.max - amount
	}
	$if !prod {
		assert b.min.cmple(b.max).all()
	}
	return b
}

// scale_around_center scales the box around its center by `scale`.
pub fn (a Aabb3d) scale_around_center(scale math.Vec3A) Aabb3d {
	b := Aabb3d{
		min: a.center() - (a.half_size() * scale)
		max: a.center() + (a.half_size() * scale)
	}
	$if !prod {
		assert b.min.cmple(b.max).all()
	}
	return b
}

// transformed_by rotates the box around the origin, then translates it. The
// result encloses the rotated box, so repeated rotations grow it.
pub fn (a Aabb3d) transformed_by(translation math.Vec3A, rotation math.Quat) Aabb3d {
	mut b := a
	b.transform_by(translation, rotation)
	return b
}

// transform_by rotates the box around the origin, then translates it.
pub fn (mut a Aabb3d) transform_by(translation math.Vec3A, rotation math.Quat) {
	a.rotate_by(rotation)
	a.translate_by(translation)
}

// translated_by returns the box moved by `translation`.
pub fn (a Aabb3d) translated_by(translation math.Vec3A) Aabb3d {
	mut b := a
	b.translate_by(translation)
	return b
}

// translate_by moves the box by `translation`.
pub fn (mut a Aabb3d) translate_by(translation math.Vec3A) {
	a.min = a.min + translation
	a.max = a.max + translation
}

// rotated_by returns the box enclosing the box rotated around the origin.
pub fn (a Aabb3d) rotated_by(rotation math.Quat) Aabb3d {
	mut b := a
	b.rotate_by(rotation)
	return b
}

// rotate_by replaces the box with the box enclosing it rotated around the
// origin.
pub fn (mut a Aabb3d) rotate_by(rotation math.Quat) {
	rot_mat := math.mat3_from_quat(rotation)
	half_size := rot_mat.abs().mul_vec3a(a.half_size())
	b := aabb3d(rot_mat.mul_vec3a(a.center()), half_size)
	a.min = b.min
	a.max = b.max
}

// intersects_aabb reports whether the boxes overlap (Bevy's
// `IntersectsVolume<Aabb3d>`).
pub fn (a Aabb3d) intersects_aabb(other Aabb3d) bool {
	return a.min.cmple(other.max).all() && a.max.cmpge(other.min).all()
}

// intersects_sphere reports whether the box and the sphere overlap (Bevy's
// `IntersectsVolume<BoundingSphere>`).
pub fn (a Aabb3d) intersects_sphere(sphere BoundingSphere) bool {
	closest_point := a.closest_point(sphere.center)
	distance_squared := sphere.center.distance_squared(closest_point)
	radius_squared := ops.squared(sphere.radius())
	return distance_squared <= radius_squared
}

// --- BoundingSphere ------------------------------------------------------------

// BoundingSphere is a bounding sphere (Bevy's `BoundingSphere`).
pub struct BoundingSphere {
pub mut:
	center math.Vec3A
	sphere Sphere
}

// bounding_sphere creates a BoundingSphere (Bevy's `BoundingSphere::new`);
// debug builds check the radius is not negative.
pub fn bounding_sphere(center math.Vec3A, radius f32) BoundingSphere {
	$if !prod {
		assert radius >= 0
	}
	return BoundingSphere{
		center: center
		sphere: Sphere{radius}
	}
}

// bounding_sphere_from_point_cloud returns a sphere containing `points`
// transformed by `isometry`, centered on their mean (not always the
// smallest).
pub fn bounding_sphere_from_point_cloud(isometry math.Isometry3d, points []math.Vec3A) BoundingSphere {
	center := point_cloud_3d_center(points)
	mut radius_squared := f32(0.0)
	for point in points {
		distance_squared := point.distance_squared(center)
		if distance_squared > radius_squared {
			radius_squared = distance_squared
		}
	}
	return bounding_sphere(isometry.mul_vec3a(center), ops.sqrt(radius_squared))
}

// radius returns the radius.
pub fn (s BoundingSphere) radius() f32 {
	return s.sphere.radius
}

// aabb_3d returns the smallest Aabb3d containing the sphere.
pub fn (s BoundingSphere) aabb_3d() Aabb3d {
	return Aabb3d{
		min: s.center.sub_scalar(s.radius())
		max: s.center.add_scalar(s.radius())
	}
}

// closest_point returns the point of the sphere closest to `point` (the
// point itself when inside). As in Bevy, the direction to an outside point
// is measured from the origin, not from the center, so the result is exact
// only for spheres centered on the origin (bounded3d/mod.rs:579).
pub fn (s BoundingSphere) closest_point(point math.Vec3A) math.Vec3A {
	radius := s.radius()
	distance_squared := (point - s.center).length_squared()
	if distance_squared <= ops.squared(radius) {
		return point
	}
	dir_to_point := point.div_scalar(ops.sqrt(distance_squared))
	return s.center + dir_to_point.mul_scalar(radius)
}

// center returns the center (Bevy's `BoundingVolume::center`; also the field
// `center`), so code can call `center()` on either 3D volume.
pub fn (s BoundingSphere) center() math.Vec3A {
	return s.center
}

// half_size returns the radius (Bevy's `BoundingVolume::half_size`).
pub fn (s BoundingSphere) half_size() f32 {
	return s.radius()
}

// visible_area returns half the surface area of the sphere.
pub fn (s BoundingSphere) visible_area() f32 {
	return f32(2.0) * pi * s.radius() * s.radius()
}

// contains reports whether `other` lies inside the sphere.
pub fn (s BoundingSphere) contains(other BoundingSphere) bool {
	diff := s.radius() - other.radius()
	return s.center.distance_squared(other.center) <= ops.copysign(ops.squared(diff), diff)
}

// merge returns the smallest sphere containing both spheres.
pub fn (s BoundingSphere) merge(other BoundingSphere) BoundingSphere {
	diff := other.center - s.center
	length := diff.length()
	if s.radius() >= length + other.radius() {
		return s
	}
	if other.radius() >= length + s.radius() {
		return other
	}
	dir := diff.div_scalar(length)
	return bounding_sphere((s.center + other.center).div_scalar(2.0) +
		dir.mul_scalar((other.radius() - s.radius()) / 2.0), (length + s.radius() +
		other.radius()) / 2.0)
}

// grow increases the radius by `amount` (not negative).
pub fn (s BoundingSphere) grow(amount f32) BoundingSphere {
	$if !prod {
		assert amount >= 0
	}
	return BoundingSphere{
		center: s.center
		sphere: Sphere{s.radius() + amount}
	}
}

// shrink decreases the radius by `amount` (not negative, at most the radius).
pub fn (s BoundingSphere) shrink(amount f32) BoundingSphere {
	$if !prod {
		assert amount >= 0
		assert s.radius() >= amount
	}
	return BoundingSphere{
		center: s.center
		sphere: Sphere{s.radius() - amount}
	}
}

// scale_around_center scales the radius by `scale` (not negative).
pub fn (s BoundingSphere) scale_around_center(scale f32) BoundingSphere {
	$if !prod {
		assert scale >= 0
	}
	return bounding_sphere(s.center, s.radius() * scale)
}

// transformed_by rotates the sphere around the origin, then translates it.
pub fn (s BoundingSphere) transformed_by(translation math.Vec3A, rotation math.Quat) BoundingSphere {
	mut b := s
	b.transform_by(translation, rotation)
	return b
}

// transform_by rotates the sphere around the origin, then translates it.
pub fn (mut s BoundingSphere) transform_by(translation math.Vec3A, rotation math.Quat) {
	s.rotate_by(rotation)
	s.translate_by(translation)
}

// translated_by returns the sphere moved by `translation`.
pub fn (s BoundingSphere) translated_by(translation math.Vec3A) BoundingSphere {
	mut b := s
	b.translate_by(translation)
	return b
}

// translate_by moves the sphere by `translation`.
pub fn (mut s BoundingSphere) translate_by(translation math.Vec3A) {
	s.center = s.center + translation
}

// rotated_by returns the sphere rotated around the origin.
pub fn (s BoundingSphere) rotated_by(rotation math.Quat) BoundingSphere {
	mut b := s
	b.rotate_by(rotation)
	return b
}

// rotate_by rotates the sphere around the origin.
pub fn (mut s BoundingSphere) rotate_by(rotation math.Quat) {
	s.center = rotation.mul_vec3a(s.center)
}

// intersects_sphere reports whether the spheres overlap.
pub fn (s BoundingSphere) intersects_sphere(other BoundingSphere) bool {
	center_distance_squared := s.center.distance_squared(other.center)
	radius_sum_squared := ops.squared(s.radius() + other.radius())
	return center_distance_squared <= radius_sum_squared
}

// intersects_aabb reports whether the sphere and the box overlap.
pub fn (s BoundingSphere) intersects_aabb(aabb Aabb3d) bool {
	return aabb.intersects_sphere(s)
}
