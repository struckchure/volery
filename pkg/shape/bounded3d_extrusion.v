// 3D bounding volumes of extrusions (Bevy 0.20
// crates/bevy_shape/src/bounding/bounded3d/extrusion.rs). Bevy's
// `BoundedExtrusion` trait is the V interface `BoundedExtrusion`; its two
// default methods are the functions `bounded_extrusion_aabb_3d` and
// `bounded_extrusion_bounding_sphere`, which take any `Bounded2d`. The 2D
// primitives Bevy implements it for (circle, ellipse, line, segment,
// polyline, triangle, rectangle, polygon, regular polygon, capsule, and
// rings of those) have `extrusion_aabb_3d` / `extrusion_bounding_sphere`
// methods, so `Extrusion[T]` of any of them is a `Bounded3d`. A type of your
// own gets the same by adding the two methods, usually calling the default
// functions. Rust only defines the bounds when `T: BoundedExtrusion`; V
// instantiates every method of a generic struct it uses, so here the bounds
// of an `Extrusion[T]` or `Ring[P]` whose shape lacks them compile and panic
// when called (`$if T is BoundedExtrusion` picks the path at compile time).
module shape

import volery.pkg.math
import volery.pkg.math.ops

// BoundedExtrusion is a 2D shape whose extrusions have 3D bounding volumes
// (Bevy's `BoundedExtrusion`).
pub interface BoundedExtrusion {
	extrusion_aabb_3d(half_depth f32, isometry math.Isometry3d) Aabb3d
	extrusion_bounding_sphere(half_depth f32, isometry math.Isometry3d) BoundingSphere
}

// aabb_3d returns the box of the extrusion placed by `isometry`.
pub fn (e Extrusion[T]) aabb_3d(isometry math.Isometry3d) Aabb3d {
	$if T is BoundedExtrusion {
		return e.base_shape.extrusion_aabb_3d(e.half_depth, isometry)
	} $else {
		panic('Extrusion.aabb_3d: the base shape has no extrusion bounds (BoundedExtrusion)')
	}
}

// bounding_sphere returns the bounding sphere of the extrusion placed by
// `isometry`.
pub fn (e Extrusion[T]) bounding_sphere(isometry math.Isometry3d) BoundingSphere {
	$if T is BoundedExtrusion {
		return e.base_shape.extrusion_bounding_sphere(e.half_depth, isometry)
	} $else {
		panic('Extrusion.bounding_sphere: the base shape has no extrusion bounds (BoundedExtrusion)')
	}
}

// bounded_extrusion_aabb_3d is Bevy's default `extrusion_aabb_3d`: for each
// axis, the base shape's Aabb2d along the line where the cap plane meets the
// axis plane, scaled by how much of it reaches that axis.
pub fn bounded_extrusion_aabb_3d(shape Bounded2d, half_depth f32, isometry math.Isometry3d) Aabb3d {
	cap_normal := isometry.rotation.mul_vec3a(math.vec3a_z)
	conjugate_rot := isometry.rotation.conjugate()
	mut half_sizes := [3]f32{}
	mut offsets := [3]f32{}
	for i, ax in math.vec3a_axes {
		// The direction of the line where a plane with normal `ax` meets the
		// plane of the cap.
		intersect_line := ax.cross(cap_normal)
		if intersect_line.length_squared() <= f32_epsilon {
			continue
		}
		// The line's normal, rotated into the XY plane.
		line_normal := conjugate_rot.mul_vec3a(intersect_line).yx()
		angle := line_normal.to_angle()
		// The cap plane is not always orthogonal to the `ax` plane, so only
		// part of the Aabb2d reaches this axis.
		scale := cap_normal.reject_from(ax).length()
		// Rotated so the line of intersection is parallel to Y, the Aabb2d's X
		// extent is the one closest to the `ax` plane.
		aabb := shape.aabb_2d(math.isometry2d_from_rotation(math.rot2_radians(angle)))
		half_sizes[i] = aabb.half_size().x * scale
		offsets[i] = aabb.center().x * scale
	}
	offset := math.vec3a_from_array(offsets)
	cap_size := math.vec3a_from_array(half_sizes).abs()
	depth := isometry.rotation.mul_vec3a(math.vec3a(0.0, 0.0, half_depth))
	return aabb3d(isometry.translation - offset, cap_size + depth.abs())
}

// bounded_extrusion_bounding_sphere is Bevy's default
// `extrusion_bounding_sphere`: the sphere around the cylinder spanned by the
// base shape's bounding circle on both caps.
pub fn bounded_extrusion_bounding_sphere(shape Bounded2d, half_depth f32, isometry math.Isometry3d) BoundingSphere {
	bc := shape.bounding_circle(math.isometry2d_identity)
	radius := ops.hypot(bc.circle.radius, half_depth)
	center := isometry.mul_vec3a(bc.center.extend(0.0).to_vec3a())
	return bounding_sphere(center, radius)
}

// grown_point_cloud_extrusion is the shared body of the polyline, triangle,
// polygon and regular polygon extrusions: the box of the base vertices,
// grown by the rotated half-depth.
fn grown_point_cloud_extrusion(vertices []math.Vec2, half_depth f32, isometry math.Isometry3d) Aabb3d {
	mut points := []math.Vec3A{cap: vertices.len}
	for v in vertices {
		points << v.extend(0.0).to_vec3a()
	}
	aabb := aabb3d_from_point_cloud(isometry, points)
	depth := isometry.rotation.mul_vec3a(math.vec3a(0.0, 0.0, half_depth))
	return aabb.grow(depth.abs())
}

// --- Circle ----------------------------------------------------------------------

// extrusion_aabb_3d bounds the two cap discs.
pub fn (c Circle) extrusion_aabb_3d(half_depth f32, isometry math.Isometry3d) Aabb3d {
	segment_dir := isometry.rotation.mul_vec3a(math.vec3a_z)
	top := segment_dir.mul_scalar(half_depth).abs()
	half_size := disc_extents(segment_dir).mul_scalar(c.radius)
	return Aabb3d{
		min: isometry.translation - half_size - top
		max: isometry.translation + half_size + top
	}
}

// extrusion_bounding_sphere is the default (bounded_extrusion_bounding_sphere).
pub fn (c Circle) extrusion_bounding_sphere(half_depth f32, isometry math.Isometry3d) BoundingSphere {
	return bounded_extrusion_bounding_sphere(c, half_depth, isometry)
}

// --- Ellipse ---------------------------------------------------------------------

// extrusion_aabb_3d finds, for each axis, the point of the rotated ellipse
// furthest along it.
pub fn (e Ellipse) extrusion_aabb_3d(half_depth f32, isometry math.Isometry3d) Aabb3d {
	a := e.half_size.x
	b := e.half_size.y
	normal := isometry.rotation.mul_vec3a(math.vec3a_z)
	conjugate_rot := isometry.rotation.conjugate()
	mut extremes := []math.Vec3A{cap: 3}
	for ax in math.vec3a_axes {
		extremes << ellipse_extreme_along(a, b, ax, normal, conjugate_rot, isometry.rotation)
	}
	half_size := math.vec3a(extremes[0].x, extremes[1].y, extremes[2].z).abs() +
		normal.mul_scalar(half_depth).abs()
	return aabb3d(isometry.translation, half_size)
}

// ellipse_extreme_along is the closure Bevy maps over `Vec3A::AXES` in the
// ellipse extrusion (extrusion.rs:41).
fn ellipse_extreme_along(a f32, b f32, ax math.Vec3A, normal math.Vec3A, conjugate_rot math.Quat, rotation math.Quat) math.Vec3A {
	axis := conjugate_rot.mul_vec3a(ax.reject_from(normal)).xy().try_normalize() or {
		return math.vec3a_zero
	}
	if axis.element_product() == 0.0 {
		return rotation.mul_vec3a(math.vec3a(a * axis.y, b * axis.x, 0.0))
	}
	m := -axis.x / axis.y
	signum := axis.signum()
	y := signum.y * b * b / ops.sqrt(b * b + m * m * a * a)
	x := signum.x * a * ops.sqrt(f32(1.0) - y * y / b / b)
	return rotation.mul_vec3a(math.vec3a(x, y, 0.0))
}

// extrusion_bounding_sphere is the default (bounded_extrusion_bounding_sphere).
pub fn (e Ellipse) extrusion_bounding_sphere(half_depth f32, isometry math.Isometry3d) BoundingSphere {
	return bounded_extrusion_bounding_sphere(e, half_depth, isometry)
}

// --- Line2d ----------------------------------------------------------------------

// extrusion_aabb_3d is the rotated half-depth on the axes the line does not
// move along and `f32::MAX / 2` on the others.
pub fn (l Line2d) extrusion_aabb_3d(half_depth f32, isometry math.Isometry3d) Aabb3d {
	dir := isometry.rotation.mul_vec3a(l.direction.as_vec2().extend(0.0).to_vec3a())
	depth := isometry.rotation.mul_vec3a(math.vec3a(0.0, 0.0, half_depth)).abs()
	half_size := math.vec3a(if dir.x == 0.0 { depth.x } else { half_f32_max }, if dir.y == 0.0 {
		depth.y
	} else {
		half_f32_max
	}, if dir.z == 0.0 { depth.z } else { half_f32_max })
	return aabb3d(isometry.translation, half_size)
}

// extrusion_bounding_sphere is the default (bounded_extrusion_bounding_sphere).
pub fn (l Line2d) extrusion_bounding_sphere(half_depth f32, isometry math.Isometry3d) BoundingSphere {
	return bounded_extrusion_bounding_sphere(l, half_depth, isometry)
}

// --- Segment2d -------------------------------------------------------------------

// extrusion_aabb_3d is centered on the isometry: the half-size is the
// rotated first endpoint plus the rotated half-depth, both made positive.
pub fn (s Segment2d) extrusion_aabb_3d(half_depth f32, isometry math.Isometry3d) Aabb3d {
	half_size := isometry.rotation.mul_vec3a(s.point1().extend(0.0).to_vec3a())
	depth := isometry.rotation.mul_vec3a(math.vec3a(0.0, 0.0, half_depth))
	return aabb3d(isometry.translation, half_size.abs() + depth.abs())
}

// extrusion_bounding_sphere is the default (bounded_extrusion_bounding_sphere).
pub fn (s Segment2d) extrusion_bounding_sphere(half_depth f32, isometry math.Isometry3d) BoundingSphere {
	return bounded_extrusion_bounding_sphere(s, half_depth, isometry)
}

// --- Polyline2d ------------------------------------------------------------------

// extrusion_aabb_3d is the box of the vertices grown by the rotated
// half-depth.
pub fn (p Polyline2d) extrusion_aabb_3d(half_depth f32, isometry math.Isometry3d) Aabb3d {
	return grown_point_cloud_extrusion(p.vertices, half_depth, isometry)
}

// extrusion_bounding_sphere is the default (bounded_extrusion_bounding_sphere).
pub fn (p Polyline2d) extrusion_bounding_sphere(half_depth f32, isometry math.Isometry3d) BoundingSphere {
	return bounded_extrusion_bounding_sphere(p, half_depth, isometry)
}

// --- Triangle2d ------------------------------------------------------------------

// extrusion_aabb_3d is the box of the vertices grown by the rotated
// half-depth.
pub fn (t Triangle2d) extrusion_aabb_3d(half_depth f32, isometry math.Isometry3d) Aabb3d {
	return grown_point_cloud_extrusion(t.vertices[..], half_depth, isometry)
}

// extrusion_bounding_sphere is the default (bounded_extrusion_bounding_sphere).
pub fn (t Triangle2d) extrusion_bounding_sphere(half_depth f32, isometry math.Isometry3d) BoundingSphere {
	return bounded_extrusion_bounding_sphere(t, half_depth, isometry)
}

// --- Rectangle -------------------------------------------------------------------

// extrusion_aabb_3d is the box of the cuboid the rectangle extrudes to.
pub fn (r Rectangle) extrusion_aabb_3d(half_depth f32, isometry math.Isometry3d) Aabb3d {
	return Cuboid{
		half_size: r.half_size.extend(half_depth)
	}.aabb_3d(isometry)
}

// extrusion_bounding_sphere is the default (bounded_extrusion_bounding_sphere).
pub fn (r Rectangle) extrusion_bounding_sphere(half_depth f32, isometry math.Isometry3d) BoundingSphere {
	return bounded_extrusion_bounding_sphere(r, half_depth, isometry)
}

// --- Polygon ---------------------------------------------------------------------

// extrusion_aabb_3d is the box of the vertices grown by the rotated
// half-depth.
pub fn (p Polygon) extrusion_aabb_3d(half_depth f32, isometry math.Isometry3d) Aabb3d {
	return grown_point_cloud_extrusion(p.vertices, half_depth, isometry)
}

// extrusion_bounding_sphere is the default (bounded_extrusion_bounding_sphere).
pub fn (p Polygon) extrusion_bounding_sphere(half_depth f32, isometry math.Isometry3d) BoundingSphere {
	return bounded_extrusion_bounding_sphere(p, half_depth, isometry)
}

// --- RegularPolygon --------------------------------------------------------------

// extrusion_aabb_3d is the box of the vertices (at rotation 0) grown by the
// rotated half-depth.
pub fn (p RegularPolygon) extrusion_aabb_3d(half_depth f32, isometry math.Isometry3d) Aabb3d {
	return grown_point_cloud_extrusion(p.vertices(0.0), half_depth, isometry)
}

// extrusion_bounding_sphere is the default (bounded_extrusion_bounding_sphere).
pub fn (p RegularPolygon) extrusion_bounding_sphere(half_depth f32, isometry math.Isometry3d) BoundingSphere {
	return bounded_extrusion_bounding_sphere(p, half_depth, isometry)
}

// --- Capsule2d -------------------------------------------------------------------

// extrusion_aabb_3d bounds the cylinder along Z through the capsule's
// centre, expanded by the rotated half-length.
pub fn (c Capsule2d) extrusion_aabb_3d(half_depth f32, isometry math.Isometry3d) Aabb3d {
	aabb := Cylinder{
		half_height: half_depth
		radius:      c.radius
	}.aabb_3d(math.isometry3d_from_rotation(isometry.rotation * math.quat_from_rotation_x(frac_pi_2)))
	up := isometry.rotation.mul_vec3a(math.vec3a(0.0, c.half_length, 0.0))
	half_size := aabb.max + up.abs()
	return aabb3d(isometry.translation, half_size)
}

// extrusion_bounding_sphere is the default (bounded_extrusion_bounding_sphere).
pub fn (c Capsule2d) extrusion_bounding_sphere(half_depth f32, isometry math.Isometry3d) BoundingSphere {
	return bounded_extrusion_bounding_sphere(c, half_depth, isometry)
}

// --- Ring[P] ---------------------------------------------------------------------

// extrusion_aabb_3d returns the box of the outer shape's extrusion.
pub fn (r Ring[P]) extrusion_aabb_3d(half_depth f32, isometry math.Isometry3d) Aabb3d {
	$if P is BoundedExtrusion {
		return r.outer_shape.extrusion_aabb_3d(half_depth, isometry)
	} $else {
		panic('Ring.extrusion_aabb_3d: the outer shape has no extrusion bounds (BoundedExtrusion)')
	}
}

// extrusion_bounding_sphere returns the sphere of the outer shape's
// extrusion.
pub fn (r Ring[P]) extrusion_bounding_sphere(half_depth f32, isometry math.Isometry3d) BoundingSphere {
	$if P is BoundedExtrusion {
		return r.outer_shape.extrusion_bounding_sphere(half_depth, isometry)
	} $else {
		panic('Ring.extrusion_bounding_sphere: the outer shape has no extrusion bounds (BoundedExtrusion)')
	}
}
