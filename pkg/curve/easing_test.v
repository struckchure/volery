// Bevy crates/bevy_curve/src/easing.rs tests (all 12, same names and
// values), plus tests of our own. Internal (module curve) because Bevy's use
// the crate-private `EaseFunction::eval` and `JumpAt::eval`.
module curve

import volery.pkg.math
import volery.pkg.math.ops

// easing.rs:1408
const monotonic_in_out_inout = [
	[ease(.quadratic_in), ease(.quadratic_out), ease(.quadratic_in_out)]!,
	[ease(.cubic_in), ease(.cubic_out), ease(.cubic_in_out)]!,
	[ease(.quartic_in), ease(.quartic_out), ease(.quartic_in_out)]!,
	[ease(.quintic_in), ease(.quintic_out), ease(.quintic_in_out)]!,
	[ease(.smooth_step_in), ease(.smooth_step_out), ease(.smooth_step)]!,
	[ease(.smoother_step_in), ease(.smoother_step_out), ease(.smoother_step)]!,
	[ease(.sine_in), ease(.sine_out), ease(.sine_in_out)]!,
	[ease(.circular_in), ease(.circular_out), ease(.circular_in_out)]!,
	[ease(.exponential_in), ease(.exponential_out), ease(.exponential_in_out)]!,
]

// easing.rs:1425: for easing functions a tiny eval(0) like 2.0e-28 does not
// matter, so the same error is allowed at both ends of the unit interval.
const tolerance = f32(1.0e-6)

fn approx_eq(a f32, b f32, eps f32) bool {
	return ops.abs(a - b) <= eps
}

// to_radians is Rust's `f32::to_radians`: `x * (PI / 180)` in f32.
fn to_radians(x f32) f32 {
	return x * fdiv(pi_f32, 180)
}

fn same_sample(a ?f32, b ?f32) bool {
	if x := a {
		if y := b {
			return x == y
		}
		return false
	}
	if _ := b {
		return false
	}
	return true
}

// easing.rs:1430
fn test_ease_functions_zero_to_one() {
	for group in monotonic_in_out_inout {
		for ef in group {
			start := ef.eval(0.0)
			assert 0.0 <= start && start <= tolerance, 'EaseFunction.${ef.kind}(0) was ${start}'
			finish := ef.eval(1.0)
			assert 1.0 - tolerance <= finish && finish <= 1.0, 'EaseFunction.${ef.kind}(1) was ${finish}'
		}
	}
}

// easing.rs:1447
fn test_ease_function_inout_deciles() {
	// convexity gives the comparisons against the input built-in tolerances
	for group in monotonic_in_out_inout {
		ef_in, ef_out, ef_inout := group[0], group[1], group[2]
		for x in [f32(0.1), 0.2, 0.3, 0.4] {
			y := ef_inout.eval(x)
			assert y < x, 'EaseFunction.${ef_inout.kind}(${x}) was ${y}'
			iny := ef_in.eval(2.0 * x) / 2.0
			assert y - tolerance <= iny && iny < y + tolerance, 'EaseFunction.${ef_inout.kind}(${x}) was ${y}, but ${ef_in.kind}(2 * ${x}) / 2 was ${iny}'
		}
		for x in [f32(0.6), 0.7, 0.8, 0.9] {
			y := ef_inout.eval(x)
			assert y > x, 'EaseFunction.${ef_inout.kind}(${x}) was ${y}'
			outy := ef_out.eval(2.0 * x - 1.0) / 2.0 + 0.5
			assert y - tolerance <= outy && outy < y + tolerance, 'EaseFunction.${ef_inout.kind}(${x}) was ${y}, but ${ef_out.kind}(2 * ${x} - 1) / 2 + ½ was ${outy}'
		}
	}
}

// easing.rs:1477
fn test_ease_function_midpoints() {
	for group in monotonic_in_out_inout {
		ef_in, ef_out, ef_inout := group[0], group[1], group[2]
		mid_in := ef_in.eval(0.5)
		assert mid_in < 0.5 - tolerance, 'EaseFunction.${ef_in.kind}(½) was ${mid_in}'
		mid_out := ef_out.eval(0.5)
		assert mid_out > 0.5 + tolerance, 'EaseFunction.${ef_out.kind}(½) was ${mid_out}'
		mid := ef_inout.eval(0.5)
		assert 0.5 - tolerance <= mid && mid <= 0.5 + tolerance, 'EaseFunction.${ef_inout.kind}(½) was ${mid}'
	}
}

// easing.rs:1500
fn test_ease_quats() {
	eps := math.f32_epsilon
	quat_start := math.quat_from_axis_angle(math.vec3_z, 0.0)
	quat_end := math.quat_from_axis_angle(math.vec3_z, to_radians(90.0))
	quat_curve := interpolating_curve_unbounded(quat_start, quat_end)

	assert sample(quat_curve, 0.0)?.abs_diff_eq(math.quat_from_axis_angle(math.vec3_z, 0.0), eps)
	for pair in [[f32(0.25), 22.5]!, [f32(0.5), 45.0]!, [f32(0.75), 67.5]!] {
		axis, angle := sample(quat_curve, pair[0])?.to_axis_angle()
		assert axis.abs_diff_eq(math.vec3_z, eps)
		assert approx_eq(angle, to_radians(pair[1]), eps)
	}
	assert sample(quat_curve, 1.0)?.abs_diff_eq(math.quat_from_axis_angle(math.vec3_z,
		to_radians(90.0)), eps)
}

fn iso2_approx(a math.Isometry2d, b math.Isometry2d, eps f32) bool {
	return approx_eq(a.rotation.cos, b.rotation.cos, eps)
		&& approx_eq(a.rotation.sin, b.rotation.sin, eps)
		&& a.translation.abs_diff_eq(b.translation, eps)
}

// easing.rs:1534
fn test_ease_isometries_2d() {
	angle := f32(90.0)
	iso_2d_start := math.isometry2d(math.vec2_zero, math.rot2_degrees(0.0))
	iso_2d_end := math.isometry2d(math.vec2_one, math.rot2_degrees(angle))
	iso_2d_curve := interpolating_curve_unbounded(iso_2d_start, iso_2d_end)
	for t in [f32(-1.0), 0.0, 0.5, 1.0, 2.0] {
		expected := math.isometry2d(math.vec2_one.mul_scalar(t), math.rot2_degrees(angle * t))
		assert iso2_approx(sample(iso_2d_curve, t)?, expected, math.f32_epsilon), 't = ${t}'
	}
}

// easing.rs:1550
fn test_ease_isometries_3d() {
	angle := to_radians(90.0)
	iso_3d_start := math.isometry3d(math.vec3a(0, 0, 0), math.quat_from_axis_angle(math.vec3_z,
		0.0))
	iso_3d_end := math.isometry3d(math.vec3a(1, 1, 1), math.quat_from_axis_angle(math.vec3_z,
		angle))
	iso_3d_curve := interpolating_curve_unbounded(iso_3d_start, iso_3d_end)
	for t in [f32(-1.0), 0.0, 0.5, 1.0, 2.0] {
		got := sample(iso_3d_curve, t)?
		eps := math.f32_epsilon
		assert got.translation.abs_diff_eq(math.vec3a(t, t, t), eps), 't = ${t}'
		assert got.rotation.abs_diff_eq(math.quat_from_axis_angle(math.vec3_z, angle * t), eps), 't = ${t}'
	}
}

fn check_jump_at(jump_at JumpAt, num_steps int, cases [][2]f32) {
	for c in cases {
		got := jump_at.eval(num_steps, c[0])
		assert approx_eq(got, c[1], math.f32_epsilon), '${jump_at}.eval(${num_steps}, ${c[0]}) was ${got}, expected ${c[1]}'
	}
}

// easing.rs:1566
fn test_jump_at_start() {
	check_jump_at(.start, 4, [[f32(0.0), 0.25]!, [f32(0.249), 0.25]!, [f32(0.25), 0.5]!,
		[f32(0.499), 0.5]!, [f32(0.5), 0.75]!, [f32(0.749), 0.75]!, [f32(0.75), 1.0]!,
		[f32(1.0), 1.0]!])
}

// easing.rs:1587
fn test_jump_at_end() {
	check_jump_at(.end, 4, [[f32(0.0), 0.0]!, [f32(0.249), 0.0]!, [f32(0.25), 0.25]!,
		[f32(0.499), 0.25]!, [f32(0.5), 0.5]!, [f32(0.749), 0.5]!, [f32(0.75), 0.75]!,
		[f32(0.999), 0.75]!, [f32(1.0), 1.0]!])
}

// easing.rs:1609
fn test_jump_at_none() {
	check_jump_at(.@none, 5, [[f32(0.0), 0.0]!, [f32(0.199), 0.0]!, [f32(0.2), 0.25]!,
		[f32(0.399), 0.25]!, [f32(0.4), 0.5]!, [f32(0.599), 0.5]!, [f32(0.6), 0.75]!,
		[f32(0.799), 0.75]!, [f32(0.8), 1.0]!, [f32(0.999), 1.0]!, [f32(1.0), 1.0]!])
}

// easing.rs:1633
fn test_jump_at_both() {
	check_jump_at(.both, 4, [[f32(0.0), 0.2]!, [f32(0.249), 0.2]!, [f32(0.25), 0.4]!,
		[f32(0.499), 0.4]!, [f32(0.5), 0.6]!, [f32(0.749), 0.6]!, [f32(0.75), 0.8]!,
		[f32(0.999), 0.8]!, [f32(1.0), 1.0]!])
}

// easing.rs:1655: the ways to build an ease function are equivalent.
fn test_ease_function_curve() {
	f0 := SmoothStepCurve{}
	f1 := ease(.smooth_step)
	f2 := easing_curve(f32(0.0), f32(1.0), ease(.smooth_step))

	assert f0.domain() == f1.domain()
	assert f0.domain() == f2.domain()

	for t in [f32(-1.0), -math.f32_min_positive, 0.0, 0.5, 1.0, 1.0 + math.f32_epsilon, 2.0] {
		assert same_sample(sample(f0, t), sample(f1, t)), 't = ${t}'
		assert same_sample(sample(f0, t), sample(f2, t)), 't = ${t}'
		assert sample_clamped(f0, t) == sample_clamped(f1, t), 't = ${t}'
		assert sample_clamped(f0, t) == sample_clamped(f2, t), 't = ${t}'
	}
}

fn check_same_curve(f1 Curve[f32], f2 Curve[f32], t f32) {
	assert same_sample(sample(f1, t), sample(f2, t)), 't = ${t}'
}

// easing.rs:1686: the unit structs match `EaseFunction` and are `Curve[f32]`.
fn test_unit_structs_match_function() {
	for t in [f32(-1.0), 0.0, 0.25, 0.5, 0.75, 1.0, 2.0] {
		check_same_curve(LinearCurve{}, ease(.linear), t)
		check_same_curve(QuadraticInCurve{}, ease(.quadratic_in), t)
		check_same_curve(QuadraticOutCurve{}, ease(.quadratic_out), t)
		check_same_curve(QuadraticInOutCurve{}, ease(.quadratic_in_out), t)
		check_same_curve(CubicInCurve{}, ease(.cubic_in), t)
		check_same_curve(CubicOutCurve{}, ease(.cubic_out), t)
		check_same_curve(CubicInOutCurve{}, ease(.cubic_in_out), t)
		check_same_curve(QuarticInCurve{}, ease(.quartic_in), t)
		check_same_curve(QuarticOutCurve{}, ease(.quartic_out), t)
		check_same_curve(QuarticInOutCurve{}, ease(.quartic_in_out), t)
		check_same_curve(QuinticInCurve{}, ease(.quintic_in), t)
		check_same_curve(QuinticOutCurve{}, ease(.quintic_out), t)
		check_same_curve(QuinticInOutCurve{}, ease(.quintic_in_out), t)
		check_same_curve(SmoothStepInCurve{}, ease(.smooth_step_in), t)
		check_same_curve(SmoothStepOutCurve{}, ease(.smooth_step_out), t)
		check_same_curve(SmoothStepCurve{}, ease(.smooth_step), t)
		check_same_curve(SmootherStepInCurve{}, ease(.smoother_step_in), t)
		check_same_curve(SmootherStepOutCurve{}, ease(.smoother_step_out), t)
		check_same_curve(SmootherStepCurve{}, ease(.smoother_step), t)
		check_same_curve(SineInCurve{}, ease(.sine_in), t)
		check_same_curve(SineOutCurve{}, ease(.sine_out), t)
		check_same_curve(SineInOutCurve{}, ease(.sine_in_out), t)
		check_same_curve(CircularInCurve{}, ease(.circular_in), t)
		check_same_curve(CircularOutCurve{}, ease(.circular_out), t)
		check_same_curve(CircularInOutCurve{}, ease(.circular_in_out), t)
		check_same_curve(ExponentialInCurve{}, ease(.exponential_in), t)
		check_same_curve(ExponentialOutCurve{}, ease(.exponential_out), t)
		check_same_curve(ExponentialInOutCurve{}, ease(.exponential_in_out), t)
		check_same_curve(ElasticInCurve{}, ease(.elastic_in), t)
		check_same_curve(ElasticOutCurve{}, ease(.elastic_out), t)
		check_same_curve(ElasticInOutCurve{}, ease(.elastic_in_out), t)
		check_same_curve(BackInCurve{}, ease(.back_in), t)
		check_same_curve(BackOutCurve{}, ease(.back_out), t)
		check_same_curve(BackInOutCurve{}, ease(.back_in_out), t)
		check_same_curve(BounceInCurve{}, ease(.bounce_in), t)
		check_same_curve(BounceOutCurve{}, ease(.bounce_out), t)
		check_same_curve(BounceInOutCurve{}, ease(.bounce_in_out), t)

		check_same_curve(StepsCurve{4, .start}, ease_steps(4, .start), t)

		check_same_curve(ElasticCurve{50.0}, ease_elastic(50.0), t)
	}
}

// --- our own ------------------------------------------------------------------

// Spec §3.5: `ExponentialIn` (and its relatives) is rescaled to hit exactly
// 0 and 1, which the unscaled `2^(10(t - 1))` misses.
fn test_exponential_hits_zero_and_one() {
	assert ef_exponential_in(0.0) == 0.0
	assert ef_exponential_in(1.0) == 1.0
	assert ef_exponential_out(0.0) == 0.0
	assert ef_exponential_out(1.0) == 1.0
	assert ef_exponential_in_out(0.0) == 0.0
	assert ef_exponential_in_out(1.0) == 1.0
}

// Every kind starts at 0 and ends at 1, within Bevy's test tolerance; the
// overshooting kinds too. Bevy's three `Elastic*` kinds miss by about 2^-10
// (`elastic_in(0)` is `-2^-10 * sin(-10.75 * 2π / 3)`), so they get 1e-3.
fn test_every_kind_starts_at_zero_and_ends_at_one() {
	kinds := [EaseKind.linear, .quadratic_in, .quadratic_out, .quadratic_in_out, .cubic_in, .cubic_out,
		.cubic_in_out, .quartic_in, .quartic_out, .quartic_in_out, .quintic_in, .quintic_out,
		.quintic_in_out, .smooth_step_in, .smooth_step_out, .smooth_step, .smoother_step_in,
		.smoother_step_out, .smoother_step, .sine_in, .sine_out, .sine_in_out, .circular_in,
		.circular_out, .circular_in_out, .exponential_in, .exponential_out, .exponential_in_out,
		.elastic_in, .elastic_out, .elastic_in_out, .back_in, .back_out, .back_in_out, .bounce_in,
		.bounce_out, .bounce_in_out]
	assert kinds.len == 37
	for k in kinds {
		e := ease(k)
		eps := if k in [.elastic_in, .elastic_out, .elastic_in_out] {
			f32(1.0e-3)
		} else {
			f32(1.0e-5)
		}
		assert approx_eq(e.eval(0.0), 0.0, eps), '${k}(0) was ${e.eval(0.0)}'
		assert approx_eq(e.eval(1.0), 1.0, eps), '${k}(1) was ${e.eval(1.0)}'
	}
	assert ease_steps(4, .end).eval(0.0) == 0.0
	assert ease_steps(4, .end).eval(1.0) == 1.0
	assert ease_elastic(50.0).eval(0.0) == 0.0
	assert ease_elastic(50.0).eval(1.0) == 1.0
}

// Bevy's `JumpAt` defaults to `End`; V's zero value matches.
fn test_jump_at_default_is_end() {
	assert StepsCurve{}.jump_at == .end
	assert EaseFunction{
		kind: .steps
	}.jump_at == .end
}

// Steps with no steps: Bevy clamps the step size to at least 1.
fn test_steps_zero() {
	assert ease_steps(0, .end).eval(0.5) == 0.0
	assert ease_steps(0, .start).eval(0.5) == 1.0
	assert ease_steps(1, .@none).eval(0.5) == 0.0
}

// `Quat` easing takes the shortest path: an `end` more than half a turn
// away is flipped first, so the curve passes through the short way round.
fn test_ease_quat_shortest_path() {
	start := math.quat_identity
	end := math.quat_from_axis_angle(math.vec3_z, to_radians(90.0)).neg()
	assert start.dot(end) < 0
	mid := interpolating_curve_unbounded(start, end).sample_unchecked(0.5)
	axis, angle := mid.to_axis_angle()
	assert axis.abs_diff_eq(math.vec3_z, math.f32_epsilon)
	assert approx_eq(angle, to_radians(45.0), 1.0e-6)
}

// Directions ease along great circles and stay unit length.
fn test_ease_directions() {
	d2 := interpolating_curve_unbounded(math.dir2_x, math.dir2_y)
	assert d2.sample_unchecked(0.0).abs_diff_eq(math.vec2_x, 1.0e-6)
	assert d2.sample_unchecked(1.0).abs_diff_eq(math.vec2_y, 1.0e-6)
	h := ops.sqrt(0.5)
	assert d2.sample_unchecked(0.5).abs_diff_eq(math.vec2(h, h), 1.0e-6)

	d3 := interpolating_curve_unbounded(math.dir3_x, math.dir3_y)
	assert d3.sample_unchecked(0.0).abs_diff_eq(math.vec3_x, 1.0e-6)
	assert d3.sample_unchecked(1.0).abs_diff_eq(math.vec3_y, 1.0e-6)
	assert d3.sample_unchecked(0.5).abs_diff_eq(math.vec3(h, h, 0), 1.0e-6)

	d3a := interpolating_curve_unbounded(math.dir3a_x, math.dir3a_z)
	assert d3a.sample_unchecked(0.5).as_vec3a().abs_diff_eq(math.vec3a(h, 0, h), 1.0e-6)
	assert approx_eq(d3a.sample_unchecked(0.3).as_vec3a().length(), 1.0, 1.0e-6)
}

// The vector types ease with `VectorSpace::lerp`, `a * (1 - t) + b * t`,
// beyond the ends too.
fn test_ease_vectors_unbounded() {
	v4 := interpolating_curve_unbounded(math.vec4(0, 0, 0, 0), math.vec4(1, 2, 3, 4))
	assert v4.domain() == interval_everywhere
	assert v4.sample_unchecked(2.0) == math.vec4(2, 4, 6, 8)
	v3 := interpolating_curve_unbounded(math.vec3(1, 1, 1), math.vec3(3, 3, 3))
	assert v3.sample_unchecked(-0.5) == math.vec3(0, 0, 0)
	f := interpolating_curve_unbounded(f32(2.0), f32(4.0))
	assert f.sample_unchecked(0.25) == 2.5
}
