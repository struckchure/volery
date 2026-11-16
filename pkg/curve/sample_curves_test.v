// Bevy crates/bevy_curve/src/sample_curves.rs tests (3), same names, plus
// tests of our own for sampling, clamping, the automatic curves over vector
// and rotation types, `map_sample_times` and the errors. External (module
// main), as users call them. Bevy's two `reflect_*` tests check that the
// curves accept a named function, a closure and a function pointer (and
// reflect, which Volery does not do); here they build and sample each.
module main

import volery.pkg.curve
import volery.pkg.math
import volery.pkg.math.ops

fn approx(a f32, b f32, eps f32) bool {
	return ops.abs(a - b) <= eps
}

fn foo(x f32, y f32, t f32) f32 {
	return x + (y - x) * t // Bevy: `x.lerp(*y, t)`
}

// sample_curves.rs:379
fn test_reflect_sample_curve() {
	bar := fn (x f32, y f32, t f32) f32 {
		return x + (y - x) * t
	}
	baz := fn (x f32, y f32, t f32) f32 {
		return foo(x, y, t)
	}
	samples := [f32(0.0), 1.0, 2.0]
	for f in [foo, bar, baz] {
		c := curve.sample_curve(curve.interval_unit, samples, f)!
		assert c.sample_unchecked(0.75) == 1.5
	}
}

// sample_curves.rs:392
fn test_reflect_uneven_sample_curve() {
	bar := fn (x f32, y f32, t f32) f32 {
		return x + (y - x) * t
	}
	baz := fn (x f32, y f32, t f32) f32 {
		return foo(x, y, t)
	}
	keyframes := [curve.Pair[f32, f32]{0.0, 1.0}, curve.Pair[f32, f32]{1.0, 0.0},
		curve.Pair[f32, f32]{2.0, -1.0}]
	for f in [foo, bar, baz] {
		c := curve.uneven_sample_curve(keyframes, f)!
		assert c.sample_unchecked(1.5) == -0.5
	}
}

// sample_curves.rs:405 — Bevy checks that the closure's argument types are
// inferred from the samples; V anonymous functions declare theirs, so this
// checks that such a closure is accepted where a named function is.
fn test_infer_interp_arguments() {
	curve.sample_curve(curve.interval_unit, [f32(0.0), 1.0], fn (x f32, y f32, t f32) f32 {
		return x + (y - x) * t
	}) or { panic(err) }
	curve.uneven_sample_curve([curve.Pair[f32, f32]{0.1, 1.0}, curve.Pair[f32, f32]{1.0, 3.0}],
		fn (x f32, y f32, t f32) f32 {
			return x + (y - x) * t
		}) or { panic(err) }
}

// --- our own ----------------------------------------------------------------------

fn test_sample_curve_samples_and_clamps() {
	c := curve.sample_curve(curve.interval(0.0, 2.0)!, [f32(0.0), 10.0, 30.0], foo)!
	assert c.domain() == curve.interval(0.0, 2.0)!
	assert c.sample_unchecked(0.5) == 5.0
	assert c.sample_unchecked(1.5) == 20.0
	// Outside the domain the end samples come back (`sample_with` clamps).
	assert c.sample_unchecked(-3.0) == 0.0
	assert c.sample_unchecked(9.0) == 30.0
	assert c.sample_clamped(9.0) == 30.0
	// Through the Curve interface: `sample` returns none outside the domain.
	assert curve.sample[f32](c, 1.0)? == 10.0
	assert curve.sample[f32](c, 2.5) == none
	assert c.core().samples == [f32(0.0), 10.0, 30.0]

	if _ := curve.sample_curve(curve.interval_unit, [f32(1.0)], foo) {
		assert false
	} else {
		assert err is curve.EvenCoreError
		assert (err as curve.EvenCoreError).kind == .not_enough_samples
	}
}

fn test_sample_auto_curve_types() {
	f := curve.sample_auto_curve(curve.interval_unit, [f32(2.0), 4.0])!
	assert f.sample_unchecked(0.25) == 2.5

	v := curve.sample_auto_curve(curve.interval_unit, [math.vec2(0, 0), math.vec2(2, 4)])!
	assert v.sample_unchecked(0.5) == math.vec2(1, 2)

	// Rotations interpolate along the arc (`interpolate_stable` is slerp).
	r := curve.sample_auto_curve(curve.interval_unit, [math.rot2_degrees(0), math.rot2_degrees(90)])!
	assert approx(r.sample_unchecked(0.5).as_degrees(), 45.0, 1e-4)

	q := curve.sample_auto_curve(curve.interval_unit, [math.quat_identity,
		math.quat_from_rotation_z(f32(1.0))])!
	got := q.sample_unchecked(0.5)
	want := math.quat_from_rotation_z(f32(0.5))
	assert got.abs_diff_eq(want, 1e-6)
}

fn test_uneven_sample_curves() {
	keys := [curve.Pair[f32, f32]{0.0, 0.0}, curve.Pair[f32, f32]{1.0, 10.0},
		curve.Pair[f32, f32]{3.0, 30.0}]
	c := curve.uneven_sample_curve(keys, foo)!
	assert c.domain() == curve.interval(0.0, 3.0)!
	assert c.sample_unchecked(2.0) == 20.0
	assert c.sample_unchecked(-1.0) == 0.0
	assert c.sample_unchecked(4.0) == 30.0

	a := curve.uneven_sample_auto_curve(keys)!
	assert a.sample_unchecked(0.5) == 5.0
	assert a.core().times == [f32(0.0), 1.0, 3.0]

	// Moving the keyframe times stretches the curve.
	double := fn (t f32) f32 {
		return t * 2
	}
	s := c.map_sample_times(double)
	assert s.domain() == curve.interval(0.0, 6.0)!
	assert s.sample_unchecked(4.0) == 20.0
	sa := a.map_sample_times(double)
	assert sa.sample_unchecked(1.0) == 5.0

	if _ := curve.uneven_sample_auto_curve([curve.Pair[f32, f32]{1.0, 0.0}]) {
		assert false
	} else {
		assert err is curve.UnevenCoreError
	}
}

fn test_resample_explicit_and_errors() {
	c := curve.function_curve(curve.interval(0.0, 4.0)!, fn (t f32) f32 {
		return t * t
	})
	// Two segments: samples at 0, 2 and 4, joined by `foo`.
	r := curve.resample[f32](c, 2, foo)!
	assert r.core().samples == [f32(0.0), 4.0, 16.0]
	assert r.sample_unchecked(1.0) == 2.0

	u := curve.resample_uneven[f32](c, [f32(4.0), 1.0, 1.0, -1.0, 9.0, math.f32_nan], foo)!
	// Out-of-domain, non-finite and repeated times are dropped.
	assert u.core().times == [f32(1.0), 4.0]
	assert u.core().samples == [f32(1.0), 16.0]
	assert u.domain() == curve.interval(1.0, 4.0)!

	if _ := curve.resample[f32](c, 0, foo) {
		assert false
	} else {
		e := err as curve.ResamplingError
		assert e.kind == .not_enough_samples && e.count == 1
	}
	unbounded := curve.function_curve(curve.interval(0.0, math.f32_infinity)!, fn (t f32) f32 {
		return t
	})
	if _ := curve.resample_auto[f32](unbounded, 4) {
		assert false
	} else {
		assert (err as curve.ResamplingError).kind == .unbounded_domain
	}
	if _ := curve.resample_uneven[f32](c, [f32(2.0), 2.0], foo) {
		assert false
	} else {
		e := err as curve.ResamplingError
		assert e.kind == .not_enough_samples && e.count == 1
	}
}
