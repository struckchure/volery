// Bevy's cubic spline tests (.ref/bevy/crates/bevy_curve/src/cubic_splines/
// mod.rs, `mod tests`), plus tests of our own for the generators, errors and
// point types Bevy does not test. External, so it calls the splines as users
// do; see curve/README.md (T11a) for the V bug its point helpers avoid.
module main

import volery.pkg.curve
import volery.pkg.math
import volery.pkg.math.ops

// How close two floats can be and still be considered equal (mod.rs:1664).
const float_eq = f32(1e-5)

fn cubed(x f32) f32 {
	return x * x * x
}

// cubic_manual is Bevy's hand-written cubic Bézier (mod.rs:1684), with its
// operation order.
fn cubic_manual(t f32, p [4]math.Vec2) math.Vec2 {
	u := f32(1) - t
	return p[0].mul_scalar(cubed(u)) + p[1].mul_scalar(3).mul_scalar(t).mul_scalar(u * u) +
		p[2].mul_scalar(3).mul_scalar(t * t).mul_scalar(f32(1) - t) + p[3].mul_scalar(cubed(t))
}

fn v2(x f32, y f32) math.Vec2 {
	return math.vec2(x, y)
}

// quad2 and quad3 build a Bézier's four points. They are not generic: a
// generic helper's result passed into a spline constructor gives V a second
// C name for the spline type (pinned; curve/README.md, T11a).
fn quad2(a math.Vec2, b math.Vec2, c math.Vec2, d math.Vec2) [4]math.Vec2 {
	mut out := [4]math.Vec2{}
	out[0] = a
	out[1] = b
	out[2] = c
	out[3] = d
	return out
}

fn quad3(a math.Vec3, b math.Vec3, c math.Vec3, d math.Vec3) [4]math.Vec3 {
	mut out := [4]math.Vec3{}
	out[0] = a
	out[1] = b
	out[2] = c
	out[3] = d
	return out
}

// mod.rs:1668: sweep the whole Bézier and check each position by hand.
// Helpers are generic: spelling `curve.CubicSegment[math.Vec2]` in a non-generic
// signature or type expression gives V a second C name for the type (see
// curve/README.md, T11a).
fn segment_velocity_f32(seg curve.CubicSegment[f32], t f32) f32 {
	return seg.velocity(t)
}

fn curve_position_f32(c curve.CubicCurve[f32], t f32) f32 {
	return c.position(t)
}

fn test_cubic() {
	n_samples := 1000
	points := quad2(v2(-1, -20), v2(3, 2), v2(5, 3), v2(9, 8))
	bezier := curve.cubic_bezier([points]).to_curve()!
	for i in 0 .. n_samples + 1 {
		t := f32(i) / f32(n_samples)
		assert bezier.position(t).distance(cubic_manual(t, points)) <= float_eq
	}
}

// mod.rs:1694: a symmetric ease-in-out-like curve.
fn test_easing_simple() {
	bezier := curve.cubic_segment_new_bezier_easing(v2(1, 0), v2(0, 1))
	assert bezier.ease(0.0) == 0.0
	assert bezier.ease(0.2) < 0.2
	assert bezier.ease(0.5) == 0.5
	assert bezier.ease(0.8) > 0.8
	assert bezier.ease(1.0) == 1.0
}

// mod.rs:1707: an upside-down U that goes above 1.
fn test_easing_overshoot() {
	bezier := curve.cubic_segment_new_bezier_easing(v2(0, 2), v2(1, 2))
	assert bezier.ease(0.0) == 0.0
	assert bezier.ease(0.5) > 1.5
	assert bezier.ease(1.0) == 1.0
}

// mod.rs:1718: a U that goes below 0.
fn test_easing_undershoot() {
	bezier := curve.cubic_segment_new_bezier_easing(v2(0, -2), v2(1, -2))
	assert bezier.ease(0.0) == 0.0
	assert bezier.ease(0.5) < -0.5
	assert bezier.ease(1.0) == 1.0
}

// mod.rs:1728: a cardinal spline passes through its control points with the
// expected tangents.
fn test_cardinal_control_pts() {
	tension := f32(0.2)
	p0, p1, p2, p3 := v2(-1, -2), v2(0, 1), v2(1, 2), v2(-2, 1)
	spline_curve := curve.cubic_cardinal_spline(tension, [p0, p1, p2, p3]).to_curve()!

	// Positions at segment endpoints.
	assert spline_curve.position(0).abs_diff_eq(p0, float_eq)
	assert spline_curve.position(1).abs_diff_eq(p1, float_eq)
	assert spline_curve.position(2).abs_diff_eq(p2, float_eq)
	assert spline_curve.position(3).abs_diff_eq(p3, float_eq)

	// Tangents at segment endpoints.
	assert spline_curve.velocity(0).abs_diff_eq((p1 - p0).mul_scalar(tension).mul_scalar(2), float_eq)
	assert spline_curve.velocity(1).abs_diff_eq((p2 - p0).mul_scalar(tension), float_eq)
	assert spline_curve.velocity(2).abs_diff_eq((p3 - p1).mul_scalar(tension), float_eq)
	assert spline_curve.velocity(3).abs_diff_eq((p3 - p2).mul_scalar(tension).mul_scalar(2), float_eq)
}

fn compare_vectors(cubic_curve []math.Vec2, rational_curve []math.Vec2, name string) {
	epsilon := f32(0.00001)
	assert cubic_curve.len == rational_curve.len, '${name} vector lengths mismatch'
	for i, a in cubic_curve {
		b := rational_curve[i]
		assert a.distance(b) < epsilon, 'Mismatch at ${name} value ${i}. curve.CubicCurve: ${a} Converted RationalCurve: ${b}'
	}
}

// mod.rs:1761: a cubic curve converted to a rational one gives the same
// positions, velocities and accelerations.
fn test_cubic_to_rational() {
	points := [v2(0, 0), v2(1, 1), v2(1, 1), v2(2, -1), v2(3, 1), v2(0, 0)]
	b_spline := curve.cubic_b_spline(points).to_curve()!
	rational_b_spline := b_spline.to_rational_curve()

	compare_vectors(b_spline.iter_positions(10), rational_b_spline.iter_positions(10), 'position')
	compare_vectors(b_spline.iter_velocities(10), rational_b_spline.iter_velocities(10),
		'velocity')
	compare_vectors(b_spline.iter_accelerations(10), rational_b_spline.iter_accelerations(10),
		'acceleration')
}

// mod.rs:1807: a NURBS curve approximates a quarter of the unit circle.
fn test_nurbs_circular_arc() {
	epsilon := f32(0.0000001)
	alpha := f32(1.57079632679489661923132169163975144) // FRAC_PI_2
	leg := f32(2) * ops.sin(alpha / 2) / (f32(1) + f32(2) * ops.cos(alpha / 2))
	weight := (f32(1) + f32(2) * ops.cos(alpha / 2)) / 3
	points := [v2(1, 0), v2(1, leg), v2(leg, 1), v2(0, 1)]
	weights := [f32(1), weight, weight, 1]
	knots := [f32(0), 0, 0, 0, 1, 1, 1, 1]
	spline := curve.cubic_nurbs(points, weights: weights, knots: knots)!
	spline_curve := spline.to_curve()!
	for i, point in spline_curve.iter_positions(10) {
		assert ops.abs(point.length() - 1) < epsilon, 'Point ${i} is not on the unit circle: ${point} has length ${point.length()}'
	}
}

// --- our own -------------------------------------------------------------------------

fn check_insufficient(err IError, expected int, given int) {
	e := err as curve.InsufficientDataError
	assert e.expected == expected && e.given == given
	assert e.msg() == 'Not enough data to build curve: needed at least ${expected} control points but was only given ${given}'
}

fn check_nurbs_error(err IError, kind curve.CubicNurbsErrorKind, msg string) {
	e := err as curve.CubicNurbsError
	assert e.kind == kind
	assert e.msg() == msg
}

fn test_generator_errors() {
	mut no_sets := [quad2(v2(0, 0), v2(0, 0), v2(0, 0), v2(0, 0))]
	no_sets.clear()
	empty_bezier := curve.cubic_bezier(no_sets)
	if _ := empty_bezier.to_curve() {
		assert false
	} else {
		assert err is curve.CubicBezierError
		assert err.msg() == 'Unable to generate cubic curve: at least one set of control points is required'
	}
	one := [v2(1, 1)]
	if _ := curve.cubic_hermite(one, one).to_curve() {
		assert false
	} else {
		check_insufficient(err, 2, 1)
	}
	if _ := curve.cubic_cardinal_spline(0.5, one).to_curve() {
		assert false
	} else {
		check_insufficient(err, 2, 1)
	}
	if _ := curve.cubic_cardinal_spline(0.5, one).to_curve_cyclic() {
		assert false
	} else {
		check_insufficient(err, 2, 1)
	}
	if _ := curve.linear_spline(one).to_curve() {
		assert false
	} else {
		check_insufficient(err, 2, 1)
	}
	if _ := curve.linear_spline([]math.Vec2{}).to_curve_cyclic() {
		assert false
	} else {
		check_insufficient(err, 2, 0)
	}
	if _ := curve.cubic_hermite([]math.Vec2{}, []math.Vec2{}).to_curve_cyclic() {
		assert false
	} else {
		check_insufficient(err, 2, 0)
	}
	if _ := curve.cubic_b_spline([v2(0, 0), v2(1, 1), v2(2, 2)]).to_curve() {
		assert false
	} else {
		check_insufficient(err, 4, 3)
	}
	// Bevy reports `expected: 2` for an empty cyclic B-spline.
	if _ := curve.cubic_b_spline([]math.Vec2{}).to_curve_cyclic() {
		assert false
	} else {
		check_insufficient(err, 2, 0)
	}
}

fn test_nurbs_errors_and_knots() {
	pts := [v2(0, 0), v2(1, 0), v2(1, 1), v2(0, 1)]
	if _ := curve.cubic_nurbs(pts[..3]) {
		assert false
	} else {
		check_nurbs_error(err, .not_enough_control_points, 'Not enough control points, at least 4 are required, 3 were provided')
	}
	if _ := curve.cubic_nurbs(pts, knots: [f32(0), 1, 2]) {
		assert false
	} else {
		check_nurbs_error(err, .knots_number_mismatch, 'Wrong number of knots: expected 8, provided 3')
	}
	if _ := curve.cubic_nurbs(pts, knots: [f32(0), 1, 2, 3, 4, 5, 7, 6]) {
		assert false
	} else {
		check_nurbs_error(err, .descending_knots, 'Invalid knots: contains descending knot pair')
	}
	if _ := curve.cubic_nurbs(pts, knots: [f32(2), 2, 2, 2, 2, 2, 2, 2]) {
		assert false
	} else {
		check_nurbs_error(err, .constant_knots, 'Invalid knots: all knots are equal')
	}
	if _ := curve.cubic_nurbs(pts, weights: [f32(1), 1]) {
		assert false
	} else {
		check_nurbs_error(err, .weights_number_mismatch, 'Incorrect number of weights: expected 4, provided 2')
	}

	assert curve.cubic_nurbs_uniform_knots(3) == none
	assert curve.cubic_nurbs_uniform_knots(4)? == [f32(0), 1, 2, 3, 4, 5, 6, 7]
	assert curve.cubic_nurbs_open_uniform_knots(3) == none
	assert curve.cubic_nurbs_open_uniform_knots(4)? == [f32(0), 0, 0, 0, 1, 1, 1, 1]
	assert curve.cubic_nurbs_open_uniform_knots(6)? == [f32(0), 0, 0, 0, 1, 2, 3, 3, 3, 3]

	// Defaults: weights 1, open uniform knots rescaled to [0, n - 3]; the
	// control points are stored multiplied by their weights.
	n := curve.cubic_nurbs(pts)!
	assert n.weights == [f32(1), 1, 1, 1]
	assert n.knots == [f32(0), 0, 0, 0, 1, 1, 1, 1]
	w := curve.cubic_nurbs(pts, weights: [f32(1), 2, 2, 1], knots: [f32(0), 0, 0, 0, 4, 4, 4, 4])!
	assert w.control_points[1] == v2(2, 0)
	assert w.knots == [f32(0), 0, 0, 0, 1, 1, 1, 1]
	// With open uniform knots and unit weights the curve starts and ends at
	// the end points.
	c := n.to_curve()!
	assert c.position(0).abs_diff_eq(pts[0], float_eq)
	assert c.position(c.length()).abs_diff_eq(pts[3], float_eq)
	assert c.domain() == curve.interval(0, 1)!
}

fn test_hermite_and_catmull_rom_interpolate() {
	pts := [v2(0, 0), v2(1, 2), v2(3, 1)]
	tangents := [v2(1, 0), v2(0, 1), v2(1, 1), v2(9, 9)] // extra tangent ignored, as Bevy's zip
	h := curve.cubic_hermite(pts, tangents)
	assert h.control_points.len == 3 && h.tangents.len == 3
	hc := h.to_curve()!
	assert hc.segment_count() == 2
	for i, p in pts {
		assert hc.position(f32(i)).abs_diff_eq(p, float_eq)
		assert hc.velocity(f32(i)).abs_diff_eq(tangents[i], float_eq)
	}
	cr := curve.cubic_catmull_rom(pts)
	assert cr.tension == 0.5
	crc := cr.to_curve()!
	for i, p in pts {
		assert crc.position(f32(i)).abs_diff_eq(p, float_eq)
	}
	// The middle tangent of Catmull-Rom is half the chord of its neighbours.
	assert crc.velocity(1).abs_diff_eq((pts[2] - pts[0]).mul_scalar(0.5), float_eq)
}

fn test_cyclic_curves_close() {
	pts := [v2(0, 0), v2(2, 0), v2(2, 2), v2(0, 2)]
	lin := curve.linear_spline(pts).to_curve_cyclic()!
	assert lin.segment_count() == 4
	assert lin.position(4).abs_diff_eq(pts[0], float_eq)
	assert lin.position(3.5) == v2(0, 1)

	h := curve.cubic_hermite(pts, [v2(1, 0), v2(0, 1), v2(-1, 0), v2(0, -1)]).to_curve_cyclic()!
	assert h.segment_count() == 4
	assert h.position(4).abs_diff_eq(pts[0], float_eq)

	// Bevy's cyclic cardinal spline starts with the segment between the first
	// two points.
	card := curve.cubic_catmull_rom(pts).to_curve_cyclic()!
	assert card.segment_count() == 4
	for i, p in pts {
		assert card.position(f32(i)).abs_diff_eq(p, float_eq)
	}
	assert card.position(4).abs_diff_eq(pts[0], float_eq)

	b := curve.cubic_b_spline(pts).to_curve_cyclic()!
	assert b.segment_count() == 4
	// Closed: the end of the last segment is the start of the first.
	assert b.position(4).abs_diff_eq(b.position(0), float_eq)
	assert b.velocity(4).abs_diff_eq(b.velocity(0), float_eq)
}

fn test_linear_spline() {
	pts := [v2(0, 0), v2(1, 0), v2(1, 3)]
	c := curve.linear_spline(pts).to_curve()!
	assert c.position(0.5) == v2(0.5, 0)
	assert c.position(1.5) == v2(1, 1.5)
	assert c.velocity(1.5) == v2(0, 3)
	assert c.acceleration(0.5) == v2(0, 0)
	// Outside the domain the end segments extrapolate.
	assert c.position(-1) == v2(-1, 0)
	assert c.position(3) == v2(1, 6)
}

fn test_segment_derivatives_and_iterators() {
	s := curve.cubic_segment_new_bezier(quad2(v2(0, 0), v2(1, 3), v2(2, 3), v2(3, 0)))
	assert s.iter_uniformly(4) == [f32(0), 0.25, 0.5, 0.75, 1]
	ps := s.iter_positions(4)
	assert ps.len == 5
	assert ps[0] == v2(0, 0) && ps[4] == v2(3, 0)
	// Velocity and acceleration agree with finite differences.
	h := f32(1e-3)
	for t in [f32(0.1), 0.5, 0.9] {
		fd := (s.position(t + h) - s.position(t - h)).div_scalar(2 * h)
		assert s.velocity(t).abs_diff_eq(fd, 5e-3)
		fa := (s.velocity(t + h) - s.velocity(t - h)).div_scalar(2 * h)
		assert s.acceleration(t).abs_diff_eq(fa, 5e-3)
	}
	sf := curve.cubic_segment_new_bezier([f32(0), 3, 3, 0]!)
	assert sf.iter_samples(2, segment_velocity_f32) == sf.iter_velocities(2)
	assert s.iter_accelerations(2)[0] == s.acceleration(0)
	assert s.domain() == curve.interval_unit
	assert s.sample_unchecked(0.5) == s.position(0.5)
}

fn test_curve_interface_and_segments() {
	pts := [v2(0, 0), v2(1, 1), v2(2, 0), v2(3, 1), v2(4, 0)]
	mut c := curve.cubic_b_spline(pts).to_curve()!
	assert c.domain() == curve.interval(0, 2)!
	assert curve.sample[math.Vec2](c, 1.5)? == c.position(1.5)
	assert curve.sample[math.Vec2](c, 2.5) == none
	assert curve.sample_clamped[math.Vec2](c, 9) == c.position(2)
	// The curve's iterator samples the whole domain.
	assert c.iter_positions(4)[4] == c.position(2)
	cf := curve.cubic_b_spline([f32(0), 1, 4, 9, 16]).to_curve()!
	assert cf.iter_samples(2, curve_position_f32) == cf.iter_positions(2)

	mut no_segments := [c.segment(0)]
	no_segments.clear()
	assert curve.cubic_curve_from_segments(no_segments) == none
	s0 := c.segment(0)
	s1 := c.segment(1)
	mut d := curve.cubic_curve_from_segments([s0])?
	assert d.domain() == curve.interval_unit
	d.push_segment(s1)
	assert same_segments(d, c)
	mut e := curve.cubic_curve_from_segments([s0])?
	e.extend([s1])
	assert same_segments(e, c)
	c.push_segment(s0)
	assert c.domain() == curve.interval(0, 3)!

	r := c.to_rational_curve()
	assert r.domain() == curve.interval(0, 3)!
	assert curve.sample[math.Vec2](r, 0.5)? == r.position(0.5)
	mut no_rational := [r.segment(0)]
	no_rational.clear()
	assert curve.rational_curve_from_segments(no_rational) == none
	rs := s0.to_rational_segment()
	assert curve.rational_curve_from_segments([rs])?.segment(0) == rs
	assert rs.weight_coeff == [f32(1), 0, 0, 0]!
	assert rs.knot_span == 1
	assert rs.domain() == curve.interval_unit
}

// same_segments compares two curves segment by segment (V's generated `==`
// for the curves' `[][4]P` field does not compile).
fn same_segments[P](a curve.CubicCurve[P], b curve.CubicCurve[P]) bool {
	if a.segment_count() != b.segment_count() {
		return false
	}
	for i in 0 .. a.segment_count() {
		if a.segment(i) != b.segment(i) {
			return false
		}
	}
	return true
}

fn test_rational_segment_lookup() {
	// Two segments with spans 1 and 3: t is normalised within each.
	pts := [v2(0, 0), v2(1, 0), v2(2, 0), v2(3, 0), v2(4, 0)]
	n := curve.cubic_nurbs(pts, knots: [f32(0), 0, 0, 0, 1, 4, 4, 4, 4])!
	c := n.to_curve()!
	assert c.segment_count() == 2
	seg0 := c.segment(0)
	seg1 := c.segment(1)
	assert c.length() == 2
	// t <= 0 is the first segment's start; past the end, the last's end.
	assert c.position(-1) == seg0.position(0)
	assert c.position(c.length() + 1) == seg1.position(1)
	t := seg0.knot_span + seg1.knot_span / 2
	assert c.position(t) == seg1.position(0.5)
	assert c.iter_positions(2).len == 3
}

fn test_other_point_types() {
	// f32 points.
	f := curve.cubic_catmull_rom([f32(0), 1, 4, 9]).to_curve()!
	assert f.position(1) == 1
	assert f.position(2) == 4
	assert curve.linear_spline([f32(2), 4]).to_curve()!.position(0.25) == 2.5
	// 3D, Vec3A and Vec4 points.
	p3 := quad3(math.vec3(0, 0, 0), math.vec3(1, 0, 0), math.vec3(1, 1, 0), math.vec3(1, 1, 1))
	v3 := curve.cubic_bezier([p3]).to_curve()!
	assert v3.position(1) == math.vec3(1, 1, 1)
	va := curve.linear_spline([math.vec3a(0, 0, 0), math.vec3a(2, 2, 2)]).to_curve()!
	assert va.position(0.5) == math.vec3a(1, 1, 1)
	v4 := curve.linear_spline([math.vec4(0, 0, 0, 0), math.vec4(2, 4, 6, 8)]).to_curve()!
	assert v4.position(0.5) == math.vec4(1, 2, 3, 4)
	nurbs := curve.cubic_nurbs([math.vec3(0, 0, 0), math.vec3(1, 0, 0), math.vec3(2, 0, 0),
		math.vec3(3, 0, 0)])!
	r := nurbs.to_curve()!
	assert r.position(0).abs_diff_eq(math.vec3(0, 0, 0), float_eq)
}

fn test_ease_clamps_and_keeps_nan() {
	s := curve.cubic_segment_new_bezier_easing(v2(0.25, 0.1), v2(0.25, 1))
	assert s.ease(-1) == 0
	assert s.ease(2) == 1
	nan := math.f32_nan
	assert s.ease(nan) != s.ease(nan)
}
