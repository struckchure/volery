// Bevy crates/bevy_curve/src/cores.rs tests (3), same names and values, plus
// tests of our own for the constructors' errors and filtering, the timed
// data, `sample_with` and `map_sample_times`. Internal (module curve), as
// Bevy's tests are.
module curve

import volery.pkg.math
import volery.pkg.math.libm
import volery.pkg.math.ops

fn approx(a f32, b f32, eps f32) bool {
	return ops.abs(a - b) <= eps
}

// cores.rs:703 — `approx_abs_diff_eq` on the parameter with epsilon 1e-6.
fn approx_between[T](datum InterpolationDatum[T], start T, end T, p f32) bool {
	return datum.kind == .between && datum.a == start && datum.b == end && approx(datum.s, p, 1e-6)
}

fn is_left_tail[T](datum InterpolationDatum[T]) bool {
	return datum.kind == .left_tail
}

fn is_right_tail[T](datum InterpolationDatum[T]) bool {
	return datum.kind == .right_tail
}

fn is_exact[T](datum InterpolationDatum[T], target T) bool {
	return datum.kind == .exact && datum.a == target
}

// cores.rs:733
fn test_even_sample_interp() {
	// 11 entries -> 10 segments
	even_core := even_core[f32](interval(0.0, 1.0)!, [f32(0.0), 1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0,
		8.0, 9.0, 10.0]) or { panic('Failed to construct test core') }

	mut datum := even_core.sample_interp(-1.0)
	assert is_left_tail(datum)
	datum = even_core.sample_interp(0.0)
	assert is_left_tail(datum)
	datum = even_core.sample_interp(1.0)
	assert is_right_tail(datum)
	datum = even_core.sample_interp(2.0)
	assert is_right_tail(datum)

	datum = even_core.sample_interp(0.05)
	assert datum.kind == .between && datum.a == 0.0 && datum.b == 1.0, 'Sample did not lie in the correct subinterval'
	assert approx(datum.s, 0.5, f32(1.1920929e-07))

	datum = even_core.sample_interp(0.05)
	assert approx_between(datum, f32(0.0), 1.0, 0.5)
	datum = even_core.sample_interp(0.33)
	assert approx_between(datum, f32(3.0), 4.0, 0.3)
	datum = even_core.sample_interp(0.78)
	assert approx_between(datum, f32(7.0), 8.0, 0.8)

	datum = even_core.sample_interp(0.5)
	assert approx_between(datum, f32(4.0), 5.0, 1.0) || approx_between(datum, f32(5.0), 6.0, 0.0)
	datum = even_core.sample_interp(0.7)
	assert approx_between(datum, f32(6.0), 7.0, 1.0) || approx_between(datum, f32(7.0), 8.0, 0.0)
}

// cores.rs:770
fn test_uneven_sample_interp() {
	uneven_core := uneven_core([Pair[f32, f32]{0.0, 0.0}, Pair[f32, f32]{1.0, 3.0},
		Pair[f32, f32]{2.0, 9.0}, Pair[f32, f32]{4.0, 10.0}, Pair[f32, f32]{8.0, -5.0}]) or {
		panic('Failed to construct test core')
	}

	mut datum := uneven_core.sample_interp(-1.0)
	assert is_left_tail(datum)
	datum = uneven_core.sample_interp(0.0)
	assert is_exact(datum, f32(0.0))
	datum = uneven_core.sample_interp(8.0)
	assert is_exact(datum, f32(-5.0))
	datum = uneven_core.sample_interp(9.0)
	assert is_right_tail(datum)

	datum = uneven_core.sample_interp(0.5)
	assert approx_between(datum, f32(0.0), 3.0, 0.5)
	datum = uneven_core.sample_interp(2.5)
	assert approx_between(datum, f32(9.0), 10.0, 0.25)
	datum = uneven_core.sample_interp(7.0)
	assert approx_between(datum, f32(10.0), -5.0, 0.75)

	datum = uneven_core.sample_interp(2.0)
	assert is_exact(datum, f32(9.0))
	datum = uneven_core.sample_interp(4.0)
	assert is_exact(datum, f32(10.0))
}

// cores.rs:803
fn test_chunked_uneven_sample_interp() {
	core := chunked_uneven_core([f32(0.0), 2.0, 8.0], [f32(0.0), 1.0, 2.0, 3.0, 4.0, 5.0],
		2) or { panic('Failed to construct test core') }

	mut datum := core.sample_interp(-1.0)
	assert is_left_tail(datum)
	datum = core.sample_interp(0.0)
	assert is_exact(datum, [f32(0.0), 1.0])
	datum = core.sample_interp(8.0)
	assert is_exact(datum, [f32(4.0), 5.0])
	datum = core.sample_interp(10.0)
	assert is_right_tail(datum)

	datum = core.sample_interp(1.0)
	assert approx_between(datum, [f32(0.0), 1.0], [f32(2.0), 3.0], 0.5)
	datum = core.sample_interp(3.0)
	assert approx_between(datum, [f32(2.0), 3.0], [f32(4.0), 5.0], f32(1.0) / 6.0)

	datum = core.sample_interp(2.0)
	assert is_exact(datum, [f32(2.0), 3.0])
}

// --- our own ----------------------------------------------------------------------

fn lerp_f32(a f32, b f32, t f32) f32 {
	return a + (b - a) * t
}

fn step_f32(a f32, _ f32, _ f32) f32 {
	return a
}

fn test_even_core_errors() {
	if _ := even_core[f32](interval_unit, [f32(1.0)]) {
		assert false
	} else {
		assert err is EvenCoreError
		e := err as EvenCoreError
		assert e.kind == .not_enough_samples
		assert e.samples == 1
		assert e.msg() == 'Need at least two samples to create an EvenCore, but 1 were provided'
	}
	if _ := even_core[f32](interval(0.0, math.f32_infinity)!, [f32(1.0), 2.0]) {
		assert false
	} else {
		e := err as EvenCoreError
		assert e.kind == .unbounded_domain
		assert e.msg() == 'Cannot create an EvenCore over an unbounded domain'
	}
	// The samples are copied, so the caller's array can change afterwards.
	mut s := [f32(1.0), 2.0]
	c := even_core[f32](interval_unit, s)!
	s[0] = 99
	assert c.samples[0] == 1.0
	assert c.domain() == interval_unit
}

fn test_even_core_sample_with_and_timed() {
	c := even_core[f32](interval(1.0, 3.0)!, [f32(0.0), 10.0, 20.0])!
	// Clamped implicitly at both ends; interpolated inside.
	assert c.sample_with(0.0, lerp_f32) == 0.0
	assert c.sample_with(5.0, lerp_f32) == 20.0
	assert c.sample_with(1.5, lerp_f32) == 5.0
	assert c.sample_with(2.5, step_f32) == 10.0

	mut d := c.sample_interp_timed(1.5)
	assert d.kind == .between
	assert d.a == Pair[f32, f32]{1.0, 0.0}
	assert d.b == Pair[f32, f32]{2.0, 10.0}
	assert d.s == 0.5
	d = c.sample_interp_timed(-4.0)
	assert d.kind == .left_tail && d.a == Pair[f32, f32]{1.0, 0.0}
	d = c.sample_interp_timed(3.0)
	assert d.kind == .right_tail && d.a == Pair[f32, f32]{3.0, 20.0}
}

fn test_even_interp() {
	d := even_interp(interval(0.0, 4.0)!, 5, 2.5)
	assert d.kind == .between && d.a == 2 && d.b == 3 && d.s == 0.5
	// An inner sample time is `Between` with fraction 0, as in Bevy.
	e := even_interp(interval(0.0, 4.0)!, 5, 2.0)
	assert e.kind == .between && e.a == 2 && e.b == 3 && e.s == 0.0
}

fn test_uneven_core_filters_sorts_dedups() {
	c := uneven_core([Pair[f32, f32]{3.0, 30.0}, Pair[f32, f32]{math.f32_nan, -1.0},
		Pair[f32, f32]{1.0, 10.0}, Pair[f32, f32]{math.f32_infinity, -2.0}, Pair[f32, f32]{3.0, 31.0},
		Pair[f32, f32]{2.0, 20.0}])!
	assert c.times == [f32(1.0), 2.0, 3.0]
	// The first pair given for a repeated time is kept.
	assert c.samples == [f32(10.0), 20.0, 30.0]
	assert c.domain() == interval(1.0, 3.0)!

	// -0.0 sorts before 0.0 (`total_cmp`) and `dedup` treats them as equal.
	z := uneven_core([Pair[f32, f32]{0.0, 1.0}, Pair[f32, f32]{-0.0, 2.0}, Pair[f32, f32]{1.0, 3.0}])!
	assert z.times.len == 2
	assert libm.f32_to_bits(z.times[0]) == libm.f32_to_bits(f32(-0.0))
	assert z.samples == [f32(2.0), 3.0]

	if _ := uneven_core([Pair[f32, f32]{1.0, 1.0}, Pair[f32, f32]{1.0, 2.0},
		Pair[f32, f32]{math.f32_nan, 3.0}])
	{
		assert false
	} else {
		e := err as UnevenCoreError
		assert e.samples == 1
		assert e.msg() == 'Need at least two unique samples to create an UnevenCore, but 1 were provided'
	}
}

fn test_uneven_core_sample_with_and_timed() {
	c := uneven_core([Pair[f32, f32]{0.0, 0.0}, Pair[f32, f32]{4.0, 8.0}])!
	assert c.sample_with(1.0, lerp_f32) == 2.0
	assert c.sample_with(-1.0, lerp_f32) == 0.0
	assert c.sample_with(9.0, lerp_f32) == 8.0
	d := c.sample_interp_timed(1.0)
	assert d.kind == .between && d.a == Pair[f32, f32]{0.0, 0.0} && d.b == Pair[f32, f32]{4.0, 8.0}
	assert d.s == 0.25
	e := c.sample_interp_timed(4.0)
	assert e.kind == .exact && e.a == Pair[f32, f32]{4.0, 8.0}
}

fn test_uneven_core_map_sample_times() {
	c := uneven_core([Pair[f32, f32]{0.0, 0.0}, Pair[f32, f32]{1.0, 1.0}, Pair[f32, f32]{2.0, 2.0}])!
	// Reversing the times re-sorts the keyframes.
	r := c.map_sample_times(fn (t f32) f32 {
		return -t
	})
	assert r.times == [f32(-2.0), -1.0, -0.0]
	assert r.samples == [f32(2.0), 1.0, 0.0]
	// A non-injective map loses keyframes: the first of each time stays.
	f := c.map_sample_times(fn (t f32) f32 {
		return if t < 1.5 { f32(0) } else { f32(1) }
	})
	assert f.times == [f32(0.0), 1.0]
	assert f.samples == [f32(0.0), 2.0]
}

fn test_chunked_uneven_core_errors_and_width() {
	if _ := chunked_uneven_core([f32(0.0), 1.0], [f32(1.0), 2.0], 0) {
		assert false
	} else {
		e := err as ChunkedUnevenCoreError
		assert e.kind == .zero_width
		assert e.msg() == 'Chunk width must be at least 1'
	}
	if _ := chunked_uneven_core([f32(0.0), math.f32_nan, 0.0], [f32(1.0)], 1) {
		assert false
	} else {
		e := err as ChunkedUnevenCoreError
		assert e.kind == .not_enough_samples && e.samples == 1
		assert e.msg() == 'Need at least two unique samples to create a ChunkedUnevenCore, but 1 were provided'
	}
	if _ := chunked_uneven_core([f32(0.0), 1.0], [f32(1.0), 2.0, 3.0], 2) {
		assert false
	} else {
		e := err as ChunkedUnevenCoreError
		assert e.kind == .mismatched_lengths && e.expected == 4 && e.actual == 3
		assert e.msg() == 'Expected 4 total values based on width, but 3 were provided'
	}

	c := chunked_uneven_core_width_inferred([f32(2.0), 0.0, 1.0], [f32(0), 1, 2, 3, 4, 5])!
	// Times are sorted; values stay in the order given, as in Bevy.
	assert c.times == [f32(0.0), 1.0, 2.0]
	assert c.width() == 2
	assert c.domain() == interval(0.0, 2.0)!
	t := c.sample_interp_timed(0.5)
	assert t.kind == .between
	assert t.a.first == 0.0 && t.a.second == [f32(0), 1]
	assert t.b.first == 1.0 && t.b.second == [f32(2), 3]
	assert t.s == 0.5

	if _ := chunked_uneven_core_width_inferred([f32(0.0), 1.0, 2.0], [f32(1.0), 2.0]) {
		assert false
	} else {
		e := err as ChunkedUnevenCoreError
		assert e.kind == .non_divisible_lengths && e.values_len == 2 && e.times_len == 3
		assert e.msg() == 'The length of the list of values (2) was not divisible by that of the list of times (3)'
	}
	if _ := chunked_uneven_core_width_inferred([f32(0.0), 1.0], []f32{}) {
		assert false
	} else {
		assert (err as ChunkedUnevenCoreError).kind == .zero_width
	}
	if _ := chunked_uneven_core_width_inferred([f32(0.0)], [f32(1.0)]) {
		assert false
	} else {
		assert (err as ChunkedUnevenCoreError).kind == .not_enough_samples
	}
}

fn test_interpolation_datum_map() {
	d := InterpolationDatum[int]{
		kind: .between
		a:    1
		b:    2
		s:    0.25
	}
	m := d.map[string](fn (i int) string {
		return 'x${i}'
	})
	assert m.kind == .between && m.a == 'x1' && m.b == 'x2' && m.s == 0.25
	e := datum_index(.exact, 3).map[f32](fn (i int) f32 {
		return f32(i) * 2
	})
	assert e.kind == .exact && e.a == 6.0
}

fn test_total_order_key() {
	// Rust's `f32::total_cmp`: -NaN < -inf < -1 < -0 < 0 < 1 < inf < NaN.
	vals := [-math.f32_nan, math.f32_neg_infinity, f32(-1.0), f32(-0.0), f32(0.0), f32(1.0),
		math.f32_infinity, math.f32_nan]
	for i in 0 .. vals.len - 1 {
		assert total_key(vals[i]) < total_key(vals[i + 1]), '${i}'
	}
}
