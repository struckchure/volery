// Curve cores: the sample storage that sample-based curves build on (Bevy's
// `bevy_curve::cores`, cores.rs). `EvenCore` holds evenly spaced samples,
// `UnevenCore` keyframes, `ChunkedUnevenCore` keyframes of several values
// each; `even_interp` and `uneven_interp` find where a time falls among them.
// A curve type holds a core and supplies the interpolation (sample_curves.v).
module curve

import volery.pkg.math.libm
import volery.pkg.math.ops

// InterpolationKind says how a time relates to a family of samples (the
// variants of Bevy's `InterpolationDatum`).
pub enum InterpolationKind {
	exact      // on a sample: `a`
	left_tail  // before the first sample: `a` is the first
	right_tail // after the last sample: `a` is the last
	between    // between `a` and `b`, at fraction `s` from `a`
}

// InterpolationDatum is Bevy's `InterpolationDatum<T>`: `a` holds the value
// of `.exact`, `.left_tail` and `.right_tail`; `.between` uses `a`, `b` and
// `s`. Bevy's variants carry references into the core; these carry copies
// (for `ChunkedUnevenCore`, slices that share the core's array).
pub struct InterpolationDatum[T] {
pub:
	kind InterpolationKind
	a    T
	b    T
	s    f32
}

// map applies `f` to the values, keeping the kind and `s` (Bevy's
// `InterpolationDatum::map`).
pub fn (d InterpolationDatum[T]) map[S](f fn (T) S) InterpolationDatum[S] {
	if d.kind == .between {
		return InterpolationDatum[S]{
			kind: .between
			a:    f(d.a)
			b:    f(d.b)
			s:    d.s
		}
	}
	return InterpolationDatum[S]{
		kind: d.kind
		a:    f(d.a)
	}
}

fn datum_index(kind InterpolationKind, i int) InterpolationDatum[int] {
	return InterpolationDatum[int]{
		kind: kind
		a:    i
	}
}

// --- EvenCore -------------------------------------------------------------------

// EvenCore holds samples evenly spaced over a bounded domain (Bevy's
// `EvenCore<T>`). Its fields are public, as Bevy's are; `even_core` checks
// the invariants (a bounded domain, at least two samples), which the
// methods rely on.
pub struct EvenCore[T] {
pub mut:
	domain  Interval
	samples []T
}

// EvenCoreErrorKind says why an EvenCore could not be built (Bevy's
// `EvenCoreError` variants).
pub enum EvenCoreErrorKind {
	not_enough_samples // fewer than two samples; `samples` holds how many
	unbounded_domain   // the domain is unbounded
}

// EvenCoreError is Bevy's `EvenCoreError`.
pub struct EvenCoreError {
	Error
pub:
	kind    EvenCoreErrorKind
	samples int // the number of samples given, for `.not_enough_samples`
}

// msg returns Bevy's message for the error kind.
pub fn (e EvenCoreError) msg() string {
	return match e.kind {
		.not_enough_samples {
			'Need at least two samples to create an EvenCore, but ${e.samples} were provided'
		}
		.unbounded_domain {
			'Cannot create an EvenCore over an unbounded domain'
		}
	}
}

// even_core creates an EvenCore from `samples` regarded as evenly spaced over
// `domain`, the outermost ones on its ends (Bevy's `EvenCore::new`). It fails
// with fewer than two samples or an unbounded domain. The samples are copied.
pub fn even_core[T](domain Interval, samples []T) !EvenCore[T] {
	if samples.len < 2 {
		return EvenCoreError{
			kind:    .not_enough_samples
			samples: samples.len
		}
	}
	if !domain.is_bounded() {
		return EvenCoreError{
			kind: .unbounded_domain
		}
	}
	return EvenCore[T]{
		domain:  domain
		samples: samples.clone()
	}
}

// domain returns the domain of the curve built on this core.
pub fn (c EvenCore[T]) domain() Interval {
	return c.domain
}

// sample_with returns the sample at `t`, using `interpolation` between two
// neighbouring samples; outside the domain it returns the nearer end sample
// (Bevy's `EvenCore::sample_with`, which clamps implicitly).
pub fn (c EvenCore[T]) sample_with(t f32, interpolation fn (T, T, f32) T) T {
	d := even_interp(c.domain, c.samples.len, t)
	if d.kind == .between {
		return interpolation(c.samples[d.a], c.samples[d.b], d.s)
	}
	return c.samples[d.a]
}

// sample_interp returns how `t` relates to the samples (Bevy's
// `EvenCore::sample_interp`).
pub fn (c EvenCore[T]) sample_interp(t f32) InterpolationDatum[T] {
	return datum_values(even_interp(c.domain, c.samples.len, t), c.samples)
}

// sample_interp_timed is `sample_interp` with each value paired with its
// sample time (Bevy's `EvenCore::sample_interp_timed`).
pub fn (c EvenCore[T]) sample_interp_timed(t f32) InterpolationDatum[Pair[f32, T]] {
	segment_len := c.domain.length() / f32(c.samples.len - 1)
	d := even_interp(c.domain, c.samples.len, t)
	start := c.domain.start()
	a := Pair[f32, T]{start + segment_len * f32(d.a), c.samples[d.a]}
	if d.kind == .between {
		return InterpolationDatum[Pair[f32, T]]{
			kind: .between
			a:    a
			b:    Pair[f32, T]{start + segment_len * f32(d.b), c.samples[d.b]}
			s:    d.s
		}
	}
	return InterpolationDatum[Pair[f32, T]]{
		kind: d.kind
		a:    a
	}
}

// datum_values turns an index datum into one over `values` (Bevy's
// `.map(|idx| &values[idx])`).
fn datum_values[T](d InterpolationDatum[int], values []T) InterpolationDatum[T] {
	if d.kind == .between {
		return InterpolationDatum[T]{
			kind: .between
			a:    values[d.a]
			b:    values[d.b]
			s:    d.s
		}
	}
	return InterpolationDatum[T]{
		kind: d.kind
		a:    values[d.a]
	}
}

// even_interp returns how `t` relates to `samples` samples evenly spaced over
// `domain` (Bevy's `even_interp`). `domain` must be bounded and `samples` at
// least 2; otherwise the indices may be invalid, but it never panics.
pub fn even_interp(domain Interval, samples int, t f32) InterpolationDatum[int] {
	subdivs := samples - 1
	step := domain.length() / f32(subdivs)
	t_shifted := t - domain.start()
	steps_taken := t_shifted / step
	if steps_taken <= 0.0 {
		return datum_index(.left_tail, 0)
	} else if steps_taken >= f32(subdivs) {
		return datum_index(.right_tail, samples - 1)
	}
	// `steps_taken` is finite and below `samples - 1`, so the upper index is
	// at most `samples - 1`.
	lower := int(ops.floor(steps_taken))
	return InterpolationDatum[int]{
		kind: .between
		a:    lower
		b:    lower + 1
		s:    ops.fract(steps_taken)
	}
}

// --- UnevenCore -----------------------------------------------------------------

// UnevenCore holds keyframes: samples at sorted, distinct, finite times
// (Bevy's `UnevenCore<T>`). Its fields are public, as Bevy's are; `uneven_core`
// establishes the invariants (at least two times, sorted, no duplicates,
// finite, one sample per time), which the methods rely on.
pub struct UnevenCore[T] {
pub mut:
	times   []f32
	samples []T
}

// UnevenCoreError is Bevy's `UnevenCoreError::NotEnoughSamples`: fewer than
// two distinct finite times were given.
pub struct UnevenCoreError {
	Error
pub:
	samples int // the number of distinct finite times
}

// msg returns Bevy's message.
pub fn (e UnevenCoreError) msg() string {
	return 'Need at least two unique samples to create an UnevenCore, but ${e.samples} were provided'
}

// uneven_core creates an UnevenCore from (time, sample) pairs (Bevy's
// `UnevenCore::new`): non-finite times are dropped, the rest sorted by time
// and repeated times reduced to their first pair. It fails with fewer than
// two pairs left.
pub fn uneven_core[T](timed_samples []Pair[f32, T]) !UnevenCore[T] {
	mut finite := []Pair[f32, T]{cap: timed_samples.len}
	for p in timed_samples {
		if is_finite(p.first) {
			finite << p
		}
	}
	times, samples := sort_dedup_timed(finite)
	if times.len < 2 {
		return UnevenCoreError{
			samples: times.len
		}
	}
	return UnevenCore[T]{
		times:   times
		samples: samples
	}
}

// domain returns [first time, last time].
pub fn (c UnevenCore[T]) domain() Interval {
	return interval(c.times[0], c.times[c.times.len - 1]) or {
		panic('UnevenCore: invalid times (its invariants do not hold)')
	}
}

// sample_with returns the sample at `t`, using `interpolation` between two
// neighbouring keyframes; outside the domain it returns the nearer end
// keyframe (Bevy's `UnevenCore::sample_with`, which clamps implicitly).
pub fn (c UnevenCore[T]) sample_with(t f32, interpolation fn (T, T, f32) T) T {
	d := uneven_interp(c.times, t)
	if d.kind == .between {
		return interpolation(c.samples[d.a], c.samples[d.b], d.s)
	}
	return c.samples[d.a]
}

// sample_interp returns how `t` relates to the keyframes (Bevy's
// `UnevenCore::sample_interp`).
pub fn (c UnevenCore[T]) sample_interp(t f32) InterpolationDatum[T] {
	return datum_values(uneven_interp(c.times, t), c.samples)
}

// sample_interp_timed is `sample_interp` with each value paired with its time
// (Bevy's `UnevenCore::sample_interp_timed`).
pub fn (c UnevenCore[T]) sample_interp_timed(t f32) InterpolationDatum[Pair[f32, T]] {
	d := uneven_interp(c.times, t)
	a := Pair[f32, T]{c.times[d.a], c.samples[d.a]}
	if d.kind == .between {
		return InterpolationDatum[Pair[f32, T]]{
			kind: .between
			a:    a
			b:    Pair[f32, T]{c.times[d.b], c.samples[d.b]}
			s:    d.s
		}
	}
	return InterpolationDatum[Pair[f32, T]]{
		kind: d.kind
		a:    a
	}
}

// map_sample_times returns the core with every time replaced by `f` of it,
// re-sorted, and repeated times reduced to their first keyframe (Bevy's
// `UnevenCore::map_sample_times`). `f` should be injective on the times, or
// keyframes are lost.
pub fn (c UnevenCore[T]) map_sample_times(f fn (f32) f32) UnevenCore[T] {
	mut pairs := []Pair[f32, T]{cap: c.times.len}
	for i, t in c.times {
		pairs << Pair[f32, T]{f(t), c.samples[i]}
	}
	times, samples := sort_dedup_timed(pairs)
	return UnevenCore[T]{
		times:   times
		samples: samples
	}
}

// --- ChunkedUnevenCore ----------------------------------------------------------

// ChunkedUnevenCore holds keyframes of `width` values each, stored
// contiguously (Bevy's `ChunkedUnevenCore<T>`). Its fields are public, as
// Bevy's are; the constructors establish the invariants (at least two sorted,
// distinct, finite times; `values.len` a multiple of `times.len`).
pub struct ChunkedUnevenCore[T] {
pub mut:
	times  []f32
	values []T
}

// ChunkedUnevenCoreErrorKind says why a ChunkedUnevenCore could not be built
// (Bevy's `ChunkedUnevenCoreError` variants).
pub enum ChunkedUnevenCoreErrorKind {
	zero_width            // the width is zero
	not_enough_samples    // fewer than two distinct times; `samples` holds how many
	mismatched_lengths    // `values.len` is not times × width: `expected`, `actual`
	non_divisible_lengths // `values_len` is not a multiple of `times_len`
}

// ChunkedUnevenCoreError is Bevy's `ChunkedUnevenCoreError`; the fields used
// depend on the kind.
pub struct ChunkedUnevenCoreError {
	Error
pub:
	kind       ChunkedUnevenCoreErrorKind
	samples    int
	expected   int
	actual     int
	values_len int
	times_len  int
}

// msg returns Bevy's message for the error kind.
pub fn (e ChunkedUnevenCoreError) msg() string {
	return match e.kind {
		.zero_width {
			'Chunk width must be at least 1'
		}
		.not_enough_samples {
			'Need at least two unique samples to create a ChunkedUnevenCore, but ${e.samples} were provided'
		}
		.mismatched_lengths {
			'Expected ${e.expected} total values based on width, but ${e.actual} were provided'
		}
		.non_divisible_lengths {
			'The length of the list of values (${e.values_len}) was not divisible by that of the list of times (${e.times_len})'
		}
	}
}

// chunked_uneven_core creates a ChunkedUnevenCore with `width` values per
// time (Bevy's `ChunkedUnevenCore::new`). The times are filtered to finite
// ones, sorted and deduplicated; the values are kept in the order given, as
// Bevy keeps them. It fails on a zero width, fewer than two times, or a
// values length other than times × width.
pub fn chunked_uneven_core[T](times []f32, values []T, width int) !ChunkedUnevenCore[T] {
	if width == 0 {
		return ChunkedUnevenCoreError{
			kind: .zero_width
		}
	}
	ts := filter_sort_dedup_times(times)
	if ts.len < 2 {
		return ChunkedUnevenCoreError{
			kind:    .not_enough_samples
			samples: ts.len
		}
	}
	if values.len != ts.len * width {
		return ChunkedUnevenCoreError{
			kind:     .mismatched_lengths
			expected: ts.len * width
			actual:   values.len
		}
	}
	return ChunkedUnevenCore[T]{
		times:  ts
		values: values.clone()
	}
}

// chunked_uneven_core_width_inferred creates a ChunkedUnevenCore whose width
// is `values.len` divided by the number of times left after filtering,
// sorting and deduplication (Bevy's `ChunkedUnevenCore::new_width_inferred`).
// It fails with fewer than two times, a values length that is not a
// multiple of the times', or no values.
pub fn chunked_uneven_core_width_inferred[T](times []f32, values []T) !ChunkedUnevenCore[T] {
	ts := filter_sort_dedup_times(times)
	if ts.len < 2 {
		return ChunkedUnevenCoreError{
			kind:    .not_enough_samples
			samples: ts.len
		}
	}
	if values.len % ts.len != 0 {
		return ChunkedUnevenCoreError{
			kind:       .non_divisible_lengths
			values_len: values.len
			times_len:  ts.len
		}
	}
	if values.len == 0 {
		return ChunkedUnevenCoreError{
			kind: .zero_width
		}
	}
	return ChunkedUnevenCore[T]{
		times:  ts
		values: values.clone()
	}
}

// domain returns [first time, last time].
pub fn (c ChunkedUnevenCore[T]) domain() Interval {
	return interval(c.times[0], c.times[c.times.len - 1]) or {
		panic('ChunkedUnevenCore: invalid times (its invariants do not hold)')
	}
}

// width returns the number of values per keyframe.
pub fn (c ChunkedUnevenCore[T]) width() int {
	return c.values.len / c.times.len
}

// sample_interp returns how `t` relates to the keyframes, as slices of
// `width` values that share the core's array (Bevy's
// `ChunkedUnevenCore::sample_interp`).
pub fn (c ChunkedUnevenCore[T]) sample_interp(t f32) InterpolationDatum[[]T] {
	d := uneven_interp(c.times, t)
	if d.kind == .between {
		return InterpolationDatum[[]T]{
			kind: .between
			a:    c.time_index_to_slice(d.a)
			b:    c.time_index_to_slice(d.b)
			s:    d.s
		}
	}
	return InterpolationDatum[[]T]{
		kind: d.kind
		a:    c.time_index_to_slice(d.a)
	}
}

// sample_interp_timed is `sample_interp` with each slice paired with its time
// (Bevy's `ChunkedUnevenCore::sample_interp_timed`).
pub fn (c ChunkedUnevenCore[T]) sample_interp_timed(t f32) InterpolationDatum[Pair[f32, []T]] {
	d := uneven_interp(c.times, t)
	a := Pair[f32, []T]{c.times[d.a], c.time_index_to_slice(d.a)}
	if d.kind == .between {
		return InterpolationDatum[Pair[f32, []T]]{
			kind: .between
			a:    a
			b:    Pair[f32, []T]{c.times[d.b], c.time_index_to_slice(d.b)}
			s:    d.s
		}
	}
	return InterpolationDatum[Pair[f32, []T]]{
		kind: d.kind
		a:    a
	}
}

fn (c ChunkedUnevenCore[T]) time_index_to_slice(idx int) []T {
	width := c.width()
	lower := width * idx
	return c.values[lower..lower + width]
}

// --- helpers --------------------------------------------------------------------

// uneven_interp returns how `t` relates to sorted, distinct, finite `times`
// (at least two) (Bevy's `uneven_interp`). It panics if `t` is NaN, as Bevy's
// `partial_cmp(...).unwrap()` does.
pub fn uneven_interp(times []f32, t f32) InterpolationDatum[int] {
	if t != t {
		panic('uneven_interp: NaN time')
	}
	// Rust's `binary_search_by`: Ok(index) on a match, else Err(insertion).
	mut lo := 0
	mut hi := times.len
	for lo < hi {
		mid := lo + (hi - lo) / 2
		if times[mid] < t {
			lo = mid + 1
		} else if times[mid] > t {
			hi = mid
		} else {
			return datum_index(.exact, mid)
		}
	}
	index := lo
	if index == 0 {
		return datum_index(.left_tail, 0)
	} else if index >= times.len {
		return datum_index(.right_tail, times.len - 1)
	}
	t_lower := times[index - 1]
	t_upper := times[index]
	return InterpolationDatum[int]{
		kind: .between
		a:    index - 1
		b:    index
		s:    (t - t_lower) / (t_upper - t_lower)
	}
}

// total_key orders f32 as Rust's `f32::total_cmp` does (-0.0 before 0.0, NaNs
// at the ends by sign).
fn total_key(x f32) i32 {
	k := i32(libm.f32_to_bits(x))
	return k ^ i32(u32(k >> 31) >> 1)
}

// filter_sort_dedup_times keeps the finite times, sorted by `total_cmp`,
// without repeats (Bevy's `filter_sort_dedup_times`; `dedup` compares with
// `==`, so -0.0 and 0.0 count as one).
fn filter_sort_dedup_times(times []f32) []f32 {
	mut ts := []f32{cap: times.len}
	for t in times {
		if is_finite(t) {
			ts << t
		}
	}
	ts.sort_with_compare(fn (a &f32, b &f32) int {
		ka := total_key(*a)
		kb := total_key(*b)
		return if ka < kb {
			-1
		} else if ka > kb {
			1
		} else {
			0
		}
	})
	mut out := []f32{cap: ts.len}
	for t in ts {
		if out.len == 0 || out[out.len - 1] != t {
			out << t
		}
	}
	return out
}

// sort_dedup_timed sorts (time, value) pairs by `total_cmp` on the time and
// keeps the first pair of each run of equal times (Bevy's
// `sort_unstable_by(total_cmp)` then `dedup_by_key`). Bevy's sort is unstable,
// so which of several pairs with the same time survives is unspecified
// there; here it is the one given first.
fn sort_dedup_timed[T](pairs []Pair[f32, T]) ([]f32, []T) {
	mut order := []int{len: pairs.len, init: index}
	keys := pairs.map(total_key(it.first))
	order.sort_with_compare(fn [keys] (a &int, b &int) int {
		ka := keys[*a]
		kb := keys[*b]
		if ka != kb {
			return if ka < kb { -1 } else { 1 }
		}
		return if *a < *b {
			-1
		} else if *a > *b {
			1
		} else {
			0
		}
	})
	mut times := []f32{cap: pairs.len}
	mut values := []T{cap: pairs.len}
	for i in order {
		t := pairs[i].first
		if times.len > 0 && times[times.len - 1] == t {
			continue
		}
		times << t
		values << pairs[i].second
	}
	return times, values
}
