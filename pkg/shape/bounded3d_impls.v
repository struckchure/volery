// `aabb_3d` and `bounding_sphere` for the 3D primitives Bevy bounds (Bevy
// 0.20 crates/bevy_shape/src/bounding/bounded3d/primitive_impls.rs), with
// Bevy's operation order. Bevy's `impl Into<Isometry3d>` parameters take an
// `Isometry3d`, as elsewhere in this module.
module shape

import volery.pkg.math
import volery.pkg.math.ops

// sqrt_vec3a is `Vec3A::new(sqrt(e.x), sqrt(e.y), sqrt(e.z))`.
fn sqrt_vec3a(e math.Vec3A) math.Vec3A {
	return math.vec3a(ops.sqrt(e.x), ops.sqrt(e.y), ops.sqrt(e.z))
}

// disc_extents is `(ONE - d * d).max(ZERO)` square-rooted per component: the
// half-extents of a unit disc with normal `d` (iquilezles.org/articles/diskbbox).
fn disc_extents(d math.Vec3A) math.Vec3A {
	e := (math.vec3a_one - d * d).max(math.vec3a_zero)
	return sqrt_vec3a(e)
}

// --- Sphere ----------------------------------------------------------------------

// aabb_3d returns the box of the sphere placed by `isometry`.
pub fn (s Sphere) aabb_3d(isometry math.Isometry3d) Aabb3d {
	return aabb3d(isometry.translation, math.vec3a_splat(s.radius))
}

// bounding_sphere returns the sphere itself placed by `isometry`.
pub fn (s Sphere) bounding_sphere(isometry math.Isometry3d) BoundingSphere {
	return bounding_sphere(isometry.translation, s.radius)
}

// --- InfinitePlane3d -------------------------------------------------------------

// aabb_3d is flat along the normal when it is an axis and `f32::MAX / 2`
// elsewhere.
pub fn (p InfinitePlane3d) aabb_3d(isometry math.Isometry3d) Aabb3d {
	normal := isometry.rotation.mul_vec3(p.normal.as_vec3())
	facing_x := normal == math.vec3_x || normal == math.vec3_neg_x
	facing_y := normal == math.vec3_y || normal == math.vec3_neg_y
	facing_z := normal == math.vec3_z || normal == math.vec3_neg_z
	half_width := if facing_x { f32(0.0) } else { half_f32_max }
	half_height := if facing_y { f32(0.0) } else { half_f32_max }
	half_depth := if facing_z { f32(0.0) } else { half_f32_max }
	return aabb3d(isometry.translation, math.vec3a(half_width, half_height, half_depth))
}

// bounding_sphere has radius `f32::MAX / 2`.
pub fn (p InfinitePlane3d) bounding_sphere(isometry math.Isometry3d) BoundingSphere {
	return bounding_sphere(isometry.translation, half_f32_max)
}

// --- Line3d ----------------------------------------------------------------------

// aabb_3d is flat on the axes the line does not move along and `f32::MAX /
// 2` on the others.
pub fn (l Line3d) aabb_3d(isometry math.Isometry3d) Aabb3d {
	direction := isometry.rotation.mul_vec3(l.direction.as_vec3())
	half_width := if direction.x == 0.0 { f32(0.0) } else { half_f32_max }
	half_height := if direction.y == 0.0 { f32(0.0) } else { half_f32_max }
	half_depth := if direction.z == 0.0 { f32(0.0) } else { half_f32_max }
	return aabb3d(isometry.translation, math.vec3a(half_width, half_height, half_depth))
}

// bounding_sphere has radius `f32::MAX / 2`.
pub fn (l Line3d) bounding_sphere(isometry math.Isometry3d) BoundingSphere {
	return bounding_sphere(isometry.translation, half_f32_max)
}

// --- Segment3d -------------------------------------------------------------------

// aabb_3d returns the box of the two endpoints placed by `isometry`.
pub fn (s Segment3d) aabb_3d(isometry math.Isometry3d) Aabb3d {
	return aabb3d_from_point_cloud(isometry, [s.point1().to_vec3a(), s.point2().to_vec3a()])
}

// bounding_sphere is centered on the segment's midpoint.
pub fn (s Segment3d) bounding_sphere(isometry math.Isometry3d) BoundingSphere {
	local_sphere := bounding_sphere(s.center().to_vec3a(), s.length() / 2.0)
	return local_sphere.transformed_by(isometry.translation, isometry.rotation)
}

// --- Polyline3d ------------------------------------------------------------------

// aabb_3d returns the box of the vertices placed by `isometry`.
pub fn (p Polyline3d) aabb_3d(isometry math.Isometry3d) Aabb3d {
	return aabb3d_from_point_cloud(isometry, to_vec3a_points(p.vertices))
}

// bounding_sphere is centered on the vertices' mean.
pub fn (p Polyline3d) bounding_sphere(isometry math.Isometry3d) BoundingSphere {
	return bounding_sphere_from_point_cloud(isometry, to_vec3a_points(p.vertices))
}

// --- Cuboid ----------------------------------------------------------------------

// aabb_3d transforms the half-size by the absolute rotation matrix.
pub fn (c Cuboid) aabb_3d(isometry math.Isometry3d) Aabb3d {
	rot_mat := math.mat3_from_quat(isometry.rotation)
	abs_rot_mat := math.mat3_from_cols(rot_mat.x_axis.abs(), rot_mat.y_axis.abs(), rot_mat.z_axis.abs())
	half_size := abs_rot_mat.mul_vec3(c.half_size)
	return aabb3d(isometry.translation, half_size.to_vec3a())
}

// bounding_sphere has radius `half_size.length()`.
pub fn (c Cuboid) bounding_sphere(isometry math.Isometry3d) BoundingSphere {
	return bounding_sphere(isometry.translation, c.half_size.length())
}

// --- Cylinder --------------------------------------------------------------------

// aabb_3d bounds the two end discs.
pub fn (c Cylinder) aabb_3d(isometry math.Isometry3d) Aabb3d {
	segment_dir := isometry.rotation.mul_vec3a(math.vec3a_y)
	top := segment_dir.mul_scalar(c.half_height)
	bottom := top.neg()
	half_size := disc_extents(segment_dir).mul_scalar(c.radius)
	return Aabb3d{
		min: isometry.translation + (top - half_size).min(bottom - half_size)
		max: isometry.translation + (top + half_size).max(bottom + half_size)
	}
}

// bounding_sphere has radius `hypot(radius, half_height)`.
pub fn (c Cylinder) bounding_sphere(isometry math.Isometry3d) BoundingSphere {
	radius := ops.hypot(c.radius, c.half_height)
	return bounding_sphere(isometry.translation, radius)
}

// --- Capsule3d -------------------------------------------------------------------

// aabb_3d expands the axis segment by the radius.
pub fn (c Capsule3d) aabb_3d(isometry math.Isometry3d) Aabb3d {
	segment_dir := isometry.rotation.mul_vec3a(math.vec3a_y)
	top := segment_dir.mul_scalar(c.half_length)
	bottom := top.neg()
	min := bottom.min(top) - math.vec3a_splat(c.radius)
	max := bottom.max(top) + math.vec3a_splat(c.radius)
	return Aabb3d{
		min: min + isometry.translation
		max: max + isometry.translation
	}
}

// bounding_sphere has radius `radius + half_length`.
pub fn (c Capsule3d) bounding_sphere(isometry math.Isometry3d) BoundingSphere {
	return bounding_sphere(isometry.translation, c.radius + c.half_length)
}

// --- Cone ------------------------------------------------------------------------

// aabb_3d bounds the apex and the base disc.
pub fn (c Cone) aabb_3d(isometry math.Isometry3d) Aabb3d {
	segment_dir := isometry.rotation.mul_vec3a(math.vec3a_y)
	top := segment_dir.mul_scalar(0.5).mul_scalar(c.height)
	bottom := top.neg()
	half_extents := disc_extents(segment_dir)
	return Aabb3d{
		min: isometry.translation + top.min(bottom - half_extents.mul_scalar(c.radius))
		max: isometry.translation + top.max(bottom + half_extents.mul_scalar(c.radius))
	}
}

// bounding_sphere uses the bounding circle of the cone's triangular cross
// section (circular symmetry).
pub fn (c Cone) bounding_sphere(isometry math.Isometry3d) BoundingSphere {
	half_height := f32(0.5) * c.height
	triangle := triangle2d(math.vec2_y.mul_scalar(half_height), math.vec2(-c.radius, -half_height),
		math.vec2(c.radius, -half_height))
	bc := triangle.bounding_circle(math.isometry2d_identity)
	return bounding_sphere(isometry.rotation.mul_vec3a(bc.center.extend(0.0).to_vec3a()) +
		isometry.translation, bc.circle.radius)
}

// --- ConicalFrustum --------------------------------------------------------------

// aabb_3d bounds the top and bottom discs.
pub fn (f ConicalFrustum) aabb_3d(isometry math.Isometry3d) Aabb3d {
	segment_dir := isometry.rotation.mul_vec3a(math.vec3a_y)
	top := segment_dir.mul_scalar(0.5).mul_scalar(f.height)
	bottom := top.neg()
	half_extents := disc_extents(segment_dir)
	return Aabb3d{
		min: isometry.translation + (top - half_extents.mul_scalar(f.radius_top)).min(bottom - half_extents.mul_scalar(f.radius_bottom))
		max: isometry.translation + (top + half_extents.mul_scalar(f.radius_top)).max(bottom + half_extents.mul_scalar(f.radius_bottom))
	}
}

// bounding_sphere is the circumcircle of the trapezoidal cross section,
// clamped to the longer parallel side when its center falls outside.
pub fn (f ConicalFrustum) bounding_sphere(isometry math.Isometry3d) BoundingSphere {
	half_height := f32(0.5) * f.height
	a := math.vec2(-f.radius_top, half_height)
	b := math.vec2(-f.radius_bottom, -half_height)
	ab := a - b
	ab_midpoint := b + ab.mul_scalar(0.5)
	bisector := ab.perp()
	// The bisector meets x = 0 at y = -midpoint.x / bisector.x * bisector.y
	// (ab_midpoint.y is 0).
	circumcenter_y := -ab_midpoint.x / bisector.x * bisector.y
	mut center := math.vec2(0.0, circumcenter_y)
	mut radius := f32(0.0)
	if circumcenter_y <= -half_height {
		center = math.vec2(0.0, -half_height)
		radius = f.radius_bottom
	} else if circumcenter_y >= half_height {
		center = math.vec2(0.0, half_height)
		radius = f.radius_top
	} else {
		radius = a.distance(center)
	}
	return bounding_sphere(isometry.translation +
		isometry.rotation.mul_vec3a(center.extend(0.0).to_vec3a()), radius)
}

// --- Torus -----------------------------------------------------------------------

// aabb_3d bounds the major-radius disc, expanded by the minor radius.
pub fn (t Torus) aabb_3d(isometry math.Isometry3d) Aabb3d {
	normal := isometry.rotation.mul_vec3a(math.vec3a_y)
	disc_half_size := disc_extents(normal).mul_scalar(t.major_radius)
	half_size := disc_half_size + math.vec3a_splat(t.minor_radius)
	return aabb3d(isometry.translation, half_size)
}

// bounding_sphere has the outer radius.
pub fn (t Torus) bounding_sphere(isometry math.Isometry3d) BoundingSphere {
	return bounding_sphere(isometry.translation, t.outer_radius())
}

// --- Triangle3d ------------------------------------------------------------------

// aabb_3d returns the box of the rotated vertices.
pub fn (t Triangle3d) aabb_3d(isometry math.Isometry3d) Aabb3d {
	a := isometry.rotation.mul_vec3(t.vertices[0])
	b := isometry.rotation.mul_vec3(t.vertices[1])
	c := isometry.rotation.mul_vec3(t.vertices[2])
	min := a.min(b).min(c).to_vec3a()
	max := a.max(b).max(c).to_vec3a()
	bounding_center := (max + min).div_scalar(2.0) + isometry.translation
	half_extents := (max - min).div_scalar(2.0)
	return aabb3d(bounding_center, half_extents)
}

// bounding_sphere is the minimal sphere: the circumsphere of an acute
// triangle, otherwise the sphere on the largest side. As in Bevy, only the
// isometry's translation applies (bounded3d/primitive_impls.rs:344).
pub fn (t Triangle3d) bounding_sphere(isometry math.Isometry3d) BoundingSphere {
	if t.is_degenerate() || t.is_obtuse() {
		s1, s2 := t.largest_side()
		p1 := s1.to_vec3a()
		p2 := s2.to_vec3a()
		mid_point := (p1 + p2).div_scalar(2.0)
		radius := mid_point.distance(p1)
		return bounding_sphere(mid_point + isometry.translation, radius)
	}
	a := t.vertices[0]
	circumcenter := t.circumcenter()
	radius := circumcenter.distance(a)
	return bounding_sphere(circumcenter.to_vec3a() + isometry.translation, radius)
}
