// Bevy crates/bevy_curve/src/lib.rs tests, same names and values. External
// (module main) so the adaptors read as they do for users:
// `curve.map(c, f)`. Calls inside `==`, `if x := …` guards, or with a `…!`
// argument give the type argument explicitly (`curve.sample[f32](…)`), for
// the V bug in curve/README.md. All 17 of lib.rs's tests are here
// (`resampling` and `uneven_resampling` since T11b).
module main

import volery.pkg.curve
import volery.pkg.math
import volery.pkg.math.ops

const tau = f32(6.28318530717958647692528676655900577)

fn approx(a f32, b f32, eps f32) bool {
	return ops.abs(a - b) <= eps
}

fn line(t f32) f32 {
	return t * 3.0 + 1.0
}

// lib.rs:1055 — any curve can be held as a `Curve[T]` interface value.
fn test_curve_can_be_made_into_an_object() {
	c := curve.constant_curve(curve.interval_unit, f64(42.0))
	obj := curve.Curve[f64](c)
	assert curve.sample(obj, 1.0)? == 42.0
	if _ := curve.sample[f64](obj, 2.0) {
		assert false
	}
}

// lib.rs:1064
fn test_constant_curves() {
	c := curve.constant_curve(curve.interval_everywhere, f32(5.0))
	assert c.sample_unchecked(-35.0) == 5.0

	b := curve.constant_curve(curve.interval_unit, true)
	assert b.sample_unchecked(2.0)
	if _ := curve.sample[bool](b, 2.0) {
		assert false
	}
}

// lib.rs:1074
fn test_function_curves() {
	c := curve.function_curve(curve.interval_everywhere, fn (t f32) f32 {
		return t * t
	})
	assert approx(c.sample_unchecked(2.0), 4.0, math.f32_epsilon)
	assert approx(c.sample_unchecked(-3.0), 9.0, math.f32_epsilon)

	l := curve.function_curve(curve.interval(0.0, math.f32_infinity)!, ops.log2)
	assert l.sample_unchecked(3.5) == ops.log2(3.5)
	x := l.sample_unchecked(-1.0)
	assert x != x
	if _ := curve.sample[f32](l, -1.0) {
		assert false
	}
}

// lib.rs:1086
fn test_linear_curve() {
	start := math.vec2_zero
	end := math.vec2(1.0, 2.0)
	c := curve.easing_curve(start, end, curve.ease(.linear))
	mid := (start + end).div_scalar(2.0)
	for pair in [curve.Pair[f32, math.Vec2]{0.0, start}, curve.Pair[f32, math.Vec2]{0.5, mid},
		curve.Pair[f32, math.Vec2]{1.0, end}] {
		assert c.sample_unchecked(pair.first).abs_diff_eq(pair.second, math.f32_epsilon)
	}
}

// lib.rs:1101
fn test_easing_curves_step() {
	start := math.vec2_zero
	end := math.vec2(1.0, 2.0)
	c := curve.easing_curve(start, end, curve.ease_steps(4, .end))
	mut cases := []curve.Pair[f32, math.Vec2]{}
	cases << curve.Pair[f32, math.Vec2]{0.0, start}
	cases << curve.Pair[f32, math.Vec2]{0.249, start}
	cases << curve.Pair[f32, math.Vec2]{0.250, math.vec2(0.25, 0.5)}
	cases << curve.Pair[f32, math.Vec2]{0.499, math.vec2(0.25, 0.5)}
	cases << curve.Pair[f32, math.Vec2]{0.500, math.vec2(0.5, 1.0)}
	cases << curve.Pair[f32, math.Vec2]{0.749, math.vec2(0.5, 1.0)}
	cases << curve.Pair[f32, math.Vec2]{0.750, math.vec2(0.75, 1.5)}
	cases << curve.Pair[f32, math.Vec2]{1.0, end}
	for pair in cases {
		assert c.sample_unchecked(pair.first).abs_diff_eq(pair.second, math.f32_epsilon), 't = ${pair.first}'
	}
}

// lib.rs:1123
fn test_easing_curves_quadratic() {
	start := math.vec2_zero
	end := math.vec2(1.0, 2.0)
	c := curve.easing_curve(start, end, curve.ease(.quadratic_in))
	mut cases := []curve.Pair[f32, math.Vec2]{}
	cases << curve.Pair[f32, math.Vec2]{0.0, start}
	cases << curve.Pair[f32, math.Vec2]{0.25, math.vec2(0.0625, 0.125)}
	cases << curve.Pair[f32, math.Vec2]{0.5, math.vec2(0.25, 0.5)}
	cases << curve.Pair[f32, math.Vec2]{1.0, end}
	for pair in cases {
		assert c.sample_unchecked(pair.first).abs_diff_eq(pair.second, math.f32_epsilon), 't = ${pair.first}'
	}
}

// easing.rs:256-326, the doc examples of `EasingCurve` and `EaseFunction`.
fn test_easing_doc_examples() {
	c := curve.easing_curve(f32(2.0), f32(4.0), curve.ease(.linear))
	if _ := curve.sample[f32](c, -1.0) {
		assert false
	}
	assert curve.sample[f32](c, 0.0)? == 2.0
	assert curve.sample[f32](c, 0.5)? == 3.0
	assert curve.sample[f32](c, 1.0)? == 4.0
	if _ := curve.sample[f32](c, 2.0) {
		assert false
	}
	for pair in [[f32(-1.0), 2.0]!, [f32(0.0), 2.0]!, [f32(0.5), 3.0]!, [f32(1.0), 4.0]!,
		[f32(2.0), 4.0]!] {
		assert curve.sample_clamped[f32](c, pair[0]) == pair[1]
	}

	v := curve.easing_curve(math.vec2(0.0, 4.0), math.vec2(2.0, 8.0), curve.ease(.linear))
	assert curve.sample_clamped[math.Vec2](v, 0.5) == math.vec2(1.0, 6.0)

	r := curve.easing_curve(math.rot2_degrees(10.0), math.rot2_degrees(20.0), curve.ease(.linear))
	half := curve.sample_clamped(r, 0.5)
	want := math.rot2_degrees(15.0)
	assert approx(half.cos, want.cos, math.f32_epsilon) && approx(half.sin, want.sin, math.f32_epsilon)

	f := curve.ease(.sine_in)
	g := curve.easing_curve(f32(0.0), f32(1.0), curve.ease(.sine_in))
	assert curve.sample[f32](f, 0.5)? == curve.sample[f32](g, 0.5)?

	s := curve.ease(.smooth_step)
	if _ := curve.sample[f32](s, -1.0) {
		assert false
	}
	assert curve.sample[f32](s, 0.0)? == 0.0
	assert curve.sample[f32](s, 0.5)? == 0.5
	assert curve.sample[f32](s, 1.0)? == 1.0
	assert curve.sample_clamped[f32](s, 2.0) == 1.0
}

// lib.rs:1145
fn test_mapping() {
	c := curve.function_curve(curve.interval_everywhere, fn (t f32) f32 {
		return t * 3.0 + 1.0
	})
	mapped := curve.map(c, fn (x f32) f32 {
		return x / 7.0
	})
	assert mapped.sample_unchecked(3.5) == (f32(3.5) * 3.0 + 1.0) / 7.0
	assert mapped.sample_unchecked(-1.0) == (f32(-1.0) * 3.0 + 1.0) / 7.0
	assert mapped.domain() == curve.interval_everywhere

	angle := curve.function_curve(curve.interval_unit, fn (t f32) f32 {
		return t * tau
	})
	rot := curve.map(angle, math.quat_from_rotation_z)
	assert rot.sample_unchecked(0.0) == math.quat_identity
	assert rot.sample_unchecked(1.0).is_near_identity()
	assert rot.domain() == curve.interval_unit
}

// lib.rs:1163
fn test_reverse() {
	c := curve.function_curve(curve.interval(0.0, 1.0)!, line)
	rev := curve.reverse(c)!
	assert curve.sample[f32](rev, -0.1) == none
	assert curve.sample(rev, 0.0)? == f32(1.0) * 3.0 + 1.0
	assert curve.sample(rev, 0.5)? == f32(0.5) * 3.0 + 1.0
	assert curve.sample(rev, 1.0)? == f32(0.0) * 3.0 + 1.0
	assert curve.sample[f32](rev, 1.1) == none

	c2 := curve.function_curve(curve.interval(-2.0, 1.0)!, line)
	rev2 := curve.reverse(c2)!
	assert curve.sample[f32](rev2, -2.1) == none
	assert curve.sample(rev2, -2.0)? == f32(1.0) * 3.0 + 1.0
	assert curve.sample(rev2, -0.5)? == f32(-0.5) * 3.0 + 1.0
	assert curve.sample(rev2, 1.0)? == f32(-2.0) * 3.0 + 1.0
	assert curve.sample[f32](rev2, 1.1) == none
}

// lib.rs:1182
fn test_repeat() {
	c := curve.function_curve(curve.interval(0.0, 1.0)!, line)
	mut r := curve.repeat(c, 1)!
	assert curve.sample[f32](r, -0.1) == none
	assert curve.sample(r, 0.0)? == f32(0.0) * 3.0 + 1.0
	assert curve.sample(r, 0.5)? == f32(0.5) * 3.0 + 1.0
	assert curve.sample(r, 0.99)? == f32(0.99) * 3.0 + 1.0
	assert curve.sample(r, 1.0)? == f32(1.0) * 3.0 + 1.0
	assert curve.sample(r, 1.01)? == f32(0.01) * 3.0 + 1.0
	assert curve.sample(r, 1.5)? == f32(0.5) * 3.0 + 1.0
	assert curve.sample(r, 1.99)? == f32(0.99) * 3.0 + 1.0
	assert curve.sample(r, 2.0)? == f32(1.0) * 3.0 + 1.0
	assert curve.sample[f32](r, 2.01) == none

	r = curve.repeat(c, 3)!
	assert curve.sample(r, 2.0)? == f32(1.0) * 3.0 + 1.0
	assert curve.sample(r, 3.0)? == f32(1.0) * 3.0 + 1.0
	assert curve.sample(r, 4.0)? == f32(1.0) * 3.0 + 1.0
	assert curve.sample[f32](r, 5.0) == none

	f := curve.forever(c)!
	assert curve.sample(f, -1.0)? == f32(1.0) * 3.0 + 1.0
	assert curve.sample(f, 2.0)? == f32(1.0) * 3.0 + 1.0
	assert curve.sample(f, 3.0)? == f32(1.0) * 3.0 + 1.0
	assert curve.sample(f, 4.0)? == f32(1.0) * 3.0 + 1.0
	assert curve.sample(f, 5.0)? == f32(1.0) * 3.0 + 1.0
}

// lib.rs:1211
fn test_ping_pong() {
	c := curve.function_curve(curve.interval(0.0, 1.0)!, line)
	pp := curve.ping_pong(c)!
	assert curve.sample[f32](pp, -0.1) == none
	assert curve.sample(pp, 0.0)? == f32(0.0) * 3.0 + 1.0
	assert curve.sample(pp, 0.5)? == f32(0.5) * 3.0 + 1.0
	assert curve.sample(pp, 1.0)? == f32(1.0) * 3.0 + 1.0
	assert curve.sample(pp, 1.5)? == f32(0.5) * 3.0 + 1.0
	assert curve.sample(pp, 2.0)? == f32(0.0) * 3.0 + 1.0
	assert curve.sample[f32](pp, 2.1) == none

	c2 := curve.function_curve(curve.interval(-2.0, 2.0)!, line)
	pp2 := curve.ping_pong(c2)!
	assert curve.sample[f32](pp2, -2.1) == none
	assert curve.sample(pp2, -2.0)? == f32(-2.0) * 3.0 + 1.0
	assert curve.sample(pp2, -0.5)? == f32(-0.5) * 3.0 + 1.0
	assert curve.sample(pp2, 2.0)? == f32(2.0) * 3.0 + 1.0
	assert curve.sample(pp2, 4.5)? == f32(-0.5) * 3.0 + 1.0
	assert curve.sample(pp2, 6.0)? == f32(-2.0) * 3.0 + 1.0
	assert curve.sample[f32](pp2, 6.1) == none
}

// lib.rs:1234
fn test_continue_chain() {
	first := curve.function_curve(curve.interval(0.0, 1.0)!, line)
	second := curve.function_curve(curve.interval(0.0, 1.0)!, fn (t f32) f32 {
		return t * t
	})
	c0 := curve.chain_continue(first, second)!
	assert curve.sample[f32](c0, -0.1) == none
	assert curve.sample(c0, 0.0)? == f32(0.0) * 3.0 + 1.0
	assert curve.sample(c0, 0.5)? == f32(0.5) * 3.0 + 1.0
	assert curve.sample(c0, 1.0)? == f32(1.0) * 3.0 + 1.0
	assert curve.sample(c0, 1.5)? == f32(1.0) * 3.0 + 1.0 + 0.25
	assert curve.sample(c0, 2.0)? == f32(1.0) * 3.0 + 1.0 + 1.0
	assert curve.sample[f32](c0, 2.1) == none
}

// lib.rs:1248
fn test_reparameterization() {
	c := curve.function_curve(curve.interval(1.0, math.f32_infinity)!, ops.log2)
	r := curve.reparametrize[f32](c, curve.interval(0.0, math.f32_infinity)!, ops.exp2)
	assert approx(r.sample_unchecked(3.5), 3.5, math.f32_epsilon)
	assert approx(r.sample_unchecked(100.0), 100.0, math.f32_epsilon)
	assert r.domain() == curve.interval(0.0, math.f32_infinity)!

	r2 := curve.reparametrize(c, curve.interval_unit, fn (t f32) f32 {
		return t + 1.0
	})
	assert approx(r2.sample_unchecked(0.0), 0.0, math.f32_epsilon)
	assert approx(r2.sample_unchecked(1.0), 1.0, math.f32_epsilon)
	assert r2.domain() == curve.interval_unit
}

// lib.rs:1267 — maps apply in order.
fn test_multiple_maps() {
	c := curve.function_curve(curve.interval_unit, ops.exp2)
	first := curve.map(c, ops.log2)
	second := curve.map(first, fn (x f32) f32 {
		return x * -2.0
	})
	assert approx(second.sample_unchecked(0.0), 0.0, math.f32_epsilon)
	assert approx(second.sample_unchecked(0.5), -1.0, math.f32_epsilon)
	assert approx(second.sample_unchecked(1.0), -2.0, math.f32_epsilon)
}

// lib.rs:1278 — reparametrizations apply in order.
fn test_multiple_reparams() {
	c := curve.function_curve(curve.interval_unit, ops.exp2)
	first := curve.reparametrize[f32](c, curve.interval(1.0, 2.0)!, ops.log2)
	second := curve.reparametrize(first, curve.interval_unit, fn (t f32) f32 {
		return t + 1.0
	})
	assert approx(second.sample_unchecked(0.0), 1.0, math.f32_epsilon)
	assert approx(second.sample_unchecked(0.5), 1.5, math.f32_epsilon)
	assert approx(second.sample_unchecked(1.0), 2.0, math.f32_epsilon)
}

// lib.rs:1288
fn test_resampling() {
	c := curve.function_curve(curve.interval(1.0, 4.0)!, ops.log2)

	// Need at least one segment to sample.
	if _ := curve.resample_auto[f32](c, 0) {
		assert false
	}

	// The values of a resampled curve should be very close at the sample
	// points. Because of denominators, it's not literally equal.
	resampled := curve.resample_auto[f32](c, 100)!
	for test_pt in c.domain().spaced_points(101)! {
		expected := c.sample_unchecked(test_pt)
		assert approx(resampled.sample_unchecked(test_pt), expected, 1e-6)
	}

	// Another example.
	c2 := curve.function_curve(curve.interval(0.0, tau)!, ops.cos)
	resampled2 := curve.resample_auto[f32](c2, 1000)!
	for test_pt in c2.domain().spaced_points(1001)! {
		expected := c2.sample_unchecked(test_pt)
		assert approx(resampled2.sample_unchecked(test_pt), expected, 1e-6)
	}
}

// lib.rs:1322
fn test_uneven_resampling() {
	c := curve.function_curve(curve.interval(0.0, math.f32_infinity)!, ops.exp)

	// Need at least two points to resample.
	if _ := curve.resample_uneven_auto[f32](c, [f32(1.0)]) {
		assert false
	}

	// Uneven sampling should produce literal equality at the sample points.
	mut sample_points := []f32{}
	for idx in 0 .. 100 {
		sample_points << f32(idx) * 0.1
	}
	resampled := curve.resample_uneven_auto[f32](c, sample_points)!
	for idx in 0 .. 100 {
		test_pt := f32(idx) * 0.1
		expected := c.sample_unchecked(test_pt)
		assert resampled.sample_unchecked(test_pt) == expected
	}
	assert approx(resampled.domain().start(), 0.0, math.f32_epsilon)
	assert approx(resampled.domain().end(), 9.9, 1e-6)

	// Another example.
	c2 := curve.function_curve(curve.interval(1.0, math.f32_infinity)!, ops.log2)
	mut points2 := []f32{}
	for idx in 0 .. 10 {
		points2 << ops.exp2(f32(idx))
	}
	resampled2 := curve.resample_uneven_auto[f32](c2, points2)!
	for idx in 0 .. 10 {
		test_pt := ops.exp2(f32(idx))
		expected := c2.sample_unchecked(test_pt)
		assert resampled2.sample_unchecked(test_pt) == expected
	}
	assert approx(resampled2.domain().start(), 1.0, math.f32_epsilon)
	assert approx(resampled2.domain().end(), 512.0, math.f32_epsilon)
}

// lib.rs:1356
fn test_sample_iterators() {
	times := [f32(-0.5), 0.0, 0.5, 1.0, 1.5]

	c := curve.function_curve(curve.interval_everywhere, line)
	ys := curve.sample_iter_unchecked(c, times)
	assert ys.len == 5
	assert ys[0] == f32(-0.5) * 3.0 + 1.0
	assert ys[1] == f32(0.0) * 3.0 + 1.0
	assert ys[2] == f32(0.5) * 3.0 + 1.0
	assert ys[3] == f32(1.0) * 3.0 + 1.0
	assert ys[4] == f32(1.5) * 3.0 + 1.0

	finite := curve.function_curve(curve.interval(0.0, 1.0)!, line)
	os := curve.sample_iter(finite, times)
	assert os.len == 5
	assert os[0] == none
	assert (os[1] or { -1 }) == f32(0.0) * 3.0 + 1.0
	assert (os[2] or { -1 }) == f32(0.5) * 3.0 + 1.0
	assert (os[3] or { -1 }) == f32(1.0) * 3.0 + 1.0
	assert os[4] == none

	cs := curve.sample_iter_clamped(finite, times)
	assert cs.len == 5
	assert cs[0] == f32(0.0) * 3.0 + 1.0
	assert cs[1] == f32(0.0) * 3.0 + 1.0
	assert cs[2] == f32(0.5) * 3.0 + 1.0
	assert cs[3] == f32(1.0) * 3.0 + 1.0
	assert cs[4] == f32(1.0) * 3.0 + 1.0
}

// --- not in Bevy: the other adaptors and the errors ----------------------------

fn test_sample_clamped() {
	c := curve.function_curve(curve.interval(0.0, 1.0)!, line)
	assert curve.sample_clamped[f32](c, -5) == 1.0
	assert curve.sample_clamped[f32](c, 0.5) == 2.5
	assert curve.sample_clamped[f32](c, 5) == 4.0
}

fn test_chain() {
	a := curve.function_curve(curve.interval(0.0, 1.0)!, line)
	b := curve.function_curve(curve.interval(10.0, 12.0)!, fn (t f32) f32 {
		return t
	})
	ch := curve.chain(a, b)!
	assert ch.domain() == curve.interval(0.0, 3.0)!
	assert curve.sample(ch, 1.0)? == 4.0 // still the first curve at its end
	assert curve.sample(ch, 1.5)? == 10.5
	assert curve.sample(ch, 3.0)? == 12.0
	assert curve.sample[f32](ch, 3.1) == none

	open_end := curve.function_curve(curve.interval(0.0, math.f32_infinity)!, line)
	curve.chain(open_end, a) or {
		assert err is curve.ChainError
		assert err.msg() == "The first curve's domain has an infinite end"
	}
	open_start := curve.function_curve(curve.interval(math.f32_neg_infinity, 0.0)!, line)
	curve.chain(a, open_start) or {
		assert err.msg() == "The second curve's domain has an infinite start"
	}
	curve.chain_continue(open_end, a) or { assert err is curve.ChainError }
}

fn test_graph_zip_flip() {
	a := curve.function_curve(curve.interval(0.0, 2.0)!, line)
	b := curve.function_curve(curve.interval(1.0, 3.0)!, fn (t f32) bool {
		return t > 1.5
	})
	g := curve.graph(a)
	p := curve.sample(g, 0.5)?
	assert p.first == 0.5 && p.second == 2.5

	z := curve.zip(a, b)!
	assert z.domain() == curve.interval(1.0, 2.0)!
	q := curve.sample(z, 2.0)?
	assert q.first == 7.0 && q.second
	outside := curve.sample(z, 0.5) // assigned first: see the README's V-bug note
	assert outside == none

	fl := curve.flip(z)
	r := fl.sample_unchecked(2.0)
	assert r.first && r.second == 7.0

	disjoint := curve.function_curve(curve.interval(5.0, 6.0)!, line)
	curve.zip(a, disjoint) or { assert err is curve.InvalidIntervalError }
}

fn test_reparametrize_linear_and_by_curve() {
	a := curve.function_curve(curve.interval(0.0, 2.0)!, line)
	lin := curve.reparametrize_linear[f32](a, curve.interval(10.0, 11.0)!)!
	assert lin.domain() == curve.interval(10.0, 11.0)!
	assert lin.sample_unchecked(10.0) == 1.0
	assert lin.sample_unchecked(10.5) == 4.0
	assert lin.sample_unchecked(11.0) == 7.0

	unbounded := curve.function_curve(curve.interval_everywhere, line)
	curve.reparametrize_linear(unbounded, curve.interval_unit) or {
		assert err is curve.LinearReparamError
		assert err.msg() == 'This curve has unbounded domain'
	}
	curve.reparametrize_linear(a, curve.interval_everywhere) or {
		assert err.msg() == 'The target interval for reparameterization is unbounded'
	}

	// Sample `a` at twice the time, over [0, 1].
	times := curve.function_curve(curve.interval_unit, fn (t f32) f32 {
		return 2 * t
	})
	by := curve.reparametrize_by_curve(a, times)
	assert by.domain() == curve.interval_unit
	assert by.sample_unchecked(1.0) == 7.0
}

fn test_samples() {
	a := curve.function_curve(curve.interval(0.0, 2.0)!, line)
	assert curve.samples(a, 3)! == [f32(1), 4, 7]
	curve.samples(a, 1) or {
		assert err is curve.ResamplingError
		if err is curve.ResamplingError {
			assert err.kind == .not_enough_samples
			assert err.count == 1
		}
	}
	unbounded := curve.function_curve(curve.interval_everywhere, line)
	curve.samples(unbounded, 4) or {
		assert err.msg() == 'Could not resample because this curve has unbounded domain'
	}
}

fn test_adaptor_errors() {
	unbounded := curve.function_curve(curve.interval(0.0, math.f32_infinity)!, line)
	curve.reverse(unbounded) or { assert err is curve.ReverseError }
	curve.repeat(unbounded, 2) or { assert err is curve.RepeatError }
	curve.forever(unbounded) or { assert err is curve.RepeatError }
	curve.ping_pong(unbounded) or { assert err is curve.PingPongError }
	// ping_pong needs only a finite end.
	left_open := curve.function_curve(curve.interval(math.f32_neg_infinity, 1.0)!, line)
	pp := curve.ping_pong(left_open)!
	assert curve.sample(pp, 1.5)? == line(0.5)
}

// Curves over the math vector types, chained and continued.
fn test_vector_curves() {
	start := math.vec2(0, 0)
	end := math.vec2(1, 2)
	seg := curve.function_curve(curve.interval_unit, fn [start, end] (t f32) math.Vec2 {
		return start.lerp(end, t)
	})
	up := curve.function_curve(curve.interval_unit, fn (t f32) math.Vec2 {
		return math.vec2(0, t)
	})
	c := curve.chain_continue(seg, up)!
	assert curve.sample(c, 2.0)? == math.vec2(1, 3)
	assert curve.samples(c, 3)! == [math.vec2(0, 0), math.vec2(1, 2), math.vec2(1, 3)]
}
