// Nonempty closed intervals of f32, possibly unbounded: Bevy's `Interval`
// (crates/bevy_curve/src/interval.rs), the domain of every curve.
module curve

import volery.pkg.math
import volery.pkg.math.libm

// Interval is a nonempty closed interval `[start, end]`, possibly unbounded
// in either direction, never empty and never with a NaN end (Bevy's
// `Interval`). Create one with `interval(start, end)`; the fields are private
// so every value keeps that invariant.
pub struct Interval {
	start f32
	end   f32
}

// interval_unit is `[0, 1]` (Bevy's `Interval::UNIT`).
pub const interval_unit = Interval{0, 1}

// interval_everywhere is the whole real line, `[-inf, inf]` (Bevy's
// `Interval::EVERYWHERE`).
pub const interval_everywhere = Interval{math.f32_neg_infinity, math.f32_infinity}

// InvalidIntervalError means an operation would have produced an empty
// interval or one with a NaN end (Bevy's `InvalidIntervalError`).
pub struct InvalidIntervalError {
	Error
}

// msg returns Bevy's message.
pub fn (e InvalidIntervalError) msg() string {
	return 'The resulting interval would be invalid (empty or with a NaN endpoint)'
}

// SpacedPointsError means spaced points were asked of an unbounded interval
// (Bevy's `SpacedPointsError`).
pub struct SpacedPointsError {
	Error
}

// msg returns Bevy's message.
pub fn (e SpacedPointsError) msg() string {
	return 'Cannot extract spaced points from an unbounded interval'
}

// LinearMapErrorKind says which interval was unbounded (Bevy's
// `LinearMapError` variants).
pub enum LinearMapErrorKind {
	source_unbounded // the source interval being mapped out of was unbounded
	target_unbounded // the target interval being mapped into was unbounded
}

// LinearMapError means a linear map between intervals could not be built
// because one of them is unbounded (Bevy's `LinearMapError`).
pub struct LinearMapError {
	Error
pub:
	kind LinearMapErrorKind
}

// msg returns Bevy's message for the error kind.
pub fn (e LinearMapError) msg() string {
	return match e.kind {
		.source_unbounded { 'The source interval is unbounded' }
		.target_unbounded { 'The target interval is unbounded' }
	}
}

// interval creates the interval `[start, end]`. It may be unbounded but not
// empty, so `start` must be less than `end`, and neither may be NaN; otherwise
// it returns an `InvalidIntervalError` (Bevy's `interval` and `Interval::new`).
pub fn interval(start f32, end f32) !Interval {
	if start >= end || start != start || end != end {
		return InvalidIntervalError{}
	}
	return Interval{start, end}
}

// start returns the start of the interval.
pub fn (i Interval) start() f32 {
	return i.start
}

// end returns the end of the interval.
pub fn (i Interval) end() f32 {
	return i.end
}

// intersect returns the intersection with `other`, or an
// `InvalidIntervalError` if it is empty. As in Bevy, the larger start and the
// smaller end are chosen by IEEE 754 total order (`f32::total_cmp`), so
// `-0.0 < 0.0`.
pub fn (i Interval) intersect(other Interval) !Interval {
	lower := if total_order_key(other.start) > total_order_key(i.start) {
		other.start
	} else {
		i.start
	}
	upper := if total_order_key(other.end) < total_order_key(i.end) { other.end } else { i.end }
	return interval(lower, upper)
}

// total_order_key maps an f32 to an integer whose order is IEEE 754's
// totalOrder, as Rust's `f32::total_cmp` does.
fn total_order_key(x f32) i32 {
	bits := i32(libm.f32_to_bits(x))
	return bits ^ i32(u32(bits >> 31) >> 1)
}

// length returns `end - start`, which may be infinite.
pub fn (i Interval) length() f32 {
	return i.end - i.start
}

// is_bounded reports whether both ends are finite (the length is finite).
pub fn (i Interval) is_bounded() bool {
	return is_finite(i.length())
}

// has_finite_start reports whether the start is finite.
pub fn (i Interval) has_finite_start() bool {
	return is_finite(i.start)
}

// has_finite_end reports whether the end is finite.
pub fn (i Interval) has_finite_end() bool {
	return is_finite(i.end)
}

// contains reports whether `item` lies in the interval (never true for NaN).
pub fn (i Interval) contains(item f32) bool {
	return i.start <= item && item <= i.end
}

// contains_interval reports whether `other` lies in this interval; every
// interval contains itself.
pub fn (i Interval) contains_interval(other Interval) bool {
	return i.start <= other.start && i.end >= other.end
}

// clamp clamps `value` to the interval; NaN stays NaN, as with Rust's
// `f32::clamp`.
pub fn (i Interval) clamp(value f32) f32 {
	if value < i.start {
		return i.start
	}
	if value > i.end {
		return i.end
	}
	return value
}

// spaced_points returns `points` equally spaced values from start to end, in
// increasing order: just the start for 1 point, none for 0. It returns a
// `SpacedPointsError` if the interval is unbounded. Bevy returns an iterator;
// this returns an array.
pub fn (i Interval) spaced_points(points int) ![]f32 {
	if !i.is_bounded() {
		return SpacedPointsError{}
	}
	if points < 2 {
		return if points == 1 { [i.start] } else { []f32{} }
	}
	step := i.length() / f32(points - 1)
	mut out := []f32{cap: points}
	for x in 0 .. points {
		out << i.start + f32(x) * step
	}
	return out
}

// LinearMap is the linear function that maps one bounded interval onto
// another, as returned by `linear_map_to`.
pub struct LinearMap {
	from_start f32
	to_start   f32
	scale      f32
}

// apply evaluates the map at `x`: `(x - start) * scale + other.start`, as in
// Bevy.
pub fn (m LinearMap) apply(x f32) f32 {
	return (x - m.from_start) * m.scale + m.to_start
}

// linear_map_to returns the linear function that maps this interval onto
// `other`, or a `LinearMapError` if either is unbounded. Bevy's is
// crate-private and returns a closure; this returns a small struct so
// adaptors can store it without allocating.
pub fn (i Interval) linear_map_to(other Interval) !LinearMap {
	if !i.is_bounded() {
		return LinearMapError{
			kind: .source_unbounded
		}
	}
	if !other.is_bounded() {
		return LinearMapError{
			kind: .target_unbounded
		}
	}
	return LinearMap{
		from_start: i.start
		to_start:   other.start
		scale:      other.length() / i.length()
	}
}

// str formats as `[start, end]`.
pub fn (i Interval) str() string {
	return '[${i.start}, ${i.end}]'
}

fn is_finite(x f32) bool {
	return x == x && x != math.f32_infinity && x != math.f32_neg_infinity
}
