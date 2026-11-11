// The `Curve[T]` interface and the functions over it: Bevy's `Curve` and
// `CurveExt` traits (crates/bevy_curve/src/lib.rs). Conventions:
// curve/README.md.
//
// A curve is any value with a domain and a way to sample it:
//
//	struct ExponentialCurve {
//		exponent f32
//	}
//
//	fn (c ExponentialCurve) domain() curve.Interval {
//		return curve.interval_everywhere
//	}
//
//	fn (c ExponentialCurve) sample_unchecked(t f32) f32 {
//		return ops.exp(c.exponent * t)
//	}
//
// Everything else is a generic function taking a `Curve[T]`:
// `curve.sample(c, t)`, `curve.map(c, f)`, `curve.reverse(c)!`, ….
// V infers the type arguments from the curve.
module curve

// Curve is a value of type T parametrized over an interval of f32 (Bevy's
// `Curve<T>`).
pub interface Curve[T] {
	// domain is the interval over which the curve can be sampled.
	domain() Interval
	// sample_unchecked samples at `t`, which should lie in the domain;
	// outside it the result is unspecified (it may extrapolate or be
	// nonsense).
	sample_unchecked(t f32) T
}

// Pair holds the two outputs of a `zip` or `graph` curve (Rust's tuple
// `(A, B)`).
pub struct Pair[A, B] {
pub:
	first  A
	second B
}

// --- sampling -----------------------------------------------------------------

// sample samples `c` at `t`, or returns none when `t` is outside its domain.
pub fn sample[T](c Curve[T], t f32) ?T {
	if c.domain().contains(t) {
		return c.sample_unchecked(t)
	}
	return none
}

// sample_clamped samples `c` at `t` clamped to its domain.
pub fn sample_clamped[T](c Curve[T], t f32) T {
	return c.sample_unchecked(c.domain().clamp(t))
}

// sample_iter samples `c` at each time in `times`, in order, with none for
// times outside the domain. Bevy returns an iterator; this returns an array.
pub fn sample_iter[T](c Curve[T], times []f32) []?T {
	mut out := []?T{cap: times.len}
	for t in times {
		if c.domain().contains(t) {
			out << c.sample_unchecked(t)
		} else {
			out << none
		}
	}
	return out
}

// sample_iter_unchecked samples `c` at each time in `times`, in order.
pub fn sample_iter_unchecked[T](c Curve[T], times []f32) []T {
	mut out := []T{cap: times.len}
	for t in times {
		out << c.sample_unchecked(t)
	}
	return out
}

// sample_iter_clamped samples `c` at each time in `times` clamped to its
// domain, in order.
pub fn sample_iter_clamped[T](c Curve[T], times []f32) []T {
	mut out := []T{cap: times.len}
	for t in times {
		out << c.sample_unchecked(c.domain().clamp(t))
	}
	return out
}

// samples returns `count` evenly spaced samples over the domain of `c`, or a
// `ResamplingError` if `count` is less than 2 or the domain is unbounded.
pub fn samples[T](c Curve[T], count int) ![]T {
	if count < 2 {
		return ResamplingError{
			kind:  .not_enough_samples
			count: count
		}
	}
	if !c.domain().is_bounded() {
		return ResamplingError{
			kind: .unbounded_domain
		}
	}
	times := c.domain().spaced_points(count)!
	return sample_iter_unchecked(c, times)
}

// --- adaptors (Bevy's `CurveExt`) ---------------------------------------------

// map returns the curve whose sample at `t` is `f` of the sample of `c` at
// `t`. Call it as `curve.map(c, f)`: inside module `curve` a bare `map(` is
// read as V's map type.
pub fn map[S, T](c Curve[S], f fn (S) T) MapCurve[S, T] {
	return MapCurve[S, T]{
		preimage: c
		f:        f
	}
}

// reparametrize returns the curve with domain `domain` whose sample at `t`
// is the sample of `c` at `f(t)`; `f` should take `domain` into the domain of
// `c`. To stretch `[0, 1]` to `[0, 2]`, `f` divides by 2.
pub fn reparametrize[T](c Curve[T], domain Interval, f fn (f32) f32) ReparamCurve[T] {
	return ReparamCurve[T]{
		domain: domain
		base:   c
		f:      f
	}
}

// reparametrize_linear maps the domain of `c` linearly onto `domain`. Both
// must be bounded; otherwise it returns a `LinearReparamError`.
pub fn reparametrize_linear[T](c Curve[T], domain Interval) !LinearReparamCurve[T] {
	if !c.domain().is_bounded() {
		return LinearReparamError{
			kind: .source_curve_unbounded
		}
	}
	if !domain.is_bounded() {
		return LinearReparamError{
			kind: .target_interval_unbounded
		}
	}
	return LinearReparamCurve[T]{
		base:       c
		new_domain: domain
	}
}

// reparametrize_by_curve returns the curve whose sample at `t` is the sample
// of `c` at the time `other` gives for `t`; its domain is `other`'s.
pub fn reparametrize_by_curve[T](c Curve[T], other Curve[f32]) CurveReparamCurve[T] {
	return CurveReparamCurve[T]{
		base:          c
		reparam_curve: other
	}
}

// graph returns the curve whose sample at `t` is `Pair{t, sample of c at t}`.
pub fn graph[T](c Curve[T]) GraphCurve[T] {
	return GraphCurve[T]{
		base: c
	}
}

// zip returns the curve whose sample at `t` is `Pair{c at t, other at t}`,
// over the intersection of their domains; an empty intersection returns an
// `InvalidIntervalError`.
pub fn zip[S, T](c Curve[S], other Curve[T]) !ZipCurve[S, T] {
	domain := c.domain().intersect(other.domain())!
	return ZipCurve[S, T]{
		domain: domain
		first:  c
		second: other
	}
}

// chain returns `c` followed by `other`, with `other`'s domain moved to start
// where `c`'s ends. `c` needs a finite end and `other` a finite start;
// otherwise it returns a `ChainError`.
pub fn chain[T](c Curve[T], other Curve[T]) !ChainCurve[T] {
	if !c.domain().has_finite_end() {
		return ChainError{
			kind: .first_end_infinite
		}
	}
	if !other.domain().has_finite_start() {
		return ChainError{
			kind: .second_start_infinite
		}
	}
	return ChainCurve[T]{
		first:  c
		second: other
	}
}

// reverse returns `c` played backwards over the same domain. The domain must
// be bounded; otherwise it returns a `ReverseError`.
pub fn reverse[T](c Curve[T]) !ReverseCurve[T] {
	if !c.domain().is_bounded() {
		return ReverseError{}
	}
	return ReverseCurve[T]{
		curve: c
	}
}

// repeat returns `c` played `count + 1` times, over a domain `count + 1`
// times as long. The value at each seam is the value at the end of `c`. The
// domain must be bounded; otherwise it returns a `RepeatError`.
pub fn repeat[T](c Curve[T], count int) !RepeatCurve[T] {
	d := c.domain()
	if !d.is_bounded() {
		return RepeatError{}
	}
	return RepeatCurve[T]{
		domain: Interval{d.start, d.end + d.length() * f32(count)}
		curve:  c
	}
}

// forever returns `c` repeated without end, over the whole real line. The
// domain of `c` must be bounded; otherwise it returns a `RepeatError`.
pub fn forever[T](c Curve[T]) !ForeverCurve[T] {
	if !c.domain().is_bounded() {
		return RepeatError{}
	}
	return ForeverCurve[T]{
		curve: c
	}
}

// ping_pong returns `c` followed by `c` reversed, over a domain twice as
// long, with no jump at the turn. The domain needs a finite end; otherwise it
// returns a `PingPongError`.
pub fn ping_pong[T](c Curve[T]) !PingPongCurve[T] {
	if !c.domain().has_finite_end() {
		return PingPongError{}
	}
	return PingPongCurve[T]{
		curve: c
	}
}

// chain_continue is `chain`, with `other` translated so that its first
// sample equals the last sample of `c` (no jump at the seam). T needs `+` and
// `-` (Bevy's `VectorSpace`): f32, f64 and the math vectors.
pub fn chain_continue[T](c Curve[T], other Curve[T]) !ContinuationCurve[T] {
	if !c.domain().has_finite_end() {
		return ChainError{
			kind: .first_end_infinite
		}
	}
	if !other.domain().has_finite_start() {
		return ChainError{
			kind: .second_start_infinite
		}
	}
	// As in Bevy, the second curve is sampled at the first curve's start.
	offset := c.sample_unchecked(c.domain().end) - other.sample_unchecked(c.domain().start)
	return ContinuationCurve[T]{
		first:  c
		second: other
		offset: offset
	}
}

// flip swaps the two outputs of a curve of pairs (Bevy's `flip`, a `map`).
pub fn flip[U, V](c Curve[Pair[U, V]]) FlipCurve[U, V] {
	return FlipCurve[U, V]{
		base: c
	}
}

// --- errors -------------------------------------------------------------------

// LinearReparamErrorKind says which interval was unbounded (Bevy's
// `LinearReparamError` variants).
pub enum LinearReparamErrorKind {
	source_curve_unbounded    // the curve being reparametrized has an unbounded domain
	target_interval_unbounded // the target interval is unbounded
}

// LinearReparamError means a linear reparametrization had an unbounded
// interval (Bevy's `LinearReparamError`).
pub struct LinearReparamError {
	Error
pub:
	kind LinearReparamErrorKind
}

// msg returns Bevy's message for the error kind.
pub fn (e LinearReparamError) msg() string {
	return match e.kind {
		.source_curve_unbounded { 'This curve has unbounded domain' }
		.target_interval_unbounded { 'The target interval for reparameterization is unbounded' }
	}
}

// ReverseError means a curve with an unbounded domain was reversed (Bevy's
// `ReverseError::SourceDomainEndInfinite`).
pub struct ReverseError {
	Error
}

// msg returns Bevy's message.
pub fn (e ReverseError) msg() string {
	return 'This curve has an unbounded domain end'
}

// RepeatError means a curve with an unbounded domain was repeated (Bevy's
// `RepeatError::SourceDomainUnbounded`).
pub struct RepeatError {
	Error
}

// msg returns Bevy's message.
pub fn (e RepeatError) msg() string {
	return 'This curve has an unbounded domain'
}

// PingPongError means a curve whose domain has an infinite end was
// ping-ponged (Bevy's `PingPongError::SourceDomainEndInfinite`).
pub struct PingPongError {
	Error
}

// msg returns Bevy's message.
pub fn (e PingPongError) msg() string {
	return 'This curve has an unbounded domain end'
}

// ChainErrorKind says which end was infinite (Bevy's `ChainError` variants).
pub enum ChainErrorKind {
	first_end_infinite    // the first curve's domain has an infinite end
	second_start_infinite // the second curve's domain has an infinite start
}

// ChainError means two curves could not be joined end to start (Bevy's
// `ChainError`).
pub struct ChainError {
	Error
pub:
	kind ChainErrorKind
}

// msg returns Bevy's message for the error kind.
pub fn (e ChainError) msg() string {
	return match e.kind {
		.first_end_infinite { "The first curve's domain has an infinite end" }
		.second_start_infinite { "The second curve's domain has an infinite start" }
	}
}

// ResamplingErrorKind says why sampling failed (Bevy's `ResamplingError`
// variants).
pub enum ResamplingErrorKind {
	not_enough_samples // too few samples; `count` holds how many there were
	unbounded_domain   // the curve's domain is unbounded
}

// ResamplingError means samples could not be taken (Bevy's
// `ResamplingError`); `count` is the number of samples for
// `.not_enough_samples` (Bevy's `NotEnoughSamples(usize)`).
pub struct ResamplingError {
	Error
pub:
	kind  ResamplingErrorKind
	count int
}

// msg returns Bevy's message for the error kind.
pub fn (e ResamplingError) msg() string {
	return match e.kind {
		.not_enough_samples { 'Not enough unique samples to construct resampled curve' }
		.unbounded_domain { 'Could not resample because this curve has unbounded domain' }
	}
}
