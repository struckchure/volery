// Bevy 0.20 crates/bevy_shape/src/dim2.rs tests (`arc_tests` and `tests`),
// with Bevy's names, values and tolerances. `approx`'s defaults are
// f32::EPSILON for both `assert_abs_diff_eq!` and `assert_relative_eq!`.
module shape

import volery.pkg.math
import volery.pkg.math.ops

fn abs_diff_eq(a f32, b f32, eps f32) bool {
	return a == b || ops.abs(a - b) <= eps
}

fn abs_diff_eq2(a math.Vec2, b math.Vec2, eps f32) bool {
	return abs_diff_eq(a.x, b.x, eps) && abs_diff_eq(a.y, b.y, eps)
}

// relative_eq is `approx::relative_eq!` for f32.
fn relative_eq(a f32, b f32, eps f32, max_relative f32) bool {
	if a == b {
		return true
	}
	diff := ops.abs(a - b)
	if diff <= eps {
		return true
	}
	largest := fmax(ops.abs(a), ops.abs(b))
	return diff <= largest * max_relative
}

fn relative_eq2(a math.Vec2, b math.Vec2) bool {
	return relative_eq(a.x, b.x, f32_epsilon, f32_epsilon)
		&& relative_eq(a.y, b.y, f32_epsilon, f32_epsilon)
}

fn v2(x f32, y f32) math.Vec2 {
	return math.vec2(x, y)
}

// --- arc_tests ------------------------------------------------------------------

struct ArcTestCase {
	radius            f32
	half_angle        f32
	angle             f32
	length            f32
	right_endpoint    math.Vec2
	left_endpoint     math.Vec2
	endpoints         [2]math.Vec2
	midpoint          math.Vec2
	half_chord_length f32
	chord_length      f32
	chord_midpoint    math.Vec2
	apothem           f32
	sagitta           f32
	is_minor          bool
	is_major          bool
	sector_area       f32
	sector_perimeter  f32
	segment_area      f32
	segment_perimeter f32
}

const eps = f32_epsilon

fn (t ArcTestCase) check_arc(arc Arc2d) {
	assert abs_diff_eq(t.radius, arc.radius, eps)
	assert abs_diff_eq(t.half_angle, arc.half_angle, eps)
	assert abs_diff_eq(t.angle, arc.angle(), eps)
	assert abs_diff_eq(t.length, arc.length(), eps)
	assert abs_diff_eq2(t.right_endpoint, arc.right_endpoint(), eps)
	assert abs_diff_eq2(t.left_endpoint, arc.left_endpoint(), eps)
	assert abs_diff_eq2(t.endpoints[0], arc.endpoints()[0], eps)
	assert abs_diff_eq2(t.endpoints[1], arc.endpoints()[1], eps)
	assert abs_diff_eq2(t.midpoint, arc.midpoint(), eps)
	assert abs_diff_eq(t.half_chord_length, arc.half_chord_length(), eps)
	assert abs_diff_eq(t.chord_length, arc.chord_length(), 0.00001)
	assert abs_diff_eq2(t.chord_midpoint, arc.chord_midpoint(), eps)
	assert abs_diff_eq(t.apothem, arc.apothem(), eps)
	assert abs_diff_eq(t.sagitta, arc.sagitta(), eps)
	assert t.is_minor == arc.is_minor()
	assert t.is_major == arc.is_major()
}

fn (t ArcTestCase) check_sector(sector CircularSector) {
	assert abs_diff_eq(t.radius, sector.radius(), eps)
	assert abs_diff_eq(t.half_angle, sector.half_angle(), eps)
	assert abs_diff_eq(t.angle, sector.angle(), eps)
	assert abs_diff_eq(t.half_chord_length, sector.half_chord_length(), eps)
	assert abs_diff_eq(t.chord_length, sector.chord_length(), 0.00001)
	assert abs_diff_eq2(t.chord_midpoint, sector.chord_midpoint(), eps)
	assert abs_diff_eq(t.apothem, sector.apothem(), eps)
	assert abs_diff_eq(t.sagitta, sector.sagitta(), eps)
	assert abs_diff_eq(t.sector_area, sector.area(), eps)
	assert abs_diff_eq(t.sector_perimeter, sector.perimeter(), eps)
}

fn (t ArcTestCase) check_segment(segment CircularSegment) {
	assert abs_diff_eq(t.radius, segment.radius(), eps)
	assert abs_diff_eq(t.half_angle, segment.half_angle(), eps)
	assert abs_diff_eq(t.angle, segment.angle(), eps)
	assert abs_diff_eq(t.half_chord_length, segment.half_chord_length(), eps)
	assert abs_diff_eq(t.chord_length, segment.chord_length(), 0.00001)
	assert abs_diff_eq2(t.chord_midpoint, segment.chord_midpoint(), eps)
	assert abs_diff_eq(t.apothem, segment.apothem(), eps)
	assert abs_diff_eq(t.sagitta, segment.sagitta(), eps)
	assert abs_diff_eq(t.segment_area, segment.area(), eps)
	assert abs_diff_eq(t.segment_perimeter, segment.perimeter(), eps)
}

const frac_pi_4 = f32(0.785398163397448309615660845819875721)

// dim2.rs:649
fn test_zero_angle() {
	t := ArcTestCase{
		radius:            1.0
		half_angle:        0.0
		angle:             0.0
		length:            0.0
		left_endpoint:     math.vec2_y
		right_endpoint:    math.vec2_y
		endpoints:         [math.vec2_y, math.vec2_y]!
		midpoint:          math.vec2_y
		half_chord_length: 0.0
		chord_length:      0.0
		chord_midpoint:    math.vec2_y
		apothem:           1.0
		sagitta:           0.0
		is_minor:          true
		is_major:          false
		sector_area:       0.0
		sector_perimeter:  2.0
		segment_area:      0.0
		segment_perimeter: 0.0
	}
	t.check_arc(arc2d(1.0, 0.0))
	t.check_sector(circular_sector(1.0, 0.0))
	t.check_segment(circular_segment(1.0, 0.0))
}

// dim2.rs:678
fn test_zero_radius() {
	t := ArcTestCase{
		radius:            0.0
		half_angle:        frac_pi_4
		angle:             frac_pi_2
		length:            0.0
		left_endpoint:     math.vec2_zero
		right_endpoint:    math.vec2_zero
		endpoints:         [math.vec2_zero, math.vec2_zero]!
		midpoint:          math.vec2_zero
		half_chord_length: 0.0
		chord_length:      0.0
		chord_midpoint:    math.vec2_zero
		apothem:           0.0
		sagitta:           0.0
		is_minor:          true
		is_major:          false
		sector_area:       0.0
		sector_perimeter:  0.0
		segment_area:      0.0
		segment_perimeter: 0.0
	}
	t.check_arc(arc2d(0.0, frac_pi_4))
	t.check_sector(circular_sector(0.0, frac_pi_4))
	t.check_segment(circular_segment(0.0, frac_pi_4))
}

// dim2.rs:707
fn test_quarter_circle() {
	sqrt_half := ops.sqrt(0.5)
	t := ArcTestCase{
		radius:            1.0
		half_angle:        frac_pi_4
		angle:             frac_pi_2
		length:            frac_pi_2
		left_endpoint:     v2(-sqrt_half, sqrt_half)
		right_endpoint:    math.vec2_splat(sqrt_half)
		endpoints:         [v2(-sqrt_half, sqrt_half), math.vec2_splat(sqrt_half)]!
		midpoint:          math.vec2_y
		half_chord_length: sqrt_half
		chord_length:      ops.sqrt(2.0)
		chord_midpoint:    v2(0.0, sqrt_half)
		apothem:           sqrt_half
		sagitta:           1.0 - sqrt_half
		is_minor:          true
		is_major:          false
		sector_area:       frac_pi_4
		sector_perimeter:  frac_pi_2 + 2.0
		segment_area:      frac_pi_4 - 0.5
		segment_perimeter: frac_pi_2 + sqrt_2
	}
	t.check_arc(arc2d_from_turns(1.0, 0.25))
	t.check_sector(circular_sector_from_turns(1.0, 0.25))
	t.check_segment(circular_segment_from_turns(1.0, 0.25))
}

// dim2.rs:737
fn test_half_circle() {
	t := ArcTestCase{
		radius:            1.0
		half_angle:        frac_pi_2
		angle:             pi
		length:            pi
		left_endpoint:     math.vec2_neg_x
		right_endpoint:    math.vec2_x
		endpoints:         [math.vec2_neg_x, math.vec2_x]!
		midpoint:          math.vec2_y
		half_chord_length: 1.0
		chord_length:      2.0
		chord_midpoint:    math.vec2_zero
		apothem:           0.0
		sagitta:           1.0
		is_minor:          true
		is_major:          true
		sector_area:       frac_pi_2
		sector_perimeter:  pi + 2.0
		segment_area:      frac_pi_2
		segment_perimeter: pi + 2.0
	}
	t.check_arc(arc2d_from_radians(1.0, pi))
	t.check_sector(circular_sector_from_radians(1.0, pi))
	t.check_segment(circular_segment_from_radians(1.0, pi))
}

// dim2.rs:766
fn test_full_circle() {
	t := ArcTestCase{
		radius:            1.0
		half_angle:        pi
		angle:             2.0 * pi
		length:            2.0 * pi
		left_endpoint:     math.vec2_neg_y
		right_endpoint:    math.vec2_neg_y
		endpoints:         [math.vec2_neg_y, math.vec2_neg_y]!
		midpoint:          math.vec2_y
		half_chord_length: 0.0
		chord_length:      0.0
		chord_midpoint:    math.vec2_neg_y
		apothem:           -1.0
		sagitta:           2.0
		is_minor:          false
		is_major:          true
		sector_area:       pi
		sector_perimeter:  2.0 * pi
		segment_area:      pi
		segment_perimeter: 2.0 * pi
	}
	t.check_arc(arc2d_from_degrees(1.0, 360.0))
	t.check_sector(circular_sector_from_degrees(1.0, 360.0))
	t.check_segment(circular_segment_from_degrees(1.0, 360.0))
}

// --- tests ----------------------------------------------------------------------

// dim2.rs:2327
fn test_rectangle_closest_point() {
	r := rectangle(2.0, 2.0)
	assert r.closest_point(math.vec2_x.mul_scalar(10.0)) == math.vec2_x
	assert r.closest_point(math.vec2_neg_one.mul_scalar(10.0)) == math.vec2_neg_one
	assert r.closest_point(v2(0.25, 0.1)) == v2(0.25, 0.1)
}

// dim2.rs:2338
fn test_circle_closest_point() {
	c := Circle{
		radius: 1.0
	}
	assert c.closest_point(math.vec2_x.mul_scalar(10.0)) == math.vec2_x
	assert c.closest_point(math.vec2_neg_one.mul_scalar(10.0)) == math.vec2_neg_one.normalize()
	assert c.closest_point(v2(0.25, 0.1)) == v2(0.25, 0.1)
}

// dim2.rs:2352
fn test_annulus_closest_point() {
	a := annulus(1.5, 2.0)
	assert a.closest_point(math.vec2_x.mul_scalar(10.0)) == math.vec2_x.mul_scalar(2.0)
	assert a.closest_point(math.vec2_neg_one) == math.vec2_neg_one.normalize().mul_scalar(1.5)
	assert a.closest_point(v2(1.55, 0.85)) == v2(1.55, 0.85)
}

// dim2.rs:2366
fn test_rhombus_closest_point() {
	r := rhombus(2.0, 1.0)
	assert r.closest_point(math.vec2_x.mul_scalar(10.0)) == math.vec2_x
	assert r.closest_point(math.vec2_neg_one.mul_scalar(0.2)) == math.vec2_neg_one.mul_scalar(0.2)
	assert r.closest_point(v2(-0.55, 0.35)) == v2(-0.5, 0.25)

	z := rhombus(0.0, 0.0)
	assert z.closest_point(math.vec2_x.mul_scalar(10.0)) == math.vec2_zero
	assert z.closest_point(math.vec2_neg_one.mul_scalar(0.2)) == math.vec2_zero
	assert z.closest_point(v2(-0.55, 0.35)) == math.vec2_zero
}

// dim2.rs:2385
fn test_segment_closest_point() {
	assert segment2d(v2(0.0, 0.0), v2(3.0, 0.0)).closest_point(v2(1.0, 6.0)) == v2(1.0, 0.0)

	segments := [segment2d(v2(0.0, 0.0), v2(0.0, 0.0)), segment2d(v2(0.0, 0.0), v2(1.0, 0.0)),
		segment2d(v2(1.0, 0.0), v2(0.0, 1.0)), segment2d(v2(1.0, 0.0), v2(1.0, 5.0 * f32_epsilon))]
	points := [v2(0.0, 0.0), v2(1.0, 0.0), v2(-1.0, 1.0), v2(1.0, 1.0), v2(-1.0, 0.0), v2(5.0, -1.0),
		v2(1.0, f32_epsilon)]
	for point in points {
		for segment in segments {
			closest := segment.closest_point(point)
			assert point.distance_squared(closest) <= point.distance_squared(segment.point1()), 'Closest point must always be at least as close as either vertex.'
			assert point.distance_squared(closest) <= point.distance_squared(segment.point2()), 'Closest point must always be at least as close as either vertex.'
			assert point.distance_squared(closest) <= point.distance_squared(segment.center()), 'Closest point must always be at least as close as the center.'
			closest_to_closest := segment.closest_point(closest)
			// Closest point must already be on the segment
			assert relative_eq2(closest_to_closest, closest)
		}
	}
}

// dim2.rs:2431
fn test_circle_math() {
	c := Circle{
		radius: 3.0
	}
	assert c.diameter() == 6.0, 'incorrect diameter'
	assert c.area() == 28.274334, 'incorrect area'
	assert c.perimeter() == 18.849556, 'incorrect perimeter'
}

// dim2.rs:2439
fn test_capsule_math() {
	c := capsule2d(2.0, 9.0)
	assert c.to_inner_rectangle() == rectangle(4.0, 9.0), "rectangle wasn't created correctly from a capsule"
	assert c.area() == 48.566371, 'incorrect area'
	assert c.perimeter() == 30.566371, 'incorrect perimeter'
}

// dim2.rs:2451
fn test_annulus_math() {
	a := annulus(2.5, 3.5)
	assert a.diameter() == 7.0, 'incorrect diameter'
	assert a.thickness() == 1.0, 'incorrect thickness'
	assert a.area() == 18.849556, 'incorrect area'
	assert a.perimeter() == 37.699112, 'incorrect perimeter'
}

// dim2.rs:2460
fn test_rhombus_math() {
	r := rhombus(3.0, 4.0)
	assert r.area() == 6.0, 'incorrect area'
	assert r.perimeter() == 10.0, 'incorrect perimeter'
	assert r.side() == 2.5, 'incorrect side'
	assert r.inradius() == 1.2, 'incorrect inradius'
	assert r.circumradius() == 2.0, 'incorrect circumradius'
	z := rhombus(0.0, 0.0)
	assert z.area() == 0.0, 'incorrect area'
	assert z.perimeter() == 0.0, 'incorrect perimeter'
	assert z.side() == 0.0, 'incorrect side'
	assert z.inradius() == 0.0, 'incorrect inradius'
	assert z.circumradius() == 0.0, 'incorrect circumradius'
	s := rhombus_from_side(sqrt_2)
	assert abs_diff_eq2(s.half_diagonals, v2(1.0, 1.0), eps)
	assert abs_diff_eq2(s.half_diagonals, rhombus_from_inradius(frac_1_sqrt_2).half_diagonals,
		eps)
}

// dim2.rs:2482
fn test_ellipse_math() {
	el := ellipse(3.0, 1.0)
	assert el.area() == 9.424778, 'incorrect area'
	assert el.eccentricity() == 0.94280905, 'incorrect eccentricity'
	line := ellipse(1.0, 0.0)
	assert line.eccentricity() == 1.0, 'incorrect line eccentricity'
	c := ellipse(2.0, 2.0)
	assert c.eccentricity() == 0.0, 'incorrect circle eccentricity'
}

// dim2.rs:2496
fn test_ellipse_perimeter() {
	c := ellipse(1.0, 1.0)
	assert relative_eq(c.perimeter(), 6.2831855, eps, eps)
	line := ellipse(75_000.0, 0.5)
	assert relative_eq(line.perimeter(), 300_000.0, eps, eps)
	el := ellipse(0.5, 2.0)
	assert relative_eq(el.perimeter(), 8.578423, eps, eps)
	el2 := ellipse(5.0, 3.0)
	assert relative_eq(el2.perimeter(), 25.526999, eps, eps)
}

// dim2.rs:2511
fn test_triangle_math() {
	t := triangle2d(v2(-2.0, -1.0), v2(1.0, 4.0), v2(7.0, 0.0))
	assert t.area() == 21.0, 'incorrect area'
	assert t.perimeter() == 22.097439, 'incorrect perimeter'

	degenerate := triangle2d(v2(-1.0, 0.0), v2(0.0, 0.0), v2(1.0, 0.0))
	assert degenerate.is_degenerate()

	acute := triangle2d(v2(-1.0, 0.0), v2(1.0, 0.0), v2(0.0, 5.0))
	obtuse := triangle2d(v2(-1.0, 0.0), v2(1.0, 0.0), v2(0.0, 0.5))
	assert acute.is_acute()
	assert !acute.is_obtuse()
	assert !obtuse.is_acute()
	assert obtuse.is_obtuse()
}

// dim2.rs:2536
fn test_triangle_winding_order() {
	mut cw := triangle2d(v2(0.0, 2.0), v2(-0.5, -1.2), v2(-1.0, -1.0))
	assert cw.winding_order() == .clockwise

	ccw := triangle2d(v2(-1.0, -1.0), v2(-0.5, -1.2), v2(0.0, 2.0))
	assert ccw.winding_order() == .counter_clockwise

	// The clockwise triangle should be the same as the counterclockwise
	// triangle when reversed
	cw.reverse()
	assert cw == ccw

	invalid := triangle2d(v2(0.0, 2.0), v2(0.0, -1.0), v2(0.0, -1.2))
	assert invalid.winding_order() == .invalid
}

// dim2.rs:2565
fn test_rectangle_math() {
	r := rectangle(3.0, 7.0)
	assert r == rectangle_from_corners(v2(-1.5, -3.5), v2(1.5, 3.5))
	assert r.area() == 21.0, 'incorrect area'
	assert r.perimeter() == 20.0, 'incorrect perimeter'
}

// dim2.rs:2576
fn test_regular_polygon_math() {
	p := regular_polygon(3.0, 6)
	assert p.inradius() == 2.598076, 'incorrect inradius'
	assert p.side_length() == 3.0, 'incorrect side length'
	assert relative_eq(p.area(), 23.38268, 0.00001, eps)
	assert p.perimeter() == 18.0, 'incorrect perimeter'
	assert p.internal_angle_degrees() == 120.0, 'incorrect internal angle'
	assert p.internal_angle_radians() == to_radians(120), 'incorrect internal angle'
	assert p.external_angle_degrees() == 60.0, 'incorrect external angle'
	assert p.external_angle_radians() == to_radians(60), 'incorrect external angle'
}

// dim2.rs:2605
fn test_triangle_circumcenter() {
	t := triangle2d(v2(10.0, 2.0), v2(-5.0, -3.0), v2(2.0, -1.0))
	c, circumcenter := t.circumcircle()
	// Calculated with external calculator
	assert c.radius == 98.34887
	assert circumcenter == v2(-28.5, 92.5)
}

// dim2.rs:2619
fn test_regular_polygon_vertices() {
	p := regular_polygon(1.0, 4)
	// Regular polygons have a vertex at the top by default
	vertices := p.vertices(0.0)
	assert (vertices[0] - math.vec2_y).length() < 1e-7
	// Rotate by 45 degrees, forming an axis-aligned square
	rotated := p.vertices(frac_pi_4)
	// Distance from the origin to the middle of a side, derived using Pythagorean theorem
	side_distance := frac_1_sqrt_2
	assert (rotated[0] - v2(-side_distance, side_distance)).length() < 1e-7
}

// --- our own -----------------------------------------------------------------------

// Field defaults are Bevy's `Default` impls.
fn test_defaults_match_bevy() {
	assert Circle{}.radius == 0.5
	assert Arc2d{}.radius == 0.5 && Arc2d{}.half_angle == f32(2) * frac_pi_3
	assert CircularSector{}.arc == Arc2d{}
	assert CircularSegment{}.arc == Arc2d{}
	assert Ellipse{}.half_size == v2(1.0, 0.5)
	assert Annulus{}.inner_circle.radius == 0.5 && Annulus{}.outer_circle.radius == 1.0
	assert Rhombus{}.half_diagonals == math.vec2_splat(0.5)
	assert Plane2d{}.normal == math.dir2_y
	assert Segment2d{}.vertices == [v2(-0.5, 0.0), v2(0.5, 0.0)]!
	assert Polyline2d{}.vertices == [v2(-0.5, 0.0), v2(0.5, 0.0)]
	assert Triangle2d{}.vertices == [v2(0.0, 0.5), v2(-0.5, -0.5), v2(0.5, -0.5)]!
	assert Rectangle{}.half_size == math.vec2_splat(0.5)
	assert RegularPolygon{}.circumcircle.radius == 0.5 && RegularPolygon{}.sides == 6
	assert Capsule2d{}.radius == 0.5 && Capsule2d{}.half_length == 0.5
}

fn test_segment_construction_and_transforms() {
	s := segment2d_from_direction_and_length(math.dir2_x, 4.0)
	assert s.vertices == [v2(-2.0, 0.0), v2(2.0, 0.0)]!
	assert segment2d_from_scaled_direction(v2(0.0, 2.0)).vertices == [v2(0.0, -1.0), v2(0.0, 1.0)]!
	assert s.direction() == math.dir2_x
	assert s.left_normal() == math.dir2_y
	assert s.right_normal() == math.dir2_neg_y
	assert s.length() == 4.0 && s.length_squared() == 16.0
	if _ := segment2d(v2(1.0, 1.0), v2(1.0, 1.0)).try_direction() {
		assert false, 'a zero-length segment has no direction'
	}
	r := ray2d(v2(1.0, 1.0), math.dir2_y)
	assert segment2d_from_ray_and_length(r, 3.0).vertices == [v2(1.0, 1.0), v2(1.0, 4.0)]!
	assert s.translated(v2(1.0, 1.0)).vertices == [v2(-1.0, 1.0), v2(3.0, 1.0)]!
	assert s.reversed().vertices == [v2(2.0, 0.0), v2(-2.0, 0.0)]!
	assert segment2d(v2(1.0, 1.0), v2(3.0, 1.0)).centered().vertices == [
		v2(-1.0, 0.0),
		v2(1.0, 0.0),
	]!
	assert segment2d(v2(1.0, 1.0), v2(3.0, 1.0)).resized(4.0).vertices == [
		v2(0.0, 1.0),
		v2(4.0, 1.0),
	]!
	quarter := math.rot2_radians(frac_pi_2)
	rot := s.rotated(quarter)
	assert abs_diff_eq2(rot.point1(), v2(0.0, -2.0), 1e-6)
	assert abs_diff_eq2(rot.point2(), v2(0.0, 2.0), 1e-6)
	iso := math.isometry2d_from_translation(v2(1.0, 0.0))
	assert s.transformed(iso).vertices == [v2(-1.0, 0.0), v2(3.0, 0.0)]!
}

fn test_polyline_with_subdivisions() {
	p := polyline2d_with_subdivisions(v2(0.0, 0.0), v2(3.0, 0.0), 2)
	assert p.vertices == [v2(0.0, 0.0), v2(1.0, 0.0), v2(2.0, 0.0), v2(3.0, 0.0)]
}

fn test_convex_polygon() {
	square := [v2(0.0, 0.0), v2(1.0, 0.0), v2(1.0, 1.0), v2(0.0, 1.0)]
	cp := convex_polygon(square)!
	assert cp.vertices() == square
	assert polygon_from_convex(cp).vertices == square
	concave := [v2(0.0, 0.0), v2(2.0, 0.0), v2(1.0, 0.5), v2(2.0, 2.0), v2(0.0, 2.0)]
	if _ := convex_polygon(concave) {
		assert false, 'a concave polygon must be rejected'
	} else {
		assert err is ConvexPolygonError
		assert err.msg() == 'The created polygon is not convex'
	}
	if _ := polygon(concave).to_convex_polygon() {
		assert false
	}
	assert polygon(square).is_simple()
}

// Every 2D primitive with measurements satisfies Measured2d.
fn test_measured2d_interface() {
	shapes := [Measured2d(Circle{}), CircularSector{}, CircularSegment{}, Ellipse{}, Annulus{},
		Rhombus{}, Triangle2d{}, Rectangle{}, RegularPolygon{}, Capsule2d{}]
	for s in shapes {
		assert s.area() > 0 && s.perimeter() > 0
	}
}
