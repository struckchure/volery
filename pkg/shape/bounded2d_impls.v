// `aabb_2d` and `bounding_circle` for every 2D primitive (Bevy 0.20
// crates/bevy_shape/src/bounding/bounded2d/primitive_impls.rs), with Bevy's
// operation order. Bevy's `impl Into<Isometry2d>` parameters take an
// `Isometry2d`, as elsewhere in this module.
module shape

import volery.pkg.math
import volery.pkg.math.ops

// fmin is Rust's `f32::min`: a NaN argument yields the other one.
fn fmin(a f32, b f32) f32 {
	if a != a {
		return b
	}
	if b != b {
		return a
	}
	return if a < b { a } else { b }
}

// half_f32_max is `f32::MAX / 2.0`, the extent Bevy gives unbounded shapes so
// growing or shrinking the box does not overflow.
const half_f32_max = math.f32_max / f32(2.0)

// --- Circle ----------------------------------------------------------------------

// aabb_2d returns the box of the circle placed by `isometry`.
pub fn (c Circle) aabb_2d(isometry math.Isometry2d) Aabb2d {
	return aabb2d(isometry.translation, math.vec2_splat(c.radius))
}

// bounding_circle returns the circle itself placed by `isometry`.
pub fn (c Circle) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	return bounding_circle(isometry.translation, c.radius)
}

// --- Arc2d, CircularSector, CircularSegment -----------------------------------

// arc_bounding_points returns the endpoints of the rotated arc and the
// axis-aligned extrema of its circle that the arc covers (at most 6; the
// sector adds its center as a 7th) (primitive_impls.rs:32).
fn arc_bounding_points(arc Arc2d, rotation math.Rot2) []math.Vec2 {
	mut bounds := []math.Vec2{cap: 7}
	bounds << rotation.mul_vec2(arc.left_endpoint())
	bounds << rotation.mul_vec2(arc.right_endpoint())
	// The half-angles are measured from π/2, the angle of +Y.
	left_angle := ops.rem_euclid(frac_pi_2 + arc.half_angle + rotation.as_radians(), tau)
	right_angle := ops.rem_euclid(frac_pi_2 - arc.half_angle + rotation.as_radians(), tau)
	inverted := left_angle < right_angle
	for extremum in [math.vec2_x, math.vec2_y, math.vec2_neg_x, math.vec2_neg_y] {
		angle := ops.rem_euclid(extremum.to_angle(), tau)
		// inverted: right_angle > left_angle, so the arc covers the angles
		// outside them.
		angle_within_parameters := if inverted {
			angle >= right_angle || angle <= left_angle
		} else {
			angle >= right_angle && angle <= left_angle
		}
		if angle_within_parameters {
			bounds << extremum.mul_scalar(arc.radius)
		}
	}
	return bounds
}

// aabb_2d returns the box of the arc placed by `isometry`.
pub fn (a Arc2d) aabb_2d(isometry math.Isometry2d) Aabb2d {
	// An arc of a whole circle or more has the circle's box.
	if a.half_angle >= pi {
		return circle(a.radius).aabb_2d(isometry)
	}
	return aabb2d_from_point_cloud(math.isometry2d_from_translation(isometry.translation),
		arc_bounding_points(a, isometry.rotation))
}

// bounding_circle returns the arc's circle when the arc is major, else the
// circle on its chord.
pub fn (a Arc2d) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	if a.is_major() {
		return bounding_circle(isometry.translation, a.radius)
	}
	center := isometry.rotation.mul_vec2(a.chord_midpoint())
	return bounding_circle(center + isometry.translation, a.half_chord_length())
}

// aabb_2d returns the box of the sector placed by `isometry`.
pub fn (s CircularSector) aabb_2d(isometry math.Isometry2d) Aabb2d {
	if s.half_angle() >= pi {
		return circle(s.radius()).aabb_2d(isometry)
	}
	// The arc's points, plus the circle's center.
	mut bounds := arc_bounding_points(s.arc, isometry.rotation)
	bounds << math.vec2_zero
	return aabb2d_from_point_cloud(math.isometry2d_from_translation(isometry.translation),
		bounds)
}

// bounding_circle returns the sector's circle when its arc is major, else the
// circumcircle of the center and the arc's endpoints.
pub fn (s CircularSector) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	if s.arc.is_major() {
		return bounding_circle(isometry.translation, s.arc.radius)
	}
	return triangle2d(math.vec2_zero, s.arc.left_endpoint(), s.arc.right_endpoint()).bounding_circle(isometry)
}

// aabb_2d returns the box of the segment's arc placed by `isometry`.
pub fn (s CircularSegment) aabb_2d(isometry math.Isometry2d) Aabb2d {
	return s.arc.aabb_2d(isometry)
}

// bounding_circle returns the bounding circle of the segment's arc.
pub fn (s CircularSegment) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	return s.arc.bounding_circle(isometry)
}

// --- Ellipse, Annulus, Rhombus ---------------------------------------------------

// aabb_2d returns the box of the rotated ellipse placed by `isometry`.
pub fn (e Ellipse) aabb_2d(isometry math.Isometry2d) Aabb2d {
	hw, hh := e.half_size.x, e.half_size.y
	alpha_sin, alpha_cos := isometry.rotation.sin_cos()
	// sin(alpha + π/2) = cos(alpha), cos(alpha + π/2) = -sin(alpha).
	beta_sin, beta_cos := alpha_cos, -alpha_sin
	// U and V, the extremes of the ellipse.
	ux, uy := hw * alpha_cos, hw * alpha_sin
	vx, vy := hh * beta_cos, hh * beta_sin
	half_size := math.vec2(ops.hypot(ux, vx), ops.hypot(uy, vy))
	return aabb2d(isometry.translation, half_size)
}

// bounding_circle returns the circle of the semi-major axis.
pub fn (e Ellipse) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	return bounding_circle(isometry.translation, e.semi_major())
}

// aabb_2d returns the box of the outer circle.
pub fn (a Annulus) aabb_2d(isometry math.Isometry2d) Aabb2d {
	return aabb2d(isometry.translation, math.vec2_splat(a.outer_circle.radius))
}

// bounding_circle returns the outer circle.
pub fn (a Annulus) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	return bounding_circle(isometry.translation, a.outer_circle.radius)
}

// aabb_2d returns the box of the rotated rhombus placed by `isometry`.
pub fn (r Rhombus) aabb_2d(isometry math.Isometry2d) Aabb2d {
	rotated_x_half_diagonal := isometry.rotation.mul_vec2(math.vec2(r.half_diagonals.x,
		0.0))
	rotated_y_half_diagonal := isometry.rotation.mul_vec2(math.vec2(0.0, r.half_diagonals.y))
	aabb_half_extent := rotated_x_half_diagonal.abs().max(rotated_y_half_diagonal.abs())
	return Aabb2d{
		min: aabb_half_extent.neg() + isometry.translation
		max: aabb_half_extent + isometry.translation
	}
}

// bounding_circle returns the circumcircle.
pub fn (r Rhombus) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	return bounding_circle(isometry.translation, r.circumradius())
}

// --- unbounded shapes ------------------------------------------------------------

// aabb_2d is zero-width along an axis the plane faces, `f32_max / 2` elsewhere.
pub fn (p Plane2d) aabb_2d(isometry math.Isometry2d) Aabb2d {
	normal := isometry.rotation.mul_vec2(p.normal.as_vec2())
	facing_x := normal == math.vec2_x || normal == math.vec2_neg_x
	facing_y := normal == math.vec2_y || normal == math.vec2_neg_y
	half_width := if facing_x { f32(0.0) } else { half_f32_max }
	half_height := if facing_y { f32(0.0) } else { half_f32_max }
	return aabb2d(isometry.translation, math.vec2(half_width, half_height))
}

// bounding_circle has radius `f32_max / 2`.
pub fn (p Plane2d) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	return bounding_circle(isometry.translation, half_f32_max)
}

// aabb_2d is zero-width across an axis the line does not move along,
// `f32_max / 2` elsewhere.
pub fn (l Line2d) aabb_2d(isometry math.Isometry2d) Aabb2d {
	direction := isometry.rotation.mul_vec2(l.direction.as_vec2())
	half_width := if direction.x == 0.0 { f32(0.0) } else { half_f32_max }
	half_height := if direction.y == 0.0 { f32(0.0) } else { half_f32_max }
	return aabb2d(isometry.translation, math.vec2(half_width, half_height))
}

// bounding_circle has radius `f32_max / 2`.
pub fn (l Line2d) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	return bounding_circle(isometry.translation, half_f32_max)
}

// --- segments, polylines, triangles, polygons -------------------------------------

// aabb_2d returns the box of the segment's endpoints placed by `isometry`.
pub fn (s Segment2d) aabb_2d(isometry math.Isometry2d) Aabb2d {
	return aabb2d_from_point_cloud(isometry, [s.point1(), s.point2()])
}

// bounding_circle returns the circle on the segment as diameter.
pub fn (s Segment2d) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	local_center := s.center()
	radius := local_center.distance(s.point1())
	local_circle := bounding_circle(local_center, radius)
	return local_circle.transformed_by(isometry.translation, isometry.rotation)
}

// aabb_2d returns the box of the vertices placed by `isometry`.
pub fn (p Polyline2d) aabb_2d(isometry math.Isometry2d) Aabb2d {
	return aabb2d_from_point_cloud(isometry, p.vertices)
}

// bounding_circle returns a circle around the vertices' mean.
pub fn (p Polyline2d) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	return bounding_circle_from_point_cloud(isometry, p.vertices)
}

// aabb_2d returns the box of the rotated triangle placed by `isometry`.
pub fn (t Triangle2d) aabb_2d(isometry math.Isometry2d) Aabb2d {
	a := isometry.rotation.mul_vec2(t.vertices[0])
	b := isometry.rotation.mul_vec2(t.vertices[1])
	c := isometry.rotation.mul_vec2(t.vertices[2])
	min := math.vec2(fmin(fmin(a.x, b.x), c.x), fmin(fmin(a.y, b.y), c.y))
	max := math.vec2(fmax(fmax(a.x, b.x), c.x), fmax(fmax(a.y, b.y), c.y))
	return Aabb2d{
		min: min + isometry.translation
		max: max + isometry.translation
	}
}

// bounding_circle returns the smallest enclosing circle: on the longest side
// for an obtuse or right triangle, the circumcircle for an acute one.
pub fn (t Triangle2d) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	a, b, c := t.vertices[0], t.vertices[1], t.vertices[2]
	// The side opposite the obtuse or right angle, if there is one.
	mut has_side := true
	mut point1 := math.vec2_zero
	mut point2 := math.vec2_zero
	if (b - a).dot(c - a) <= 0.0 {
		point1, point2 = b, c
	} else if (c - b).dot(a - b) <= 0.0 {
		point1, point2 = c, a
	} else if (a - c).dot(b - c) <= 0.0 {
		point1, point2 = a, b
	} else {
		has_side = false
	}
	if has_side {
		return segment2d(point1, point2).bounding_circle(isometry)
	}
	circ, circumcenter := t.circumcircle()
	return bounding_circle(isometry.mul_vec2(circumcenter), circ.radius)
}

// aabb_2d returns the box of the rotated rectangle placed by `isometry`.
pub fn (r Rectangle) aabb_2d(isometry math.Isometry2d) Aabb2d {
	// The half-extents through the absolute rotation matrix.
	sin, cos := isometry.rotation.sin_cos()
	abs_rot_mat := math.mat2_from_cols_array([ops.abs(cos), ops.abs(sin), ops.abs(sin), ops.abs(cos)]!)
	half_size := abs_rot_mat.mul_vec2(r.half_size)
	return aabb2d(isometry.translation, half_size)
}

// bounding_circle returns the circumcircle.
pub fn (r Rectangle) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	radius := r.half_size.length()
	return bounding_circle(isometry.translation, radius)
}

// aabb_2d returns the box of the vertices placed by `isometry`.
pub fn (p Polygon) aabb_2d(isometry math.Isometry2d) Aabb2d {
	return aabb2d_from_point_cloud(isometry, p.vertices)
}

// bounding_circle returns a circle around the vertices' mean.
pub fn (p Polygon) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	return bounding_circle_from_point_cloud(isometry, p.vertices)
}

// aabb_2d returns the box of the vertices placed by `isometry`.
pub fn (p ConvexPolygon) aabb_2d(isometry math.Isometry2d) Aabb2d {
	return aabb2d_from_point_cloud(isometry, p.vertices())
}

// bounding_circle returns a circle around the vertices' mean.
pub fn (p ConvexPolygon) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	return bounding_circle_from_point_cloud(isometry, p.vertices())
}

// aabb_2d returns the box of the rotated vertices placed by `isometry`. As
// in Bevy the box starts at the origin, the polygon's center.
pub fn (p RegularPolygon) aabb_2d(isometry math.Isometry2d) Aabb2d {
	mut min := math.vec2_zero
	mut max := math.vec2_zero
	for vertex in p.vertices(isometry.rotation.as_radians()) {
		min = min.min(vertex)
		max = max.max(vertex)
	}
	return Aabb2d{
		min: min + isometry.translation
		max: max + isometry.translation
	}
}

// bounding_circle returns the circumcircle.
pub fn (p RegularPolygon) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	return bounding_circle(isometry.translation, p.circumcircle.radius)
}

// aabb_2d returns the box of the rotated capsule placed by `isometry`.
pub fn (c Capsule2d) aabb_2d(isometry math.Isometry2d) Aabb2d {
	// The segment between the rotated capsule's semicircles.
	segment := segment2d_from_direction_and_length(isometry.rotation.mul_dir2(math.dir2_y),
		c.half_length * 2.0)
	a, b := segment.point1(), segment.point2()
	// Grown by the radius, the capsule's half-extents.
	min := a.min(b) - math.vec2_splat(c.radius)
	max := a.max(b) + math.vec2_splat(c.radius)
	return Aabb2d{
		min: min + isometry.translation
		max: max + isometry.translation
	}
}

// bounding_circle has radius `radius + half_length`.
pub fn (c Capsule2d) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	return bounding_circle(isometry.translation, c.radius + c.half_length)
}

// aabb_2d returns the box of the outer shape.
pub fn (r Ring[P]) aabb_2d(isometry math.Isometry2d) Aabb2d {
	return r.outer_shape.aabb_2d(isometry)
}

// bounding_circle returns the bounding circle of the outer shape.
pub fn (r Ring[P]) bounding_circle(isometry math.Isometry2d) BoundingCircle {
	return r.outer_shape.bounding_circle(isometry)
}
