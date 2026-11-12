// The curve types the adaptors build, and the two basic curves: Bevy's
// crates/bevy_curve/src/adaptors.rs. Each holds the curves it adapts as
// `Curve[T]` interface values (Bevy holds them by value as generic
// parameters) and, where needed, an `fn`. Build them with the functions in
// curve.v (`map`, `reverse`, …) and `constant_curve` / `function_curve`.
module curve

import volery.pkg.math.ops

// --- basic curves -----------------------------------------------------------------

// ConstantCurve has the same value everywhere in its domain (Bevy's
// `ConstantCurve`).
pub struct ConstantCurve[T] {
pub:
	domain Interval
	value  T
}

// constant_curve creates a curve with domain `domain` that always samples to
// `value`.
pub fn constant_curve[T](domain Interval, value T) ConstantCurve[T] {
	return ConstantCurve[T]{
		domain: domain
		value:  value
	}
}

// domain returns the curve's domain.
pub fn (c ConstantCurve[T]) domain() Interval {
	return c.domain
}

// sample_unchecked returns the constant value.
pub fn (c ConstantCurve[T]) sample_unchecked(t f32) T {
	return c.value
}

// FunctionCurve samples a function of the time over a fixed domain (Bevy's
// `FunctionCurve`).
pub struct FunctionCurve[T] {
pub:
	domain Interval
	f      fn (f32) T = unsafe { nil }
}

// function_curve creates a curve with domain `domain` whose sample at `t` is
// `f(t)`.
pub fn function_curve[T](domain Interval, f fn (f32) T) FunctionCurve[T] {
	return FunctionCurve[T]{
		domain: domain
		f:      f
	}
}

// domain returns the curve's domain.
pub fn (c FunctionCurve[T]) domain() Interval {
	return c.domain
}

// sample_unchecked returns `f(t)`.
pub fn (c FunctionCurve[T]) sample_unchecked(t f32) T {
	return c.f(t)
}

// --- adaptors ---------------------------------------------------------------------

// MapCurve maps the samples of another curve through a function (Bevy's
// `MapCurve`, made by `map`).
pub struct MapCurve[S, T] {
	preimage Curve[S]
	f        fn (S) T = unsafe { nil }
}

// domain returns the domain of the mapped curve.
pub fn (c MapCurve[S, T]) domain() Interval {
	return c.preimage.domain()
}

// sample_unchecked returns `f` of the mapped curve's sample.
pub fn (c MapCurve[S, T]) sample_unchecked(t f32) T {
	return c.f(c.preimage.sample_unchecked(t))
}

// ReparamCurve samples another curve at times given by a function (Bevy's
// `ReparamCurve`, made by `reparametrize`).
pub struct ReparamCurve[T] {
	domain Interval
	base   Curve[T]
	f      fn (f32) f32 = unsafe { nil }
}

// domain returns the domain given to `reparametrize`.
pub fn (c ReparamCurve[T]) domain() Interval {
	return c.domain
}

// sample_unchecked samples the base curve at `f(t)`.
pub fn (c ReparamCurve[T]) sample_unchecked(t f32) T {
	return c.base.sample_unchecked(c.f(t))
}

// LinearReparamCurve maps its domain linearly onto another curve's (Bevy's
// `LinearReparamCurve`, made by `reparametrize_linear`). Both domains are
// bounded.
pub struct LinearReparamCurve[T] {
	base       Curve[T]
	new_domain Interval
}

// domain returns the new domain.
pub fn (c LinearReparamCurve[T]) domain() Interval {
	return c.new_domain
}

// sample_unchecked maps `t` onto the base curve's domain and samples it.
pub fn (c LinearReparamCurve[T]) sample_unchecked(t f32) T {
	// Both domains are bounded by construction, so this cannot fail.
	m := c.new_domain.linear_map_to(c.base.domain()) or { panic(err) }
	return c.base.sample_unchecked(m.apply(t))
}

// CurveReparamCurve samples another curve at times given by a curve (Bevy's
// `CurveReparamCurve`, made by `reparametrize_by_curve`).
pub struct CurveReparamCurve[T] {
	base          Curve[T]
	reparam_curve Curve[f32]
}

// domain returns the domain of the reparametrizing curve.
pub fn (c CurveReparamCurve[T]) domain() Interval {
	return c.reparam_curve.domain()
}

// sample_unchecked samples the base curve at the reparametrizing curve's
// sample.
pub fn (c CurveReparamCurve[T]) sample_unchecked(t f32) T {
	sample_time := c.reparam_curve.sample_unchecked(t)
	return c.base.sample_unchecked(sample_time)
}

// GraphCurve pairs each sample time with the sample (Bevy's `GraphCurve`,
// made by `graph`).
pub struct GraphCurve[T] {
	base Curve[T]
}

// domain returns the base curve's domain.
pub fn (c GraphCurve[T]) domain() Interval {
	return c.base.domain()
}

// sample_unchecked returns `Pair{t, sample}`.
pub fn (c GraphCurve[T]) sample_unchecked(t f32) Pair[f32, T] {
	return Pair[f32, T]{t, c.base.sample_unchecked(t)}
}

// ZipCurve pairs the samples of two curves (Bevy's `ZipCurve`, made by
// `zip`).
pub struct ZipCurve[S, T] {
	domain Interval
	first  Curve[S]
	second Curve[T]
}

// domain returns the intersection of the two domains.
pub fn (c ZipCurve[S, T]) domain() Interval {
	return c.domain
}

// sample_unchecked returns `Pair{first sample, second sample}`.
pub fn (c ZipCurve[S, T]) sample_unchecked(t f32) Pair[S, T] {
	return Pair[S, T]{c.first.sample_unchecked(t), c.second.sample_unchecked(t)}
}

// ChainCurve plays one curve, then another moved to start where the first
// ends (Bevy's `ChainCurve`, made by `chain`).
pub struct ChainCurve[T] {
	first  Curve[T]
	second Curve[T]
}

// domain runs from the first curve's start for the sum of both lengths.
pub fn (c ChainCurve[T]) domain() Interval {
	// Valid by construction: the first domain is valid and the second
	// length cannot be NaN (it may be infinite).
	d := c.first.domain()
	return Interval{d.start, d.end + c.second.domain().length()}
}

// sample_unchecked samples the first curve up to its end, then the second.
pub fn (c ChainCurve[T]) sample_unchecked(t f32) T {
	first_end := c.first.domain().end
	if t > first_end {
		// `t - first_end` is the offset into the second curve's domain.
		return c.second.sample_unchecked(t - first_end + c.second.domain().start)
	}
	return c.first.sample_unchecked(t)
}

// ReverseCurve plays another curve backwards (Bevy's `ReverseCurve`, made by
// `reverse`). The domain is bounded.
pub struct ReverseCurve[T] {
	curve Curve[T]
}

// domain returns the reversed curve's domain.
pub fn (c ReverseCurve[T]) domain() Interval {
	return c.curve.domain()
}

// sample_unchecked samples the reversed curve at `end - (t - start)`.
pub fn (c ReverseCurve[T]) sample_unchecked(t f32) T {
	d := c.domain()
	return c.curve.sample_unchecked(d.end - (t - d.start))
}

// RepeatCurve plays another curve a fixed number of times (Bevy's
// `RepeatCurve`, made by `repeat`). The value at each seam is the repeated
// curve's value at its end.
pub struct RepeatCurve[T] {
	domain Interval
	curve  Curve[T]
}

// domain returns the extended domain.
pub fn (c RepeatCurve[T]) domain() Interval {
	return c.domain
}

// sample_unchecked samples the repeated curve at the matching time.
pub fn (c RepeatCurve[T]) sample_unchecked(t f32) T {
	return c.curve.sample_unchecked(cyclic_sample_time(c.curve.domain(), t))
}

// ForeverCurve repeats another curve without end (Bevy's `ForeverCurve`,
// made by `forever`).
pub struct ForeverCurve[T] {
	curve Curve[T]
}

// domain is the whole real line.
pub fn (c ForeverCurve[T]) domain() Interval {
	return interval_everywhere
}

// sample_unchecked samples the repeated curve at the matching time.
pub fn (c ForeverCurve[T]) sample_unchecked(t f32) T {
	return c.curve.sample_unchecked(cyclic_sample_time(c.curve.domain(), t))
}

// cyclic_sample_time maps `t` into the bounded domain `d` for repeating
// curves (Bevy's `base_curve_sample_time`): Euclidean remainder of
// `t - start` by the length, except that every seam after the start maps to
// the end.
fn cyclic_sample_time(d Interval, t f32) f32 {
	cyclic_t := ops.rem_euclid(t - d.start, d.length())
	if t != d.start && cyclic_t == 0 {
		return d.end
	}
	return d.start + cyclic_t
}

// PingPongCurve plays another curve forwards, then backwards (Bevy's
// `PingPongCurve`, made by `ping_pong`).
pub struct PingPongCurve[T] {
	curve Curve[T]
}

// domain runs from the curve's start for twice its length.
pub fn (c PingPongCurve[T]) domain() Interval {
	// Valid by construction, as for `ChainCurve`.
	d := c.curve.domain()
	return Interval{d.start, d.end + d.length()}
}

// sample_unchecked samples forwards up to the end, then mirrored about it.
pub fn (c PingPongCurve[T]) sample_unchecked(t f32) T {
	end := c.curve.domain().end
	final_t := if t > end { end * 2 - t } else { t }
	return c.curve.sample_unchecked(final_t)
}

// ContinuationCurve plays one curve, then another moved to start where the
// first ends and offset so the samples meet (Bevy's `ContinuationCurve`,
// made by `chain_continue`).
pub struct ContinuationCurve[T] {
	first  Curve[T]
	second Curve[T]
	// offset is cached so each sample costs one sample of one curve.
	offset T
}

// domain runs from the first curve's start for the sum of both lengths.
pub fn (c ContinuationCurve[T]) domain() Interval {
	d := c.first.domain()
	return Interval{d.start, d.end + c.second.domain().length()}
}

// sample_unchecked samples the first curve up to its end, then the second
// plus the offset.
pub fn (c ContinuationCurve[T]) sample_unchecked(t f32) T {
	first_end := c.first.domain().end
	if t > first_end {
		return c.second.sample_unchecked(t - first_end + c.second.domain().start) + c.offset
	}
	return c.first.sample_unchecked(t)
}

// FlipCurve swaps the outputs of a curve of pairs (made by `flip`; Bevy's
// `flip` returns a `MapCurve`).
pub struct FlipCurve[U, V] {
	base Curve[Pair[U, V]]
}

// domain returns the base curve's domain.
pub fn (c FlipCurve[U, V]) domain() Interval {
	return c.base.domain()
}

// sample_unchecked returns the base sample with its outputs swapped.
pub fn (c FlipCurve[U, V]) sample_unchecked(t f32) Pair[V, U] {
	p := c.base.sample_unchecked(t)
	return Pair[V, U]{p.second, p.first}
}
