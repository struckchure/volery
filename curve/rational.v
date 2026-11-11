// Rational splines: Bevy 0.20's `CubicNurbs`, `RationalSegment` and
// `RationalCurve` (bevy_curve/src/cubic_splines/mod.rs). Point arithmetic and
// `InsufficientDataError` are in cubic.v.
module curve

// CubicNurbsErrorKind says what was wrong with a NURBS definition (Bevy's
// `CubicNurbsError` variants).
pub enum CubicNurbsErrorKind {
	knots_number_mismatch     // `expected` knots were needed, `provided` given
	descending_knots          // a knot is smaller than the one before it
	constant_knots            // all knots are equal
	weights_number_mismatch   // `expected` weights were needed, `provided` given
	not_enough_control_points // fewer than 4 control points (`provided`)
}

// CubicNurbsError means a NURBS spline could not be built (Bevy's
// `CubicNurbsError`); `expected` and `provided` carry the variant's counts.
pub struct CubicNurbsError {
	Error
pub:
	kind     CubicNurbsErrorKind
	expected int
	provided int
}

// msg returns Bevy's message for the error kind.
pub fn (e CubicNurbsError) msg() string {
	return match e.kind {
		.knots_number_mismatch {
			'Wrong number of knots: expected ${e.expected}, provided ${e.provided}'
		}
		.descending_knots { 'Invalid knots: contains descending knot pair' }
		.constant_knots { 'Invalid knots: all knots are equal' }
		.weights_number_mismatch {
			'Incorrect number of weights: expected ${e.expected}, provided ${e.provided}'
		}
		.not_enough_control_points {
			'Not enough control points, at least 4 are required, ${e.provided} were provided'
		}
	}
}

// CubicNurbs is a non-uniform rational B-spline: control points with
// weights over a knot vector (Bevy's `CubicNurbs`). The stored control points
// are already multiplied by their weights, and the knots rescaled so that the
// spans cover [0, number of segments].
pub struct CubicNurbs[P] {
pub mut:
	control_points []P
	weights        []f32
	knots          []f32
}

// CubicNurbsParams holds `cubic_nurbs`'s optional weights and knots (Bevy's
// two `Option` arguments): `cubic_nurbs(points, knots: [...])`.
@[params]
pub struct CubicNurbsParams {
pub:
	weights ?[]f32 // one per control point; default all 1
	knots   ?[]f32 // n + 4 of them; default `cubic_nurbs_open_uniform_knots(n)`
}

// cubic_nurbs validates and builds a NURBS spline (Bevy's `CubicNurbs::new`).
// Weights default to 1 and knots to `cubic_nurbs_open_uniform_knots`; at
// least 4 control points are needed, with `n` weights and `n + 4`
// non-descending, non-constant knots.
pub fn cubic_nurbs[P](control_points []P, params CubicNurbsParams) !CubicNurbs[P] {
	weights := params.weights
	knots := params.knots
	mut points := control_points.clone()
	n := points.len
	if n < 4 {
		return CubicNurbsError{
			kind:     .not_enough_control_points
			provided: n
		}
	}
	ws := if w := weights { w.clone() } else { []f32{len: n, init: 1} }
	mut ks := if k := knots {
		k.clone()
	} else {
		cubic_nurbs_open_uniform_knots(n) or { panic('The amount of control points was checked') }
	}
	expected_knots_len := nurbs_knots_len(n)
	if ks.len != expected_knots_len {
		return CubicNurbsError{
			kind:     .knots_number_mismatch
			expected: expected_knots_len
			provided: ks.len
		}
	}
	for i in 0 .. ks.len - 1 {
		if ks[i] > ks[i + 1] {
			return CubicNurbsError{
				kind: .descending_knots
			}
		}
	}
	mut all_equal := true
	for i in 0 .. ks.len - 1 {
		if ks[i] != ks[i + 1] {
			all_equal = false
			break
		}
	}
	if all_equal {
		return CubicNurbsError{
			kind: .constant_knots
		}
	}
	if ws.len != n {
		return CubicNurbsError{
			kind:     .weights_number_mismatch
			expected: n
			provided: ws.len
		}
	}
	// As in Bevy: rescale the knots so their spans cover [0, n - 3], the
	// number of segments, like the other splines' parametrisation.
	curve_length := f32(n - 3)
	min := ks[0]
	max := ks[ks.len - 1]
	knot_delta := max - min
	for i in 0 .. ks.len {
		ks[i] = (ks[i] - min) * curve_length / knot_delta
	}
	for i in 0 .. n {
		points[i] = vs_scale(points[i], ws[i])
	}
	return CubicNurbs[P]{
		control_points: points
		weights:        ws
		knots:          ks
	}
}

// cubic_nurbs_uniform_knots returns the uniform knots 0, 1, …, n + 3 for `n`
// control points, or none below 4 (Bevy's `CubicNurbs::uniform_knots`).
pub fn cubic_nurbs_uniform_knots(control_points int) ?[]f32 {
	if control_points < 4 {
		return none
	}
	mut out := []f32{cap: nurbs_knots_len(control_points)}
	for v in 0 .. nurbs_knots_len(control_points) {
		out << f32(v)
	}
	return out
}

// cubic_nurbs_open_uniform_knots returns open uniform knots for `n` control
// points: four 0s, 1 to n - 4, four (n - 3)s; none below 4 (Bevy's
// `CubicNurbs::open_uniform_knots`). The curve then passes through its first
// and last control points.
pub fn cubic_nurbs_open_uniform_knots(control_points int) ?[]f32 {
	if control_points < 4 {
		return none
	}
	last := control_points - 3
	mut out := []f32{cap: nurbs_knots_len(control_points)}
	for _ in 0 .. 4 {
		out << f32(0)
	}
	for v in 1 .. last {
		out << f32(v)
	}
	for _ in 0 .. 4 {
		out << f32(last)
	}
	return out
}

fn nurbs_knots_len(control_points int) int {
	return control_points + 4
}

// nurbs_matrix is the characteristic matrix of the knot span t[3]..t[4] from
// the eight knots around it (Qin, "General Matrix Representations for
// B-splines", §3.1; Bevy's `generate_matrix`).
fn nurbs_matrix(t []f32) [4][4]f32 {
	m00 := sq(t[4] - t[3]) / ((t[4] - t[2]) * (t[4] - t[1]))
	m02 := sq(t[3] - t[2]) / ((t[5] - t[2]) * (t[4] - t[2]))
	m12 := (f32(3) * (t[4] - t[3]) * (t[3] - t[2])) / ((t[5] - t[2]) * (t[4] - t[2]))
	m22 := f32(3) * sq(t[4] - t[3]) / ((t[5] - t[2]) * (t[4] - t[2]))
	m33 := sq(t[4] - t[3]) / ((t[6] - t[3]) * (t[5] - t[3]))
	m32 := -m22 / f32(3) - m33 - sq(t[4] - t[3]) / ((t[5] - t[3]) * (t[5] - t[2]))
	return [[m00, f32(1) - m00 - m02, m02, 0]!, [f32(-3) * m00, f32(3) * m00 - m12, m12, 0]!,
		[f32(3) * m00, f32(-3) * m00 - m22, m22, 0]!, [-m00, m00 - m32 - m33, m32, m33]!]!
}

// sq is Bevy's `FloatPow::squared`.
fn sq(x f32) f32 {
	return x * x
}

// to_curve builds one rational segment per knot span of non-zero length;
// at least 4 control points are needed (Bevy's `RationalGenerator`).
pub fn (nurbs CubicNurbs[P]) to_curve() !RationalCurve[P] {
	p := nurbs.control_points
	w := nurbs.weights
	k := nurbs.knots
	mut segments := []RationalSegment[P]{}
	for i in 0 .. p.len - 3 {
		if i + 8 > k.len || i + 4 > w.len {
			break
		}
		knots := k[i..i + 8]
		if !(knots[4] - knots[3] > 0) {
			continue
		}
		// Segment i uses control points i to i + 3 and knot span i + 3; its
		// matrix uses knots i + 1 to i + 6.
		span := knots[4] - knots[3]
		matrix := nurbs_matrix(knots)
		segments << rational_segment_coefficients([p[i], p[i + 1], p[i + 2], p[i + 3]]!,
			[w[i], w[i + 1], w[i + 2], w[i + 3]]!, span, matrix)
	}
	if segments.len == 0 {
		return InsufficientDataError{
			expected: 4
			given:    p.len
		}
	}
	return rational_curve_of(segments)
}

// --- RationalSegment ----------------------------------------------------------------

// RationalSegment is one rational cubic: a point polynomial divided by a
// weight polynomial, over a knot span of length `knot_span` (Bevy's
// `RationalSegment`).
pub struct RationalSegment[P] {
pub mut:
	coeff        [4]P
	weight_coeff [4]f32
	knot_span    f32
}

// rational_segment_coefficients multiplies the characteristic matrix by the
// point and weight matrices (Choi et al., "Matrix representation for NURBS
// curves and surfaces", equation 16; Bevy's private `coefficients`).
fn rational_segment_coefficients[P](p [4]P, w [4]f32, knot_span f32, char_matrix [4][4]f32) RationalSegment[P] {
	mut coeff := [4]P{}
	mut weight_coeff := [4]f32{}
	for i in 0 .. 4 {
		c := char_matrix[i]
		coeff[i] = vs_scale(p[0], c[0]) + vs_scale(p[1], c[1]) + vs_scale(p[2], c[2]) +
			vs_scale(p[3], c[3])
		weight_coeff[i] = w[0] * c[0] + w[1] * c[1] + w[2] * c[2] + w[3] * c[3]
	}
	return RationalSegment[P]{
		coeff:        coeff
		weight_coeff: weight_coeff
		knot_span:    knot_span
	}
}

// position evaluates the segment at `t`: point polynomial over weight
// polynomial, both by Horner's rule.
pub fn (s RationalSegment[P]) position(t f32) P {
	a, b, c, d := s.coeff[0], s.coeff[1], s.coeff[2], s.coeff[3]
	x, y, z, w := s.weight_coeff[0], s.weight_coeff[1], s.weight_coeff[2], s.weight_coeff[3]
	numerator := a + vs_scale(b + vs_scale(c + vs_scale(d, t), t), t)
	denominator := x + (y + (z + w * t) * t) * t
	return vs_div(numerator, denominator)
}

// velocity is the first derivative at `t`: `(N/D)' = N'/D - N D'/D²` (Choi
// et al., equation 19).
pub fn (s RationalSegment[P]) velocity(t f32) P {
	a, b, c, d := s.coeff[0], s.coeff[1], s.coeff[2], s.coeff[3]
	x, y, z, w := s.weight_coeff[0], s.weight_coeff[1], s.weight_coeff[2], s.weight_coeff[3]
	numerator := a + vs_scale(b + vs_scale(c + vs_scale(d, t), t), t)
	denominator := x + (y + (z + w * t) * t) * t
	numerator_derivative := b + vs_scale(vs_scale(c, 2) + vs_scale(vs_scale(d, 3), t), t)
	denominator_derivative := y + (z * 2 + w * 3 * t) * t
	return vs_div(numerator_derivative, denominator) - vs_scale(numerator, denominator_derivative / sq(denominator))
}

// acceleration is the second derivative at `t`: `N''/D - 2N'D'/D² +
// N(2D'²/D³ - D''/D²)` (Choi et al., equation 20, with the two misprints
// Bevy notes corrected).
pub fn (s RationalSegment[P]) acceleration(t f32) P {
	a, b, c, d := s.coeff[0], s.coeff[1], s.coeff[2], s.coeff[3]
	x, y, z, w := s.weight_coeff[0], s.weight_coeff[1], s.weight_coeff[2], s.weight_coeff[3]
	numerator := a + vs_scale(b + vs_scale(c + vs_scale(d, t), t), t)
	denominator := x + (y + (z + w * t) * t) * t
	numerator_derivative := b + vs_scale(vs_scale(c, 2) + vs_scale(vs_scale(d, 3), t), t)
	denominator_derivative := y + (z * 2 + w * 3 * t) * t
	numerator_second_derivative := vs_scale(c, 2) + vs_scale(vs_scale(d, 6), t)
	denominator_second_derivative := z * 2 + w * 6 * t
	d2 := sq(denominator)
	d3 := denominator * denominator * denominator
	return vs_div(numerator_second_derivative, denominator) + vs_scale(numerator_derivative,
		f32(-2) * denominator_derivative / d2) + vs_scale(numerator, -denominator_second_derivative / d2 +
		f32(2) * sq(denominator_derivative) / d3)
}

// domain is [0, 1] (Bevy's `Curve` impl).
pub fn (s RationalSegment[P]) domain() Interval {
	return interval_unit
}

// sample_unchecked is the position at `t`.
pub fn (s RationalSegment[P]) sample_unchecked(t f32) P {
	return s.position(t)
}

// --- RationalCurve ------------------------------------------------------------------

// RationalCurve is a sequence of rational segments laid end to end, each
// covering its knot span (Bevy's `RationalCurve`). It is never empty when
// built by a generator or `rational_curve_from_segments`. As `CubicCurve`, it
// stores the segments' fields; `segment(i)` and `segment_count()` give them.
pub struct RationalCurve[P] {
mut:
	coeffs        [][4]P
	weight_coeffs [][4]f32
	knot_spans    []f32
}

fn rational_curve_of[P](segments []RationalSegment[P]) RationalCurve[P] {
	mut c := RationalCurve[P]{}
	for s in segments {
		c.push_segment(s)
	}
	return c
}

// rational_curve_from_segments makes a curve from segments, or none if there
// are none (Bevy's `RationalCurve::from_segments`).
pub fn rational_curve_from_segments[P](segments []RationalSegment[P]) ?RationalCurve[P] {
	if segments.len == 0 {
		return none
	}
	return rational_curve_of(segments)
}

// position evaluates the curve at `t`.
pub fn (c RationalCurve[P]) position(t f32) P {
	s, u := c.segment_at_time(t)
	return s.position(u)
}

// velocity is the first derivative at `t`.
pub fn (c RationalCurve[P]) velocity(t f32) P {
	s, u := c.segment_at_time(t)
	return s.velocity(u)
}

// acceleration is the second derivative at `t`.
pub fn (c RationalCurve[P]) acceleration(t f32) P {
	s, u := c.segment_at_time(t)
	return s.acceleration(u)
}

// iter_uniformly returns `subdivisions + 1` evenly spaced times over the
// curve's length (private in Bevy).
fn (c RationalCurve[P]) iter_uniformly(subdivisions int) []f32 {
	step := c.length() / f32(subdivisions)
	mut out := []f32{cap: subdivisions + 1}
	for i in 0 .. subdivisions + 1 {
		out << f32(i) * step
	}
	return out
}

// iter_samples applies `sample_function` at `subdivisions + 1` evenly spaced
// times over the curve.
pub fn (c RationalCurve[P]) iter_samples(subdivisions int, sample_function fn (RationalCurve[P], f32) P) []P {
	mut out := []P{cap: subdivisions + 1}
	for t in c.iter_uniformly(subdivisions) {
		out << sample_function(c, t)
	}
	return out
}

// iter_positions samples the position at `subdivisions + 1` evenly spaced times.
pub fn (c RationalCurve[P]) iter_positions(subdivisions int) []P {
	mut out := []P{cap: subdivisions + 1}
	for t in c.iter_uniformly(subdivisions) {
		out << c.position(t)
	}
	return out
}

// iter_velocities samples the velocity at `subdivisions + 1` evenly spaced times.
pub fn (c RationalCurve[P]) iter_velocities(subdivisions int) []P {
	mut out := []P{cap: subdivisions + 1}
	for t in c.iter_uniformly(subdivisions) {
		out << c.velocity(t)
	}
	return out
}

// iter_accelerations samples the acceleration at `subdivisions + 1` evenly
// spaced times.
pub fn (c RationalCurve[P]) iter_accelerations(subdivisions int) []P {
	mut out := []P{cap: subdivisions + 1}
	for t in c.iter_uniformly(subdivisions) {
		out << c.acceleration(t)
	}
	return out
}

// segment_count is the number of segments (Bevy's `segments().len()`).
pub fn (c RationalCurve[P]) segment_count() int {
	return c.coeffs.len
}

// segment returns segment `i` (Bevy's `segments()[i]`); panics when out of
// range.
pub fn (c RationalCurve[P]) segment(i int) RationalSegment[P] {
	return RationalSegment[P]{
		coeff:        c.coeffs[i]
		weight_coeff: c.weight_coeffs[i]
		knot_span:    c.knot_spans[i]
	}
}

// push_segment appends a segment.
pub fn (mut c RationalCurve[P]) push_segment(segment RationalSegment[P]) {
	c.coeffs << segment.coeff
	c.weight_coeffs << segment.weight_coeff
	c.knot_spans << segment.knot_span
}

// extend appends segments (Bevy's `Extend` impl).
pub fn (mut c RationalCurve[P]) extend(segments []RationalSegment[P]) {
	for s in segments {
		c.push_segment(s)
	}
}

// segment_at_time finds the segment for `t` and the normalised time within
// it: t <= 0 is the first segment's start; past the end, the last segment's
// end (Bevy's private `segment`).
fn (c RationalCurve[P]) segment_at_time(t0 f32) (RationalSegment[P], f32) {
	mut t := t0
	if t <= 0 {
		return c.segment(0), f32(0)
	}
	if c.coeffs.len == 1 {
		return c.segment(0), t / c.knot_spans[0]
	}
	for i, span in c.knot_spans {
		if t < span {
			// Normalise to [0, 1] within the span (Choi et al. equations 6
			// and 16; Qin equation 3).
			return c.segment(i), t / span
		}
		t -= span
	}
	return c.segment(c.coeffs.len - 1), f32(1)
}

// length is the sum of the segments' knot spans: the curve's domain is
// [0, length].
pub fn (c RationalCurve[P]) length() f32 {
	mut sum := f32(0)
	for span in c.knot_spans {
		sum += span
	}
	return sum
}

// domain is [0, length] (Bevy's `Curve` impl); panics when the length is
// zero, as Bevy's `expect` does.
pub fn (c RationalCurve[P]) domain() Interval {
	return interval(0, c.length()) or {
		panic('RationalCurve is invalid because it has zero length')
	}
}

// sample_unchecked is the position at `t`.
pub fn (c RationalCurve[P]) sample_unchecked(t f32) P {
	return c.position(t)
}
