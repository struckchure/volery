// 2D primitives (Bevy 0.20 `bevy_shape/src/dim2.rs`). Field defaults are
// Bevy's `Default` values, so `Circle{}` is Bevy's `Circle::default()`.
// Constructors are module functions named after the type (`circle(r)` is
// `Circle::new(r)`, `arc2d_from_degrees(…)` is `Arc2d::from_degrees(…)`).
module shape

import volery.pkg.math
import volery.pkg.math.ops

// --- Circle ----------------------------------------------------------------------

// Circle is a circle centred on the origin (Bevy's `Circle`).
pub struct Circle {
pub mut:
	radius f32 = 0.5
}

// circle creates a Circle (Bevy's `Circle::new`).
pub fn circle(radius f32) Circle {
	return Circle{radius}
}

// diameter returns 2 * radius.
pub fn (c Circle) diameter() f32 {
	return f32(2) * c.radius
}

// closest_point returns the point inside the circle closest to `point`.
pub fn (c Circle) closest_point(point math.Vec2) math.Vec2 {
	distance_squared := point.length_squared()
	if distance_squared <= ops.squared(c.radius) {
		return point
	}
	dir_to_point := point.div_scalar(ops.sqrt(distance_squared))
	return dir_to_point.mul_scalar(c.radius)
}

// area returns π r².
pub fn (c Circle) area() f32 {
	return pi * ops.squared(c.radius)
}

// perimeter returns 2 π r.
pub fn (c Circle) perimeter() f32 {
	return f32(2) * pi * c.radius
}

// --- Arc2d -----------------------------------------------------------------------

// Arc2d is an arc of a circle centred on the origin, symmetric about +Y
// (Bevy's `Arc2d`).
pub struct Arc2d {
pub mut:
	radius     f32 = 0.5
	half_angle f32 = f32(2) * frac_pi_3
}

// arc2d creates an arc from its radius and half angle (Bevy's `Arc2d::new`).
pub fn arc2d(radius f32, half_angle f32) Arc2d {
	return Arc2d{radius, half_angle}
}

// arc2d_from_radians creates an arc from its radius and full angle in radians.
pub fn arc2d_from_radians(radius f32, angle f32) Arc2d {
	return Arc2d{radius, angle / f32(2)}
}

// arc2d_from_degrees creates an arc from its radius and full angle in degrees.
pub fn arc2d_from_degrees(radius f32, angle f32) Arc2d {
	return Arc2d{radius, to_radians(angle) / f32(2)}
}

// arc2d_from_turns creates an arc from its radius and the fraction of a
// full turn it covers.
pub fn arc2d_from_turns(radius f32, fraction f32) Arc2d {
	return Arc2d{radius, fraction * pi}
}

// angle returns the full angle of the arc.
pub fn (a Arc2d) angle() f32 {
	return a.half_angle * f32(2)
}

// length returns the length of the arc.
pub fn (a Arc2d) length() f32 {
	return a.angle() * a.radius
}

// right_endpoint returns the right endpoint.
pub fn (a Arc2d) right_endpoint() math.Vec2 {
	return math.vec2_from_angle(frac_pi_2 - a.half_angle).mul_scalar(a.radius)
}

// left_endpoint returns the left endpoint.
pub fn (a Arc2d) left_endpoint() math.Vec2 {
	return math.vec2_from_angle(frac_pi_2 + a.half_angle).mul_scalar(a.radius)
}

// endpoints returns the left and right endpoints.
pub fn (a Arc2d) endpoints() [2]math.Vec2 {
	return [a.left_endpoint(), a.right_endpoint()]!
}

// midpoint returns the midpoint of the arc, on +Y.
pub fn (a Arc2d) midpoint() math.Vec2 {
	return math.vec2_y.mul_scalar(a.radius)
}

// half_chord_length returns half the distance between the endpoints.
pub fn (a Arc2d) half_chord_length() f32 {
	return a.radius * ops.sin(a.half_angle)
}

// chord_length returns the distance between the endpoints.
pub fn (a Arc2d) chord_length() f32 {
	return f32(2) * a.half_chord_length()
}

// chord_midpoint returns the midpoint of the chord.
pub fn (a Arc2d) chord_midpoint() math.Vec2 {
	return math.vec2_y.mul_scalar(a.apothem())
}

// apothem returns the signed distance from the centre to the chord
// (negative for a major arc), as Wolfram MathWorld defines it.
pub fn (a Arc2d) apothem() f32 {
	sign := if a.is_minor() { f32(1) } else { f32(-1) }
	return sign * ops.sqrt(ops.squared(a.radius) - ops.squared(a.half_chord_length()))
}

// sagitta returns radius - apothem.
pub fn (a Arc2d) sagitta() f32 {
	return a.radius - a.apothem()
}

// is_minor reports whether the arc covers at most half a circle.
pub fn (a Arc2d) is_minor() bool {
	return a.half_angle <= frac_pi_2
}

// is_major reports whether the arc covers at least half a circle.
pub fn (a Arc2d) is_major() bool {
	return a.half_angle >= frac_pi_2
}

// --- CircularSector --------------------------------------------------------------

// CircularSector is a pie slice of a circle (Bevy's `CircularSector`).
pub struct CircularSector {
pub mut:
	arc Arc2d
}

// circular_sector creates a sector from its radius and half angle (Bevy's
// `CircularSector::new`).
pub fn circular_sector(radius f32, angle f32) CircularSector {
	return CircularSector{arc2d(radius, angle)}
}

// circular_sector_from_radians creates a sector from its full angle in radians.
pub fn circular_sector_from_radians(radius f32, angle f32) CircularSector {
	return CircularSector{arc2d_from_radians(radius, angle)}
}

// circular_sector_from_degrees creates a sector from its full angle in degrees.
pub fn circular_sector_from_degrees(radius f32, angle f32) CircularSector {
	return CircularSector{arc2d_from_degrees(radius, angle)}
}

// circular_sector_from_turns creates a sector from the fraction of a turn.
pub fn circular_sector_from_turns(radius f32, fraction f32) CircularSector {
	return CircularSector{arc2d_from_turns(radius, fraction)}
}

// circular_sector_from_arc is Bevy's `From<Arc2d>`.
pub fn circular_sector_from_arc(arc Arc2d) CircularSector {
	return CircularSector{arc}
}

// half_angle returns the arc's half angle.
pub fn (s CircularSector) half_angle() f32 {
	return s.arc.half_angle
}

// angle returns the arc's full angle.
pub fn (s CircularSector) angle() f32 {
	return s.arc.angle()
}

// radius returns the radius.
pub fn (s CircularSector) radius() f32 {
	return s.arc.radius
}

// arc_length returns the length of the arc.
pub fn (s CircularSector) arc_length() f32 {
	return s.arc.length()
}

// half_chord_length returns half the chord length.
pub fn (s CircularSector) half_chord_length() f32 {
	return s.arc.half_chord_length()
}

// chord_length returns the chord length.
pub fn (s CircularSector) chord_length() f32 {
	return s.arc.chord_length()
}

// chord_midpoint returns the midpoint of the chord.
pub fn (s CircularSector) chord_midpoint() math.Vec2 {
	return s.arc.chord_midpoint()
}

// apothem returns the arc's apothem.
pub fn (s CircularSector) apothem() f32 {
	return s.arc.apothem()
}

// sagitta returns the arc's sagitta.
pub fn (s CircularSector) sagitta() f32 {
	return s.arc.sagitta()
}

// area returns r² * half angle.
pub fn (s CircularSector) area() f32 {
	return ops.squared(s.arc.radius) * s.arc.half_angle
}

// perimeter returns the arc length plus both radii (a full circle has no radii).
pub fn (s CircularSector) perimeter() f32 {
	if s.half_angle() >= pi {
		return s.arc.radius * f32(2) * pi
	}
	return f32(2) * s.radius() + s.arc_length()
}

// --- CircularSegment -------------------------------------------------------------

// CircularSegment is the part of a circle cut off by a chord (Bevy's
// `CircularSegment`).
pub struct CircularSegment {
pub mut:
	arc Arc2d
}

// circular_segment creates a segment from its radius and half angle (Bevy's
// `CircularSegment::new`).
pub fn circular_segment(radius f32, half_angle f32) CircularSegment {
	return CircularSegment{arc2d(radius, half_angle)}
}

// circular_segment_from_radians creates a segment from its full angle in radians.
pub fn circular_segment_from_radians(radius f32, angle f32) CircularSegment {
	return CircularSegment{arc2d_from_radians(radius, angle)}
}

// circular_segment_from_degrees creates a segment from its full angle in degrees.
pub fn circular_segment_from_degrees(radius f32, angle f32) CircularSegment {
	return CircularSegment{arc2d_from_degrees(radius, angle)}
}

// circular_segment_from_turns creates a segment from the fraction of a turn.
pub fn circular_segment_from_turns(radius f32, fraction f32) CircularSegment {
	return CircularSegment{arc2d_from_turns(radius, fraction)}
}

// circular_segment_from_arc is Bevy's `From<Arc2d>`.
pub fn circular_segment_from_arc(arc Arc2d) CircularSegment {
	return CircularSegment{arc}
}

// half_angle returns the arc's half angle.
pub fn (s CircularSegment) half_angle() f32 {
	return s.arc.half_angle
}

// angle returns the arc's full angle.
pub fn (s CircularSegment) angle() f32 {
	return s.arc.angle()
}

// radius returns the radius.
pub fn (s CircularSegment) radius() f32 {
	return s.arc.radius
}

// arc_length returns the length of the arc.
pub fn (s CircularSegment) arc_length() f32 {
	return s.arc.length()
}

// half_chord_length returns half the chord length.
pub fn (s CircularSegment) half_chord_length() f32 {
	return s.arc.half_chord_length()
}

// chord_length returns the chord length.
pub fn (s CircularSegment) chord_length() f32 {
	return s.arc.chord_length()
}

// chord_midpoint returns the midpoint of the chord.
pub fn (s CircularSegment) chord_midpoint() math.Vec2 {
	return s.arc.chord_midpoint()
}

// apothem returns the arc's apothem.
pub fn (s CircularSegment) apothem() f32 {
	return s.arc.apothem()
}

// sagitta returns the arc's sagitta.
pub fn (s CircularSegment) sagitta() f32 {
	return s.arc.sagitta()
}

// area returns ½ r² (θ - sin θ).
pub fn (s CircularSegment) area() f32 {
	return f32(0.5) * ops.squared(s.arc.radius) * (s.arc.angle() - ops.sin(s.arc.angle()))
}

// perimeter returns the chord length plus the arc length.
pub fn (s CircularSegment) perimeter() f32 {
	return s.chord_length() + s.arc_length()
}

// --- Ellipse ---------------------------------------------------------------------

// Ellipse is an ellipse centred on the origin (Bevy's `Ellipse`).
pub struct Ellipse {
pub mut:
	half_size math.Vec2 = math.Vec2{1, 0.5}
}

// ellipse creates an ellipse from its half width and half height.
pub fn ellipse(half_width f32, half_height f32) Ellipse {
	return Ellipse{math.Vec2{half_width, half_height}}
}

// ellipse_from_size creates an ellipse from its full width and height.
pub fn ellipse_from_size(size math.Vec2) Ellipse {
	return Ellipse{math.Vec2{size.x / f32(2), size.y / f32(2)}}
}

// eccentricity returns sqrt(a² - b²) / a.
pub fn (e Ellipse) eccentricity() f32 {
	a := e.semi_major()
	b := e.semi_minor()
	return ops.sqrt(a * a - b * b) / a
}

// focal_length returns sqrt(a² - b²).
pub fn (e Ellipse) focal_length() f32 {
	a := e.semi_major()
	b := e.semi_minor()
	return ops.sqrt(a * a - b * b)
}

// semi_major returns the larger half axis.
pub fn (e Ellipse) semi_major() f32 {
	return e.half_size.max_element()
}

// semi_minor returns the smaller half axis.
pub fn (e Ellipse) semi_minor() f32 {
	return e.half_size.min_element()
}

// area returns π a b.
pub fn (e Ellipse) area() f32 {
	return pi * e.half_size.x * e.half_size.y
}

// (0.5 choose n)² for n = 0..20 (dim2.rs).
const ellipse_binomial_coefficients = [f32(1), 0.25, 0.015625, 0.00390625, 0.0015258789, 0.00074768066,
	0.00042057037, 0.00025963783, 0.00017140154, 0.000119028846, 0.00008599834, 0.00006414339,
	0.000049109784, 0.000038430585, 0.000030636627, 0.000024815668, 0.000020380836, 0.000016942893,
	0.000014236736, 0.000012077564, 0.000010333865]!

// perimeter is Gauss–Kummer's series to 21 terms (a circle and a near-line
// are special-cased, as in Bevy).
pub fn (e Ellipse) perimeter() f32 {
	a := e.semi_major()
	b := e.semi_minor()
	if a / b - f32(1) < f32(1e-5) {
		return pi * (a + b)
	}
	if a / b > f32(1e4) {
		return f32(4) * a
	}
	h := ops.squared((a - b) / (a + b))
	// Rust's `Sum` for f32 folds from -0.0.
	mut sum := f32(-0.0)
	for i in 0 .. 21 {
		sum += ellipse_binomial_coefficients[i] * ops.powf(h, f32(i))
	}
	return pi * (a + b) * sum
}

// --- Annulus ---------------------------------------------------------------------

// Annulus is a ring between two concentric circles (Bevy's `Annulus`).
pub struct Annulus {
pub mut:
	inner_circle Circle = Circle{0.5}
	outer_circle Circle = Circle{1}
}

// annulus creates an annulus from its inner and outer radii.
pub fn annulus(inner_radius f32, outer_radius f32) Annulus {
	return Annulus{Circle{inner_radius}, Circle{outer_radius}}
}

// diameter returns the outer diameter.
pub fn (a Annulus) diameter() f32 {
	return a.outer_circle.diameter()
}

// thickness returns outer radius - inner radius.
pub fn (a Annulus) thickness() f32 {
	return a.outer_circle.radius - a.inner_circle.radius
}

// closest_point returns the point in the annulus closest to `point`.
pub fn (a Annulus) closest_point(point math.Vec2) math.Vec2 {
	distance_squared := point.length_squared()
	if ops.squared(a.inner_circle.radius) <= distance_squared {
		if distance_squared <= ops.squared(a.outer_circle.radius) {
			return point
		}
		dir_to_point := point.div_scalar(ops.sqrt(distance_squared))
		return dir_to_point.mul_scalar(a.outer_circle.radius)
	}
	dir_to_point := point.div_scalar(ops.sqrt(distance_squared))
	return dir_to_point.mul_scalar(a.inner_circle.radius)
}

// area returns π (R² - r²).
pub fn (a Annulus) area() f32 {
	return pi * (ops.squared(a.outer_circle.radius) - ops.squared(a.inner_circle.radius))
}

// perimeter returns 2 π (R + r).
pub fn (a Annulus) perimeter() f32 {
	return f32(2) * pi * (a.outer_circle.radius + a.inner_circle.radius)
}

// --- Rhombus ---------------------------------------------------------------------

// Rhombus is a rhombus centred on the origin with its diagonals on the axes
// (Bevy's `Rhombus`).
pub struct Rhombus {
pub mut:
	half_diagonals math.Vec2 = math.Vec2{0.5, 0.5}
}

// rhombus creates a rhombus from its full diagonals.
pub fn rhombus(horizontal_diagonal f32, vertical_diagonal f32) Rhombus {
	return Rhombus{math.Vec2{horizontal_diagonal / f32(2), vertical_diagonal / f32(2)}}
}

// rhombus_from_side creates a square rhombus with the given side length.
pub fn rhombus_from_side(side f32) Rhombus {
	return Rhombus{math.vec2_splat(side * frac_1_sqrt_2)}
}

// rhombus_from_inradius creates a square rhombus with the given inradius.
pub fn rhombus_from_inradius(inradius f32) Rhombus {
	half_diagonal := inradius * f32(2) / sqrt_2
	return Rhombus{math.Vec2{half_diagonal, half_diagonal}}
}

// side returns the side length.
pub fn (r Rhombus) side() f32 {
	return r.half_diagonals.length()
}

// circumradius returns the larger half diagonal.
pub fn (r Rhombus) circumradius() f32 {
	return fmax(r.half_diagonals.x, r.half_diagonals.y)
}

// inradius returns the radius of the inscribed circle.
pub fn (r Rhombus) inradius() f32 {
	side := r.side()
	if side == 0 {
		return 0
	}
	return (r.half_diagonals.x * r.half_diagonals.y) / side
}

// closest_point returns the point in the rhombus closest to `point`.
pub fn (r Rhombus) closest_point(point math.Vec2) math.Vec2 {
	point_abs := point.abs()
	half_diagonals := r.half_diagonals.abs()
	normal := math.Vec2{half_diagonals.y, half_diagonals.x}
	normal_magnitude_squared := normal.length_squared()
	if normal_magnitude_squared == 0 {
		return math.vec2_zero
	}
	distance_unnormalised := normal.dot(point_abs) - half_diagonals.x * half_diagonals.y
	if distance_unnormalised <= 0 {
		return point
	}
	mut result := point_abs - normal.mul_scalar(distance_unnormalised).div_scalar(normal_magnitude_squared)
	if result.x <= 0 {
		result = math.Vec2{0, half_diagonals.y}
	} else if result.y <= 0 {
		result = math.Vec2{half_diagonals.x, 0}
	}
	return result.copysign(point)
}

// area returns 2 * half_x * half_y.
pub fn (r Rhombus) area() f32 {
	return f32(2) * r.half_diagonals.x * r.half_diagonals.y
}

// perimeter returns 4 * side.
pub fn (r Rhombus) perimeter() f32 {
	return f32(4) * r.side()
}

// --- Plane2d, Line2d -------------------------------------------------------------

// Plane2d is an unbounded plane (a line) through the origin, given by its
// normal (Bevy's `Plane2d`).
pub struct Plane2d {
pub mut:
	normal math.Dir2 = math.dir2_y
}

// plane2d creates a plane from a non-zero, finite normal; panics otherwise,
// as Bevy's `Plane2d::new` does.
pub fn plane2d(normal math.Vec2) Plane2d {
	n := math.dir2(normal) or { panic('normal must be nonzero and finite') }
	return Plane2d{n}
}

// Line2d is an infinite line through the origin (Bevy's `Line2d`).
pub struct Line2d {
pub mut:
	direction math.Dir2
}

// --- Segment2d -------------------------------------------------------------------

// Segment2d is a line segment between two points (Bevy's `Segment2d`).
pub struct Segment2d {
pub mut:
	vertices [2]math.Vec2 = [math.Vec2{-0.5, 0}, math.Vec2{0.5, 0}]!
}

// segment2d creates a segment between two points.
pub fn segment2d(point1 math.Vec2, point2 math.Vec2) Segment2d {
	return Segment2d{[point1, point2]!}
}

// segment2d_from_direction_and_length creates a segment centred on the
// origin along `direction`.
pub fn segment2d_from_direction_and_length(direction math.Dir2, length f32) Segment2d {
	endpoint := direction.Vec2.mul_scalar(f32(0.5) * length)
	return Segment2d{[endpoint.neg(), endpoint]!}
}

// segment2d_from_scaled_direction creates a segment centred on the origin
// whose length and direction are those of `scaled_direction`.
pub fn segment2d_from_scaled_direction(scaled_direction math.Vec2) Segment2d {
	endpoint := scaled_direction.mul_scalar(f32(0.5))
	return Segment2d{[endpoint.neg(), endpoint]!}
}

// segment2d_from_ray_and_length creates a segment from the ray's origin to
// the point `length` along it.
pub fn segment2d_from_ray_and_length(ray Ray2d, length f32) Segment2d {
	return Segment2d{[ray.origin, ray.get_point(length)]!}
}

// point1 returns the first endpoint.
pub fn (s Segment2d) point1() math.Vec2 {
	return s.vertices[0]
}

// point2 returns the second endpoint.
pub fn (s Segment2d) point2() math.Vec2 {
	return s.vertices[1]
}

// center returns the midpoint.
pub fn (s Segment2d) center() math.Vec2 {
	return s.point1().midpoint(s.point2())
}

// length returns the distance between the endpoints.
pub fn (s Segment2d) length() f32 {
	return s.point1().distance(s.point2())
}

// length_squared returns the squared length.
pub fn (s Segment2d) length_squared() f32 {
	return s.point1().distance_squared(s.point2())
}

// direction returns the direction from point1 to point2; panics if the
// segment has zero length.
pub fn (s Segment2d) direction() math.Dir2 {
	return s.try_direction() or {
		panic('Failed to compute the direction of a line segment: ${err}')
	}
}

// try_direction returns the direction from point1 to point2, or an
// `InvalidDirectionError`.
pub fn (s Segment2d) try_direction() !math.Dir2 {
	return math.dir2(s.scaled_direction())
}

// scaled_direction returns point2 - point1.
pub fn (s Segment2d) scaled_direction() math.Vec2 {
	return s.point2() - s.point1()
}

// left_normal returns the unit normal on the left; panics on a zero-length
// segment.
pub fn (s Segment2d) left_normal() math.Dir2 {
	return s.try_left_normal() or {
		panic('Failed to compute the left-hand side normal of a line segment: ${err}')
	}
}

// try_left_normal returns the unit normal on the left, or an error.
pub fn (s Segment2d) try_left_normal() !math.Dir2 {
	return math.dir2(s.scaled_left_normal())
}

// scaled_left_normal returns the direction rotated 90° counter-clockwise.
pub fn (s Segment2d) scaled_left_normal() math.Vec2 {
	d := s.scaled_direction()
	return math.Vec2{-d.y, d.x}
}

// right_normal returns the unit normal on the right; panics on a
// zero-length segment.
pub fn (s Segment2d) right_normal() math.Dir2 {
	return s.try_right_normal() or {
		panic('Failed to compute the right-hand side normal of a line segment: ${err}')
	}
}

// try_right_normal returns the unit normal on the right, or an error.
pub fn (s Segment2d) try_right_normal() !math.Dir2 {
	return math.dir2(s.scaled_right_normal())
}

// scaled_right_normal returns the direction rotated 90° clockwise.
pub fn (s Segment2d) scaled_right_normal() math.Vec2 {
	d := s.scaled_direction()
	return math.Vec2{d.y, -d.x}
}

// transformed applies an isometry to both endpoints.
pub fn (s Segment2d) transformed(isometry math.Isometry2d) Segment2d {
	return segment2d(isometry.transform_point(s.point1()), isometry.transform_point(s.point2()))
}

// translated moves both endpoints by `translation`.
pub fn (s Segment2d) translated(translation math.Vec2) Segment2d {
	return segment2d(s.point1() + translation, s.point2() + translation)
}

// rotated rotates both endpoints around the origin.
pub fn (s Segment2d) rotated(rotation math.Rot2) Segment2d {
	return segment2d(rotation.mul_vec2(s.point1()), rotation.mul_vec2(s.point2()))
}

// rotated_around rotates both endpoints around `point`.
pub fn (s Segment2d) rotated_around(rotation math.Rot2, point math.Vec2) Segment2d {
	offset := s.translated(point.neg())
	rotated := offset.rotated(rotation)
	return rotated.translated(point)
}

// rotated_around_center rotates the segment around its midpoint.
pub fn (s Segment2d) rotated_around_center(rotation math.Rot2) Segment2d {
	return s.rotated_around(rotation, s.center())
}

// centered moves the segment so its midpoint is the origin.
pub fn (s Segment2d) centered() Segment2d {
	center := s.center()
	return s.translated(center.neg())
}

// resized scales the segment about its midpoint to `length`.
pub fn (s Segment2d) resized(length f32) Segment2d {
	offset_from_origin := s.center()
	centered := s.translated(offset_from_origin.neg())
	ratio := length / s.length()
	segment := segment2d(centered.point1().mul_scalar(ratio), centered.point2().mul_scalar(ratio))
	return segment.translated(offset_from_origin)
}

// reverse swaps the endpoints in place.
pub fn (mut s Segment2d) reverse() {
	p := s.vertices[0]
	s.vertices[0] = s.vertices[1]
	s.vertices[1] = p
}

// reversed returns the segment with its endpoints swapped.
pub fn (s Segment2d) reversed() Segment2d {
	mut r := s
	r.reverse()
	return r
}

// closest_point returns the point on the segment closest to `point`.
pub fn (s Segment2d) closest_point(point math.Vec2) math.Vec2 {
	segment_vector := s.vertices[1] - s.vertices[0]
	offset := point - s.vertices[0]
	projection_scaled := segment_vector.dot(offset)
	if projection_scaled <= 0 {
		return s.vertices[0]
	}
	length_squared := segment_vector.length_squared()
	if projection_scaled >= length_squared {
		return s.vertices[1]
	}
	t := projection_scaled / length_squared
	return s.vertices[0] + segment_vector.mul_scalar(t)
}

// --- Polyline2d ------------------------------------------------------------------

// Polyline2d is a series of connected line segments (Bevy's `Polyline2d`).
pub struct Polyline2d {
pub mut:
	vertices []math.Vec2 = [math.Vec2{-0.5, 0}, math.Vec2{0.5, 0}]
}

// polyline2d creates a polyline from its vertices.
pub fn polyline2d(vertices []math.Vec2) Polyline2d {
	return Polyline2d{vertices.clone()}
}

// polyline2d_with_subdivisions creates a straight polyline from `start` to
// `end` with `subdivisions` evenly spaced vertices between them.
pub fn polyline2d_with_subdivisions(start math.Vec2, end math.Vec2, subdivisions int) Polyline2d {
	total_vertices := subdivisions + 2
	mut vertices := []math.Vec2{cap: total_vertices}
	step := (end - start).div_scalar(f32(subdivisions + 1))
	for i in 0 .. total_vertices {
		vertices << start + step.mul_scalar(f32(i))
	}
	return Polyline2d{vertices}
}

// --- Triangle2d ------------------------------------------------------------------

// Triangle2d is a triangle (Bevy's `Triangle2d`).
pub struct Triangle2d {
pub mut:
	vertices [3]math.Vec2 = [math.Vec2{0, 0.5}, math.Vec2{-0.5, -0.5}, math.Vec2{0.5, -0.5}]!
}

// triangle2d creates a triangle from its vertices.
pub fn triangle2d(a math.Vec2, b math.Vec2, c math.Vec2) Triangle2d {
	return Triangle2d{[a, b, c]!}
}

// winding_order returns the winding order, `.invalid` when the vertices
// are (nearly) collinear.
pub fn (t Triangle2d) winding_order() WindingOrder {
	a, b, c := t.vertices[0], t.vertices[1], t.vertices[2]
	area := (b - a).perp_dot(c - a)
	if area > f32_epsilon {
		return .counter_clockwise
	} else if area < -f32_epsilon {
		return .clockwise
	}
	return .invalid
}

// circumcircle returns the circle through the three vertices and its centre.
pub fn (t Triangle2d) circumcircle() (Circle, math.Vec2) {
	a := t.vertices[0]
	b := t.vertices[1] - a
	c := t.vertices[2] - a
	b_length_sq := b.length_squared()
	c_length_sq := c.length_squared()
	inv_d := f32(1) / (f32(2) * (b.x * c.y - b.y * c.x))
	ux := inv_d * (c.y * b_length_sq - b.y * c_length_sq)
	uy := inv_d * (b.x * c_length_sq - c.x * b_length_sq)
	u := math.Vec2{ux, uy}
	center := u + a
	radius := u.length()
	return Circle{radius}, center
}

// is_degenerate reports whether the triangle has (nearly) zero area.
pub fn (t Triangle2d) is_degenerate() bool {
	a, b, c := t.vertices[0], t.vertices[1], t.vertices[2]
	ab := (b - a).extend(0)
	ac := (c - a).extend(0)
	return ab.cross(ac).length() < f32(10e-7)
}

fn (t Triangle2d) side_lengths_squared() (f32, f32) {
	a, b, c := t.vertices[0], t.vertices[1], t.vertices[2]
	s0 := (b - a).length_squared()
	s1 := (c - b).length_squared()
	s2 := (a - c).length_squared()
	sum := s0 + s1 + s2
	max := fmax(fmax(s0, s1), s2)
	return sum, max
}

// is_acute reports whether every angle is below 90°.
pub fn (t Triangle2d) is_acute() bool {
	sum, max := t.side_lengths_squared()
	return sum - max > max
}

// is_obtuse reports whether one angle is above 90°.
pub fn (t Triangle2d) is_obtuse() bool {
	sum, max := t.side_lengths_squared()
	return sum - max < max
}

// reverse swaps the first and last vertices in place, flipping the winding order.
pub fn (mut t Triangle2d) reverse() {
	v := t.vertices[0]
	t.vertices[0] = t.vertices[2]
	t.vertices[2] = v
}

// reversed returns the triangle with its winding order flipped.
pub fn (t Triangle2d) reversed() Triangle2d {
	mut r := t
	r.reverse()
	return r
}

// area returns the triangle's area.
pub fn (t Triangle2d) area() f32 {
	a, b, c := t.vertices[0], t.vertices[1], t.vertices[2]
	return ops.abs(a.x * (b.y - c.y) + b.x * (c.y - a.y) + c.x * (a.y - b.y)) / f32(2)
}

// perimeter returns the sum of the side lengths.
pub fn (t Triangle2d) perimeter() f32 {
	a, b, c := t.vertices[0], t.vertices[1], t.vertices[2]
	ab := a.distance(b)
	bc := b.distance(c)
	ca := c.distance(a)
	return ab + bc + ca
}

// --- Rectangle -------------------------------------------------------------------

// Rectangle is an axis-aligned rectangle centred on the origin (Bevy's `Rectangle`).
pub struct Rectangle {
pub mut:
	half_size math.Vec2 = math.Vec2{0.5, 0.5}
}

// rectangle creates a rectangle from its width and height.
pub fn rectangle(width f32, height f32) Rectangle {
	return rectangle_from_size(math.Vec2{width, height})
}

// rectangle_from_size creates a rectangle from its full size.
pub fn rectangle_from_size(size math.Vec2) Rectangle {
	return Rectangle{math.Vec2{size.x / f32(2), size.y / f32(2)}}
}

// rectangle_from_corners creates a rectangle the size of the box between
// two opposite corners.
pub fn rectangle_from_corners(point1 math.Vec2, point2 math.Vec2) Rectangle {
	return Rectangle{(point2 - point1).abs().div_scalar(f32(2))}
}

// rectangle_from_length creates a square with the given side length.
pub fn rectangle_from_length(length f32) Rectangle {
	return Rectangle{math.vec2_splat(length / f32(2))}
}

// size returns the full size.
pub fn (r Rectangle) size() math.Vec2 {
	return r.half_size.mul_scalar(f32(2))
}

// closest_point returns the point in the rectangle closest to `point`.
pub fn (r Rectangle) closest_point(point math.Vec2) math.Vec2 {
	return point.clamp(r.half_size.neg(), r.half_size)
}

// area returns width * height.
pub fn (r Rectangle) area() f32 {
	return f32(4) * r.half_size.x * r.half_size.y
}

// perimeter returns 2 * (width + height).
pub fn (r Rectangle) perimeter() f32 {
	return f32(4) * (r.half_size.x + r.half_size.y)
}

// --- Polygon, ConvexPolygon ------------------------------------------------------

// Polygon is a polygon with any number of vertices (Bevy's `Polygon`).
pub struct Polygon {
pub mut:
	vertices []math.Vec2
}

// polygon creates a polygon from its vertices.
pub fn polygon(vertices []math.Vec2) Polygon {
	return Polygon{vertices.clone()}
}

// polygon_from_convex is Bevy's `From<ConvexPolygon> for Polygon`.
pub fn polygon_from_convex(p ConvexPolygon) Polygon {
	return Polygon{p.vertices.clone()}
}

// is_simple reports whether the polygon neither self-intersects nor touches
// itself (`is_polygon_simple`).
pub fn (p Polygon) is_simple() bool {
	return is_polygon_simple(p.vertices)
}

// to_convex_polygon is Bevy's `TryFrom<Polygon> for ConvexPolygon`.
pub fn (p Polygon) to_convex_polygon() !ConvexPolygon {
	return convex_polygon(p.vertices)
}

// ConvexPolygon is a polygon whose vertices all turn the same way (Bevy's
// `ConvexPolygon`); build it with `convex_polygon`.
pub struct ConvexPolygon {
	vertices []math.Vec2
}

// ConvexPolygonErrorKind is why vertices do not form a convex polygon.
pub enum ConvexPolygonErrorKind {
	concave
}

// ConvexPolygonError is returned by `convex_polygon` (Bevy's `ConvexPolygonError`).
pub struct ConvexPolygonError {
	Error
pub:
	kind ConvexPolygonErrorKind
}

// msg returns Bevy's message for the error.
pub fn (e ConvexPolygonError) msg() string {
	return match e.kind {
		.concave { 'The created polygon is not convex' }
	}
}

fn (p ConvexPolygon) triangle_winding_order(a_index int, b_index int, c_index int) WindingOrder {
	return triangle2d(p.vertices[a_index], p.vertices[b_index], p.vertices[c_index]).winding_order()
}

// convex_polygon creates a convex polygon, or a `ConvexPolygonError` when
// the vertices do not all turn the same way. Panics on an empty list, as
// Bevy's does.
pub fn convex_polygon(vertices []math.Vec2) !ConvexPolygon {
	p := convex_polygon_unchecked(vertices)
	len := p.vertices.len
	ref_winding_order := p.triangle_winding_order(len - 1, 0, 1)
	for i in 1 .. len {
		winding_order := p.triangle_winding_order(i - 1, i, (i + 1) % len)
		if winding_order != ref_winding_order {
			return ConvexPolygonError{
				kind: .concave
			}
		}
	}
	return p
}

// convex_polygon_unchecked creates a convex polygon without checking the vertices.
pub fn convex_polygon_unchecked(vertices []math.Vec2) ConvexPolygon {
	return ConvexPolygon{vertices.clone()}
}

// vertices returns the polygon's vertices.
pub fn (p ConvexPolygon) vertices() []math.Vec2 {
	return p.vertices
}

// --- RegularPolygon --------------------------------------------------------------

// RegularPolygon is a polygon with equal sides and angles, inscribed in its
// circumcircle (Bevy's `RegularPolygon`).
pub struct RegularPolygon {
pub mut:
	circumcircle Circle = Circle{0.5}
	sides        u32    = 6
}

// regular_polygon creates a regular polygon; panics on a negative radius
// or fewer than 3 sides, as Bevy's does.
pub fn regular_polygon(circumradius f32, sides u32) RegularPolygon {
	if is_sign_negative(circumradius) {
		panic('polygon has a negative radius')
	}
	if sides <= 2 {
		panic('polygon has less than 3 sides')
	}
	return RegularPolygon{Circle{circumradius}, sides}
}

// circumradius returns the radius of the circumcircle.
pub fn (p RegularPolygon) circumradius() f32 {
	return p.circumcircle.radius
}

// inradius returns the radius of the inscribed circle.
pub fn (p RegularPolygon) inradius() f32 {
	return p.circumradius() * ops.cos(pi / f32(p.sides))
}

// side_length returns the length of one side.
pub fn (p RegularPolygon) side_length() f32 {
	return f32(2) * p.circumradius() * ops.sin(pi / f32(p.sides))
}

// internal_angle_degrees returns the angle between adjacent sides in degrees.
pub fn (p RegularPolygon) internal_angle_degrees() f32 {
	return f32(p.sides - 2) / f32(p.sides) * f32(180)
}

// internal_angle_radians returns the angle between adjacent sides in radians.
pub fn (p RegularPolygon) internal_angle_radians() f32 {
	return f32(p.sides - 2) * pi / f32(p.sides)
}

// external_angle_degrees returns 360° / sides.
pub fn (p RegularPolygon) external_angle_degrees() f32 {
	return f32(360) / f32(p.sides)
}

// external_angle_radians returns 2π / sides.
pub fn (p RegularPolygon) external_angle_radians() f32 {
	return f32(2) * pi / f32(p.sides)
}

// vertices returns the vertices counter-clockwise, the first at +Y rotated
// by `rotation` radians.
pub fn (p RegularPolygon) vertices(rotation f32) []math.Vec2 {
	start_angle := rotation + frac_pi_2
	step := tau / f32(p.sides)
	mut out := []math.Vec2{cap: int(p.sides)}
	for i in u32(0) .. p.sides {
		theta := start_angle + f32(i) * step
		sin, cos := ops.sin_cos(theta)
		out << math.Vec2{cos, sin}.mul_scalar(p.circumcircle.radius)
	}
	return out
}

// area returns the polygon's area.
pub fn (p RegularPolygon) area() f32 {
	angle := f32(2) * pi / f32(p.sides)
	return f32(p.sides) * ops.squared(p.circumradius()) * ops.sin(angle) / f32(2)
}

// perimeter returns sides * side_length.
pub fn (p RegularPolygon) perimeter() f32 {
	return f32(p.sides) * p.side_length()
}

// --- Capsule2d -------------------------------------------------------------------

// Capsule2d is a rectangle with semicircles on its top and bottom (Bevy's
// `Capsule2d`).
pub struct Capsule2d {
pub mut:
	radius      f32 = 0.5
	half_length f32 = 0.5
}

// capsule2d creates a capsule from its radius and the length of its
// straight part.
pub fn capsule2d(radius f32, length f32) Capsule2d {
	return Capsule2d{radius, length / f32(2)}
}

// to_inner_rectangle returns the rectangle between the two semicircles.
pub fn (c Capsule2d) to_inner_rectangle() Rectangle {
	return rectangle(c.radius * f32(2), c.half_length * f32(2))
}

// area returns the capsule's area.
pub fn (c Capsule2d) area() f32 {
	return pi * ops.squared(c.radius) + c.to_inner_rectangle().area()
}

// perimeter returns the capsule's perimeter.
pub fn (c Capsule2d) perimeter() f32 {
	return f32(2) * pi * c.radius + f32(4) * c.half_length
}

// --- Ring ------------------------------------------------------------------------

// Ring is a primitive with a hole of the same kind cut out (Bevy's `Ring<P>`).
pub struct Ring[P] {
pub mut:
	outer_shape P
	inner_shape P
}

// ring creates a ring from its outer and inner shapes.
pub fn ring[P](outer_shape P, inner_shape P) Ring[P] {
	return Ring[P]{outer_shape, inner_shape}
}

// ring_from_primitive_and_thickness hollows `primitive` by insetting it by
// `thickness` (Bevy's `Ring::from_primitive_and_thickness`).
pub fn ring_from_primitive_and_thickness[P](primitive P, thickness f32) Ring[P] {
	hollow := primitive.inset(thickness)
	return Ring[P]{primitive, hollow}
}

// area returns the outer area minus the inner area.
pub fn (r Ring[P]) area() f32 {
	return r.outer_shape.area() - r.inner_shape.area()
}

// perimeter returns the outer plus the inner perimeter.
pub fn (r Ring[P]) perimeter() f32 {
	return r.outer_shape.perimeter() + r.inner_shape.perimeter()
}
