// Cubic splines: Bevy 0.20's `bevy_curve::cubic_splines` (mod.rs: the
// generators, `CubicSegment`, `CubicCurve` and the errors; curve_impls.rs: the
// `Curve` impls). Rational segments and NURBS are in rational.v.
//
// A spline is generic over its point type P, which needs `+`, `-` and scaling
// by an f32: f32 itself (`p * s`) or a vector type with `mul_scalar` and
// `div_scalar` (math's Vec2, Vec3, Vec3A, Vec4, …), as Bevy's
// `VectorSpace<Scalar = f32>` bound asks. V checks this when it instantiates.
module curve

import volery.pkg.math
import volery.pkg.math.ops

// --- point arithmetic (Bevy's VectorSpace<Scalar = f32>) ---------------------------

// vs_scale is Bevy's `p * s` for a point.
fn vs_scale[P](p P, s f32) P {
	$if P is f32 {
		return p * s
	} $else {
		return p.mul_scalar(s)
	}
}

// vs_div is Bevy's `p / s` for a point (each component divided by `s`).
fn vs_div[P](p P, s f32) P {
	$if P is f32 {
		return p / s
	} $else {
		return p.div_scalar(s)
	}
}

// vs_zero is Bevy's `P::default()`, the zero point.
fn vs_zero[P]() P {
	$if P is f32 {
		return f32(0)
	} $else {
		return P{}
	}
}

// --- errors -------------------------------------------------------------------------

// CubicBezierError means a Bézier curve had no control points (Bevy's
// `CubicBezierError`).
pub struct CubicBezierError {
	Error
}

// msg returns Bevy's message.
pub fn (e CubicBezierError) msg() string {
	return 'Unable to generate cubic curve: at least one set of control points is required'
}

// InsufficientDataError means a spline had too few control points (Bevy's
// `InsufficientDataError`).
pub struct InsufficientDataError {
	Error
pub:
	expected int // the least number of control points that builds a curve
	given    int // how many there were
}

// msg returns Bevy's message.
pub fn (e InsufficientDataError) msg() string {
	return 'Not enough data to build curve: needed at least ${e.expected} control points but was only given ${e.given}'
}

// --- characteristic matrices ------------------------------------------------------

// The cubic Bézier matrix (Qin, "General Matrix Representations for
// B-splines", §4.2, equation 11).
const bezier_matrix = [[f32(1), 0, 0, 0]!, [f32(-3), 3, 0, 0]!, [f32(3), -6, 3, 0]!,
	[f32(-1), 3, -3, 1]!]!

// The cubic Hermite matrix.
const hermite_matrix = [[f32(1), 0, 0, 0]!, [f32(0), 1, 0, 0]!, [f32(-3), -2, 3, -1]!,
	[f32(2), 1, -2, 1]!]!

// cardinal_matrix is the cardinal spline matrix for `tension`.
fn cardinal_matrix(s f32) [4][4]f32 {
	return [[f32(0), 1, 0, 0]!, [-s, 0, s, 0]!, [f32(2) * s, s - f32(3), f32(3) - f32(2) * s, -s]!,
		[-s, f32(2) - s, s - f32(2), s]!]!
}

// b_spline_matrix is the uniform cubic B-spline matrix (Qin §4.1, equations
// 7 and 8), divided by 6 entry by entry as Bevy does.
fn b_spline_matrix() [4][4]f32 {
	mut m := [[f32(1), 4, 1, 0]!, [f32(-3), 0, 3, 0]!, [f32(3), -6, 3, 0]!, [f32(-1), 3, -3, 1]!]!
	for r in 0 .. 4 {
		for c in 0 .. 4 {
			m[r][c] /= f32(6)
		}
	}
	return m
}

// --- generators ---------------------------------------------------------------------

// CubicBezier is a spline of cubic Bézier segments, four control points each
// (Bevy's `CubicBezier`). Build the curve with `to_curve`.
pub struct CubicBezier[P] {
pub mut:
	control_points [][4]P
}

// cubic_bezier creates a Bézier spline from sets of four control points
// (Bevy's `CubicBezier::new`).
pub fn cubic_bezier[P](control_points [][4]P) CubicBezier[P] {
	return CubicBezier[P]{
		control_points: control_points.clone()
	}
}

// to_curve builds the curve, one segment per set of control points; at least
// one set is needed (Bevy's `CubicGenerator::to_curve`).
pub fn (b CubicBezier[P]) to_curve() !CubicCurve[P] {
	mut segments := []CubicSegment[P]{cap: b.control_points.len}
	for p in b.control_points {
		segments << cubic_segment_new_bezier(p)
	}
	if segments.len == 0 {
		return CubicBezierError{}
	}
	return cubic_curve_of(segments)
}

// CubicHermite is a spline through control points with given tangents
// (Bevy's `CubicHermite`, which stores `(point, tangent)` pairs; here the
// two are parallel arrays).
pub struct CubicHermite[P] {
pub mut:
	control_points []P
	tangents       []P
}

// cubic_hermite pairs each control point with a tangent; extra items of the
// longer list are dropped (Bevy's `CubicHermite::new`, a `zip`).
pub fn cubic_hermite[P](control_points []P, tangents []P) CubicHermite[P] {
	n := if control_points.len < tangents.len { control_points.len } else { tangents.len }
	return CubicHermite[P]{
		control_points: control_points[..n].clone()
		tangents:       tangents[..n].clone()
	}
}

// hermite_len is the number of complete (point, tangent) pairs.
fn (h CubicHermite[P]) hermite_len() int {
	return if h.control_points.len < h.tangents.len {
		h.control_points.len
	} else {
		h.tangents.len
	}
}

// to_curve builds one segment between each pair of neighbouring points; at
// least two are needed.
pub fn (h CubicHermite[P]) to_curve() !CubicCurve[P] {
	n := h.hermite_len()
	p := h.control_points
	v := h.tangents
	mut segments := []CubicSegment[P]{}
	for i in 0 .. n - 1 {
		segments << cubic_segment_coefficients([p[i], v[i], p[i + 1], v[i + 1]]!, hermite_matrix)
	}
	if segments.len == 0 {
		return InsufficientDataError{
			expected: 2
			given:    n
		}
	}
	return cubic_curve_of(segments)
}

// to_curve_cyclic builds a closed curve: as `to_curve`, plus a segment from
// the last point back to the first (Bevy's `CyclicCubicGenerator`).
pub fn (h CubicHermite[P]) to_curve_cyclic() !CubicCurve[P] {
	n := h.hermite_len()
	p := h.control_points
	v := h.tangents
	mut segments := []CubicSegment[P]{cap: n}
	for i in 0 .. n {
		j := (i + 1) % n
		segments << cubic_segment_coefficients([p[i], v[i], p[j], v[j]]!, hermite_matrix)
	}
	if segments.len == 0 {
		return InsufficientDataError{
			expected: 2
			given:    n
		}
	}
	return cubic_curve_of(segments)
}

// CubicCardinalSpline is a spline through its control points whose tangents
// come from the neighbours, scaled by `tension` (Bevy's
// `CubicCardinalSpline`; tension 0.5 is Catmull-Rom).
pub struct CubicCardinalSpline[P] {
pub mut:
	tension        f32
	control_points []P
}

// cubic_cardinal_spline creates a cardinal spline (Bevy's
// `CubicCardinalSpline::new`).
pub fn cubic_cardinal_spline[P](tension f32, control_points []P) CubicCardinalSpline[P] {
	return CubicCardinalSpline[P]{
		tension:        tension
		control_points: control_points.clone()
	}
}

// cubic_catmull_rom creates a Catmull-Rom spline, a cardinal spline with
// tension 0.5 (Bevy's `CubicCardinalSpline::new_catmull_rom`).
pub fn cubic_catmull_rom[P](control_points []P) CubicCardinalSpline[P] {
	return cubic_cardinal_spline(0.5, control_points)
}

// to_curve builds a curve through every control point; the ends get mirrored
// neighbours (`2 * P0 - P1`), so at least two points are needed.
pub fn (c CubicCardinalSpline[P]) to_curve() !CubicCurve[P] {
	n := c.control_points.len
	if n < 2 {
		return InsufficientDataError{
			expected: 2
			given:    n
		}
	}
	m := cardinal_matrix(c.tension)
	mirrored_first := vs_scale(c.control_points[0], 2) - c.control_points[1]
	mirrored_last := vs_scale(c.control_points[n - 1], 2) - c.control_points[n - 2]
	mut ext := []P{cap: n + 2}
	ext << mirrored_first
	ext << c.control_points
	ext << mirrored_last
	mut segments := []CubicSegment[P]{cap: n - 1}
	for i in 0 .. ext.len - 3 {
		segments << cubic_segment_coefficients([ext[i], ext[i + 1], ext[i + 2], ext[i + 3]]!, m)
	}
	return cubic_curve_of(segments)
}

// to_curve_cyclic builds a closed curve through every control point; its
// first segment joins the first two points, as Bevy's does.
pub fn (c CubicCardinalSpline[P]) to_curve_cyclic() !CubicCurve[P] {
	n := c.control_points.len
	if n < 2 {
		return InsufficientDataError{
			expected: 2
			given:    n
		}
	}
	mat := cardinal_matrix(c.tension)
	p := c.control_points
	mut segments := []CubicSegment[P]{cap: n}
	segments << cubic_segment_coefficients([p[n - 1], p[0], p[1 % n], p[2 % n]]!, mat)
	for i in 0 .. n - 1 {
		segments << cubic_segment_coefficients([p[i], p[(i + 1) % n], p[(i + 2) % n], p[(i + 3) % n]]!, mat)
	}
	return cubic_curve_of(segments)
}

// CubicBSpline is a uniform cubic B-spline: smooth, but it does not pass
// through its control points (Bevy's `CubicBSpline`).
pub struct CubicBSpline[P] {
pub mut:
	control_points []P
}

// cubic_b_spline creates a B-spline (Bevy's `CubicBSpline::new`).
pub fn cubic_b_spline[P](control_points []P) CubicBSpline[P] {
	return CubicBSpline[P]{
		control_points: control_points.clone()
	}
}

// to_curve builds one segment per four consecutive control points; at least
// four are needed.
pub fn (b CubicBSpline[P]) to_curve() !CubicCurve[P] {
	p := b.control_points
	m := b_spline_matrix()
	mut segments := []CubicSegment[P]{}
	for i in 0 .. p.len - 3 {
		segments << cubic_segment_coefficients([p[i], p[i + 1], p[i + 2], p[i + 3]]!, m)
	}
	if segments.len == 0 {
		return InsufficientDataError{
			expected: 4
			given:    p.len
		}
	}
	return cubic_curve_of(segments)
}

// to_curve_cyclic builds a closed curve with one segment per control point,
// the windows wrapping around; the extra segments come last, as in Bevy.
// Bevy reports `expected: 2` when there are no points, and so does this.
pub fn (b CubicBSpline[P]) to_curve_cyclic() !CubicCurve[P] {
	p := b.control_points
	n := p.len
	m := b_spline_matrix()
	mut segments := []CubicSegment[P]{cap: n}
	for i in 0 .. n {
		segments << cubic_segment_coefficients([p[i], p[(i + 1) % n], p[(i + 2) % n], p[(i + 3) % n]]!, m)
	}
	if segments.len == 0 {
		return InsufficientDataError{
			expected: 2
			given:    n
		}
	}
	return cubic_curve_of(segments)
}

// LinearSpline joins its points with straight segments (Bevy's
// `LinearSpline`).
pub struct LinearSpline[P] {
pub mut:
	points []P
}

// linear_spline creates a linear spline (Bevy's `LinearSpline::new`).
pub fn linear_spline[P](points []P) LinearSpline[P] {
	return LinearSpline[P]{
		points: points.clone()
	}
}

// to_curve builds one straight segment between each pair of neighbouring
// points; at least two are needed.
pub fn (l LinearSpline[P]) to_curve() !CubicCurve[P] {
	n := l.points.len
	mut segments := []CubicSegment[P]{}
	for i in 0 .. n - 1 {
		segments << linear_segment(l.points[i], l.points[i + 1])
	}
	if segments.len == 0 {
		return InsufficientDataError{
			expected: 2
			given:    n
		}
	}
	return cubic_curve_of(segments)
}

// to_curve_cyclic builds a closed polygon: as `to_curve`, plus the segment
// from the last point back to the first.
pub fn (l LinearSpline[P]) to_curve_cyclic() !CubicCurve[P] {
	n := l.points.len
	mut segments := []CubicSegment[P]{cap: n}
	for i in 0 .. n {
		segments << linear_segment(l.points[i], l.points[(i + 1) % n])
	}
	if segments.len == 0 {
		return InsufficientDataError{
			expected: 2
			given:    n
		}
	}
	return cubic_curve_of(segments)
}

// cubic_curve_of builds a curve from segments. The curve stores the segments'
// coefficients, not `[]CubicSegment[P]`: with an alias such as `math.Vec2`
// as P, V emits a generic struct nested in another generic type under two C
// names (pinned in spikes/v_capabilities; curve/README.md).
fn cubic_curve_of[P](segments []CubicSegment[P]) CubicCurve[P] {
	mut c := CubicCurve[P]{}
	for s in segments {
		c.coeffs << s.coeff
	}
	return c
}

fn linear_segment[P](a P, b P) CubicSegment[P] {
	mut coeff := [4]P{}
	coeff[0] = a
	coeff[1] = b - a
	coeff[2] = vs_zero[P]()
	coeff[3] = vs_zero[P]()
	return CubicSegment[P]{
		coeff: coeff
	}
}

// --- CubicSegment -------------------------------------------------------------------

// CubicSegment is one cubic polynomial `a + b t + c t² + d t³` over [0, 1],
// stored as its coefficients (Bevy's `CubicSegment`).
pub struct CubicSegment[P] {
pub mut:
	coeff [4]P
}

// cubic_segment_new_bezier creates the segment of a cubic Bézier curve from
// its four control points (Bevy's `CubicSegment::new_bezier`).
pub fn cubic_segment_new_bezier[P](points [4]P) CubicSegment[P] {
	return cubic_segment_coefficients(points, bezier_matrix)
}

// cubic_segment_coefficients multiplies the characteristic matrix by the
// point matrix (Bevy's private `CubicSegment::coefficients`).
fn cubic_segment_coefficients[P](p [4]P, char_matrix [4][4]f32) CubicSegment[P] {
	mut coeff := [4]P{}
	for i in 0 .. 4 {
		c := char_matrix[i]
		coeff[i] = vs_scale(p[0], c[0]) + vs_scale(p[1], c[1]) + vs_scale(p[2], c[2]) +
			vs_scale(p[3], c[3])
	}
	return CubicSegment[P]{
		coeff: coeff
	}
}

// position evaluates the segment at `t` (Horner's rule).
pub fn (s CubicSegment[P]) position(t f32) P {
	a := s.coeff[0]
	b := s.coeff[1]
	c := s.coeff[2]
	d := s.coeff[3]
	return a + vs_scale(b + vs_scale(c + vs_scale(d, t), t), t)
}

// velocity is the first derivative at `t`: `b + 2ct + 3dt²`.
pub fn (s CubicSegment[P]) velocity(t f32) P {
	b := s.coeff[1]
	c := s.coeff[2]
	d := s.coeff[3]
	return b + vs_scale(vs_scale(c, 2) + vs_scale(vs_scale(d, 3), t), t)
}

// acceleration is the second derivative at `t`: `2c + 6dt`.
pub fn (s CubicSegment[P]) acceleration(t f32) P {
	c := s.coeff[2]
	d := s.coeff[3]
	return vs_scale(c, 2) + vs_scale(vs_scale(d, 6), t)
}

// iter_uniformly returns `subdivisions + 1` evenly spaced times from 0 to 1.
pub fn (s CubicSegment[P]) iter_uniformly(subdivisions int) []f32 {
	step := f32(1) / f32(subdivisions)
	mut out := []f32{cap: subdivisions + 1}
	for i in 0 .. subdivisions + 1 {
		out << f32(i) * step
	}
	return out
}

// iter_samples applies `sample_function` at `subdivisions + 1` evenly spaced
// times (Bevy's iterator is an array here).
pub fn (s CubicSegment[P]) iter_samples(subdivisions int, sample_function fn (CubicSegment[P], f32) P) []P {
	mut out := []P{cap: subdivisions + 1}
	for t in s.iter_uniformly(subdivisions) {
		out << sample_function(s, t)
	}
	return out
}

// iter_positions samples the position at `subdivisions + 1` evenly spaced times.
pub fn (s CubicSegment[P]) iter_positions(subdivisions int) []P {
	mut out := []P{cap: subdivisions + 1}
	for t in s.iter_uniformly(subdivisions) {
		out << s.position(t)
	}
	return out
}

// iter_velocities samples the velocity at `subdivisions + 1` evenly spaced times.
pub fn (s CubicSegment[P]) iter_velocities(subdivisions int) []P {
	mut out := []P{cap: subdivisions + 1}
	for t in s.iter_uniformly(subdivisions) {
		out << s.velocity(t)
	}
	return out
}

// iter_accelerations samples the acceleration at `subdivisions + 1` evenly
// spaced times.
pub fn (s CubicSegment[P]) iter_accelerations(subdivisions int) []P {
	mut out := []P{cap: subdivisions + 1}
	for t in s.iter_uniformly(subdivisions) {
		out << s.acceleration(t)
	}
	return out
}

// to_rational_segment is the same polynomial as a rational segment with
// weight 1 and knot span 1 (Bevy's `From<CubicSegment>` for
// `RationalSegment`).
pub fn (s CubicSegment[P]) to_rational_segment() RationalSegment[P] {
	return RationalSegment[P]{
		coeff:        s.coeff
		weight_coeff: [f32(1), 0, 0, 0]!
		knot_span:    1
	}
}

// domain is [0, 1] (Bevy's `Curve` impl).
pub fn (s CubicSegment[P]) domain() Interval {
	return interval_unit
}

// sample_unchecked is the position at `t`.
pub fn (s CubicSegment[P]) sample_unchecked(t f32) P {
	return s.position(t)
}

// --- easing segment (CubicSegment[Vec2]) ------------------------------------------

const ease_max_error = f32(1e-5)
const ease_max_iters = 8

// cubic_segment_new_bezier_easing creates a 2D Bézier easing curve from
// (0, 0) to (1, 1) with control points `p1` and `p2`, as in CSS
// `cubic-bezier` (Bevy's `CubicSegment::new_bezier_easing`).
//
// The result is spelt `CubicSegment[math.Vec2T[f32]]`, the same type as
// `CubicSegment[math.Vec2]`: a non-generic function returning a generic
// struct over the alias gets two C names (pinned in spikes/v_capabilities).
pub fn cubic_segment_new_bezier_easing(p1 math.Vec2, p2 math.Vec2) CubicSegment[math.Vec2T[f32]] {
	mut p := [4]math.Vec2T[f32]{}
	p[0] = math.vec2_zero
	p[1] = p1
	p[2] = p2
	p[3] = math.vec2_one
	return cubic_segment_new_bezier(p)
}

// ease returns the y of the point on a 2D easing segment whose x is `time`
// (clamped to [0, 1]), found by Newton–Raphson with Bevy's limits: error
// 1e-5, at most 8 iterations (Bevy's `CubicSegment<Vec2>::ease`).
pub fn (s CubicSegment[P]) ease(time f32) f32 {
	$if P is math.Vec2 || P is math.Vec2T[f32] {
		// Rust's `f32::clamp`: NaN stays NaN.
		x := if time < 0 {
			f32(0)
		} else if time > 1 {
			f32(1)
		} else {
			time
		}
		return s.find_y_given_x(x)
	} $else {
		$compile_error('ease is defined for CubicSegment[math.Vec2] only')
	}
	return 0
}

fn (s CubicSegment[P]) find_y_given_x(x f32) f32 {
	$if P is math.Vec2 || P is math.Vec2T[f32] {
		mut t_guess := x
		mut pos_guess := math.vec2_zero
		for _ in 0 .. ease_max_iters {
			pos_guess = s.position(t_guess)
			error := pos_guess.x - x
			if ops.abs(error) <= ease_max_error {
				break
			}
			// Newton's method: follow the tangent line to a better guess.
			slope := s.velocity(t_guess).x
			t_guess -= error / slope
		}
		return pos_guess.y
	} $else {
		$compile_error('ease is defined for CubicSegment[math.Vec2] only')
	}
	return 0
}

// --- CubicCurve ---------------------------------------------------------------------

// CubicCurve is a sequence of cubic segments; segment i covers [i, i + 1]
// (Bevy's `CubicCurve`). It is never empty when built by a generator or
// `cubic_curve_from_segments`. It stores each segment's coefficients;
// `segment(i)` and `segment_count()` give the segments.
pub struct CubicCurve[P] {
mut:
	coeffs [][4]P
}

// cubic_curve_from_segments makes a curve from segments, or none if there are
// none (Bevy's `CubicCurve::from_segments`).
pub fn cubic_curve_from_segments[P](segments []CubicSegment[P]) ?CubicCurve[P] {
	if segments.len == 0 {
		return none
	}
	return cubic_curve_of(segments)
}

// position evaluates the curve at `t`; outside [0, segments) the first or
// last segment is extrapolated.
pub fn (c CubicCurve[P]) position(t f32) P {
	s, u := c.segment_at_time(t)
	return s.position(u)
}

// velocity is the first derivative at `t`.
pub fn (c CubicCurve[P]) velocity(t f32) P {
	s, u := c.segment_at_time(t)
	return s.velocity(u)
}

// acceleration is the second derivative at `t`.
pub fn (c CubicCurve[P]) acceleration(t f32) P {
	s, u := c.segment_at_time(t)
	return s.acceleration(u)
}

// iter_uniformly returns `subdivisions + 1` evenly spaced times over the
// whole curve (private in Bevy).
fn (c CubicCurve[P]) iter_uniformly(subdivisions int) []f32 {
	segments := f32(c.coeffs.len)
	step := segments / f32(subdivisions)
	mut out := []f32{cap: subdivisions + 1}
	for i in 0 .. subdivisions + 1 {
		out << f32(i) * step
	}
	return out
}

// iter_samples applies `sample_function` at `subdivisions + 1` evenly spaced
// times over the whole curve.
pub fn (c CubicCurve[P]) iter_samples(subdivisions int, sample_function fn (CubicCurve[P], f32) P) []P {
	mut out := []P{cap: subdivisions + 1}
	for t in c.iter_uniformly(subdivisions) {
		out << sample_function(c, t)
	}
	return out
}

// iter_positions samples the position at `subdivisions + 1` evenly spaced times.
pub fn (c CubicCurve[P]) iter_positions(subdivisions int) []P {
	mut out := []P{cap: subdivisions + 1}
	for t in c.iter_uniformly(subdivisions) {
		out << c.position(t)
	}
	return out
}

// iter_velocities samples the velocity at `subdivisions + 1` evenly spaced times.
pub fn (c CubicCurve[P]) iter_velocities(subdivisions int) []P {
	mut out := []P{cap: subdivisions + 1}
	for t in c.iter_uniformly(subdivisions) {
		out << c.velocity(t)
	}
	return out
}

// iter_accelerations samples the acceleration at `subdivisions + 1` evenly
// spaced times.
pub fn (c CubicCurve[P]) iter_accelerations(subdivisions int) []P {
	mut out := []P{cap: subdivisions + 1}
	for t in c.iter_uniformly(subdivisions) {
		out << c.acceleration(t)
	}
	return out
}

// segment_count is the number of segments (Bevy's `segments().len()`).
pub fn (c CubicCurve[P]) segment_count() int {
	return c.coeffs.len
}

// segment returns segment `i` (Bevy's `segments()[i]`); panics when out of
// range.
pub fn (c CubicCurve[P]) segment(i int) CubicSegment[P] {
	return CubicSegment[P]{
		coeff: c.coeffs[i]
	}
}

// push_segment appends a segment.
pub fn (mut c CubicCurve[P]) push_segment(segment CubicSegment[P]) {
	c.coeffs << segment.coeff
}

// extend appends segments (Bevy's `Extend` impl).
pub fn (mut c CubicCurve[P]) extend(segments []CubicSegment[P]) {
	for s in segments {
		c.coeffs << s.coeff
	}
}

// segment_at_time finds the segment for `t` and the time within it: segment
// `floor(t)`, clamped to the existing ones (Rust's saturating `as usize`;
// Bevy's private `segment`).
fn (c CubicCurve[P]) segment_at_time(t f32) (CubicSegment[P], f32) {
	if c.coeffs.len == 1 {
		return c.segment(0), t
	}
	fl := ops.floor(t)
	last := c.coeffs.len - 1
	i := if !(fl > 0) {
		0
	} else if fl >= f32(last) {
		last
	} else {
		int(fl)
	}
	return c.segment(i), t - f32(i)
}

// to_rational_curve is the same curve with rational segments (Bevy's
// `From<CubicCurve>` for `RationalCurve`).
pub fn (c CubicCurve[P]) to_rational_curve() RationalCurve[P] {
	mut r := RationalCurve[P]{}
	for q in c.coeffs {
		r.coeffs << q
		r.weight_coeffs << [f32(1), 0, 0, 0]!
		r.knot_spans << f32(1)
	}
	return r
}

// domain is [0, number of segments] (Bevy's `Curve` impl); panics on an empty
// curve, as Bevy's `expect` does.
pub fn (c CubicCurve[P]) domain() Interval {
	return interval(0, f32(c.coeffs.len)) or {
		panic('CubicCurve is invalid because it has no segments')
	}
}

// sample_unchecked is the position at `t`.
pub fn (c CubicCurve[P]) sample_unchecked(t f32) P {
	return c.position(t)
}
