// Bevy crates/bevy_curve/src/interval.rs tests (8), same names and values.
module curve

import volery.pkg.math
import volery.pkg.math.ops
import volery.pkg.math.libm

fn approx(a f32, b f32, eps f32) bool {
	return ops.abs(a - b) <= eps
}

// interval.rs:215
fn test_make_intervals() {
	if _ := interval(2.0, -1.0) {
		assert false, '[2, -1] should be invalid'
	}
	if _ := interval(-0.0, 0.0) {
		assert false, '[-0, 0] should be invalid'
	}
	interval(math.f32_neg_infinity, 15.5)!
	interval(-2.0, math.f32_infinity)!
	interval(math.f32_neg_infinity, math.f32_infinity)!
	if _ := interval(math.f32_infinity, math.f32_neg_infinity) {
		assert false
	}
	if _ := interval(-1.0, math.f32_nan) {
		assert false
	}
	if _ := interval(math.f32_nan, -42.0) {
		assert false
	}
	if _ := interval(math.f32_nan, math.f32_nan) {
		assert false
	}
	interval(0.0, 1.0)!
	// The error is Bevy's `InvalidIntervalError`.
	interval(1.0, 0.0) or {
		assert err is InvalidIntervalError
		assert err.msg() == 'The resulting interval would be invalid (empty or with a NaN endpoint)'
	}
}

// interval.rs:248
fn test_lengths() {
	mut ivl := interval(-5.0, 10.0)!
	assert ops.abs(ivl.length() - 15.0) <= math.f32_epsilon
	ivl = interval(5.0, 100.0)!
	assert ops.abs(ivl.length() - 95.0) <= math.f32_epsilon
	ivl = interval(0.0, math.f32_infinity)!
	assert ivl.length() == math.f32_infinity
	ivl = interval(math.f32_neg_infinity, 0.0)!
	assert ivl.length() == math.f32_infinity
	ivl = interval_everywhere
	assert ivl.length() == math.f32_infinity
}

// interval.rs:266
fn test_intersections() {
	ivl1 := interval(-1.0, 1.0)!
	ivl2 := interval(0.0, 2.0)!
	ivl3 := interval(-3.0, 0.0)!
	ivl4 := interval(0.0, math.f32_infinity)!
	ivl5 := interval(math.f32_neg_infinity, 0.0)!
	ivl6 := interval_everywhere

	assert ivl1.intersect(ivl2)! == interval_unit
	assert ivl1.intersect(ivl3)! == interval(-1.0, 0.0)!
	if _ := ivl2.intersect(ivl3) {
		assert false
	}
	assert ivl1.intersect(ivl4)! == interval_unit
	assert ivl1.intersect(ivl5)! == interval(-1.0, 0.0)!
	if _ := ivl4.intersect(ivl5) {
		assert false
	}
	assert ivl1.intersect(ivl6)! == ivl1
	assert ivl4.intersect(ivl6)! == ivl4
	assert ivl5.intersect(ivl6)! == ivl5
}

// interval.rs:290
fn test_containment() {
	mut ivl := interval_unit
	assert ivl.contains(0.0)
	assert ivl.contains(1.0)
	assert ivl.contains(0.5)
	assert !ivl.contains(-0.1)
	assert !ivl.contains(1.1)
	assert !ivl.contains(math.f32_nan)

	ivl = interval(3.0, math.f32_infinity)!
	assert ivl.contains(3.0)
	assert ivl.contains(2.0e5)
	assert ivl.contains(3.5e6)
	assert !ivl.contains(2.5)
	assert !ivl.contains(-1e5)
	assert !ivl.contains(math.f32_nan)
}

// interval.rs:309
fn test_interval_containment() {
	ivl := interval_unit
	assert ivl.contains_interval(interval(-0.0, 0.5)!)
	assert ivl.contains_interval(interval(0.5, 1.0)!)
	assert ivl.contains_interval(interval(0.25, 0.75)!)
	assert !ivl.contains_interval(interval(-0.25, 0.5)!)
	assert !ivl.contains_interval(interval(0.5, 1.25)!)
	assert !ivl.contains_interval(interval(0.25, math.f32_infinity)!)
	assert !ivl.contains_interval(interval(math.f32_neg_infinity, 0.75)!)

	big_ivl := interval(0.0, math.f32_infinity)!
	assert big_ivl.contains_interval(interval(0.0, 5.0)!)
	assert big_ivl.contains_interval(interval(0.0, math.f32_infinity)!)
	assert big_ivl.contains_interval(interval(1.0, 5.0)!)
	assert !big_ivl.contains_interval(interval(-1.0, math.f32_infinity)!)
	assert !big_ivl.contains_interval(interval(-2.0, 5.0)!)
}

// interval.rs:328
fn test_boundedness() {
	assert !interval_everywhere.is_bounded()
	assert interval(0.0, 3.5e5)!.is_bounded()
	assert !interval(-2.0, math.f32_infinity)!.is_bounded()
	assert !interval(math.f32_neg_infinity, 5.0)!.is_bounded()
}

// interval.rs:336
fn test_linear_maps() {
	mut ivl1 := interval(-3.0, 5.0)!
	mut ivl2 := interval_unit
	m := ivl1.linear_map_to(ivl2)!
	assert approx(m.apply(-3.0), 0.0, math.f32_epsilon)
	assert approx(m.apply(5.0), 1.0, math.f32_epsilon)
	assert approx(m.apply(1.0), 0.5, math.f32_epsilon)

	ivl1 = interval_unit
	ivl2 = interval_everywhere
	if _ := ivl1.linear_map_to(ivl2) {
		assert false
	}

	ivl1 = interval(math.f32_neg_infinity, -4.0)!
	ivl2 = interval_unit
	if _ := ivl1.linear_map_to(ivl2) {
		assert false
	}
}

// interval.rs:354
fn test_spaced_points() {
	mut ivl := interval(0.0, 50.0)!
	mut points := ivl.spaced_points(1)!
	assert approx(points[0], 0.0, math.f32_epsilon)
	assert points.len == 1
	points = ivl.spaced_points(2)!
	assert approx(points[0], 0.0, math.f32_epsilon)
	assert approx(points[1], 50.0, math.f32_epsilon)
	points = ivl.spaced_points(21)!
	mut step := ivl.length() / 20.0
	for index, point in points {
		expected := ivl.start() + step * f32(index)
		assert approx(point, expected, math.f32_epsilon)
	}

	ivl = interval(-21.0, 79.0)!
	points = ivl.spaced_points(10000)!
	step = ivl.length() / 9999.0
	for index, point in points {
		expected := ivl.start() + step * f32(index)
		assert approx(point, expected, math.f32_epsilon)
	}

	ivl = interval(-1.0, math.f32_infinity)!
	if _ := ivl.spaced_points(25) {
		assert false
	}
	ivl = interval(math.f32_neg_infinity, -25.0)!
	if _ := ivl.spaced_points(9) {
		assert false
	}
}

// Not in Bevy: zero points give an empty list, and the errors carry Bevy's
// messages.
fn test_spaced_points_zero_and_errors() {
	assert interval_unit.spaced_points(0)!.len == 0
	interval_everywhere.spaced_points(3) or {
		assert err is SpacedPointsError
		assert err.msg() == 'Cannot extract spaced points from an unbounded interval'
	}
	interval_everywhere.linear_map_to(interval_unit) or {
		assert err is LinearMapError
		assert err.msg() == 'The source interval is unbounded'
	}
}

// Not in Bevy: intersect orders the ends by IEEE 754 total order, so
// -0.0 < 0.0, as Rust's `f32::total_cmp` does.
fn test_intersect_uses_total_order() {
	a := interval(-1.0, -0.0)!
	b := interval(-2.0, 0.0)!
	r := a.intersect(b)!
	assert libm.f32_to_bits(r.end()) == 0x8000_0000 // -0.0, the smaller end
	assert r.start() == -1.0
	// clamp keeps NaN, as Rust's `f32::clamp` does.
	x := interval_unit.clamp(math.f32_nan)
	assert x != x
	assert interval_unit.clamp(-3) == 0
	assert interval_unit.clamp(3) == 1
}
