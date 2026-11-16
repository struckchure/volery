// Sample curves (Bevy's `bevy_curve::sample_curves`, sample_curves.rs): curves
// that interpolate stored samples, on an `EvenCore` or an `UnevenCore`
// (cores.v), with an explicit interpolation function or with
// `math.interpolate_stable` (Bevy's `StableInterpolate`). The resampling
// functions (Bevy's `CurveResampleExt`) build them from any curve.
module curve

import volery.pkg.math

// --- SampleCurve ----------------------------------------------------------------

// SampleCurve interpolates evenly spaced samples with an explicit function
// (Bevy's `SampleCurve<T, I>`; the interpolation is a function value, not a
// type parameter). Sampling outside the domain returns the nearer end sample.
pub struct SampleCurve[T] {
	core          EvenCore[T]
	interpolation fn (T, T, f32) T = unsafe { nil }
}

// sample_curve creates a SampleCurve over `domain` from `samples` and
// `interpolation`, which should give `x` at 0 and `y` at 1 (Bevy's
// `SampleCurve::new`). It fails as `even_core` does.
pub fn sample_curve[T](domain Interval, samples []T, interpolation fn (T, T, f32) T) !SampleCurve[T] {
	return SampleCurve[T]{
		core:          even_core(domain, samples)!
		interpolation: interpolation
	}
}

// domain returns the curve's domain.
pub fn (c SampleCurve[T]) domain() Interval {
	return c.core.domain()
}

// sample_unchecked samples at `t`, clamped to the domain.
pub fn (c SampleCurve[T]) sample_unchecked(t f32) T {
	return c.sample_clamped(t)
}

// sample_clamped samples at `t` clamped to the domain (the core clamps).
pub fn (c SampleCurve[T]) sample_clamped(t f32) T {
	return c.core.sample_with(t, c.interpolation)
}

// core returns the curve's samples and domain.
pub fn (c SampleCurve[T]) core() EvenCore[T] {
	return c.core
}

// --- SampleAutoCurve ------------------------------------------------------------

// SampleAutoCurve interpolates evenly spaced samples with
// `math.interpolate_stable` (Bevy's `SampleAutoCurve<T>`, for
// `T: StableInterpolate`); other types fail to compile.
pub struct SampleAutoCurve[T] {
	core EvenCore[T]
}

// sample_auto_curve creates a SampleAutoCurve over `domain` from `samples`
// (Bevy's `SampleAutoCurve::new`). It fails as `even_core` does.
pub fn sample_auto_curve[T](domain Interval, samples []T) !SampleAutoCurve[T] {
	return SampleAutoCurve[T]{
		core: even_core(domain, samples)!
	}
}

// domain returns the curve's domain.
pub fn (c SampleAutoCurve[T]) domain() Interval {
	return c.core.domain()
}

// sample_unchecked samples at `t`, clamped to the domain.
pub fn (c SampleAutoCurve[T]) sample_unchecked(t f32) T {
	return c.sample_clamped(t)
}

// sample_clamped samples at `t` clamped to the domain (the core clamps).
pub fn (c SampleAutoCurve[T]) sample_clamped(t f32) T {
	d := even_interp(c.core.domain, c.core.samples.len, t)
	if d.kind == .between {
		return math.interpolate_stable(c.core.samples[d.a], c.core.samples[d.b], d.s)
	}
	return c.core.samples[d.a]
}

// core returns the curve's samples and domain.
pub fn (c SampleAutoCurve[T]) core() EvenCore[T] {
	return c.core
}

// --- UnevenSampleCurve ----------------------------------------------------------

// UnevenSampleCurve interpolates keyframes with an explicit function (Bevy's
// `UnevenSampleCurve<T, I>`). Sampling outside the domain returns the nearer
// end keyframe.
pub struct UnevenSampleCurve[T] {
	core          UnevenCore[T]
	interpolation fn (T, T, f32) T = unsafe { nil }
}

// uneven_sample_curve creates an UnevenSampleCurve from (time, sample) pairs
// and `interpolation` (Bevy's `UnevenSampleCurve::new`). It fails as
// `uneven_core` does.
pub fn uneven_sample_curve[T](timed_samples []Pair[f32, T], interpolation fn (T, T, f32) T) !UnevenSampleCurve[T] {
	return UnevenSampleCurve[T]{
		core:          uneven_core(timed_samples)!
		interpolation: interpolation
	}
}

// domain returns [first time, last time].
pub fn (c UnevenSampleCurve[T]) domain() Interval {
	return c.core.domain()
}

// sample_unchecked samples at `t`, clamped to the domain.
pub fn (c UnevenSampleCurve[T]) sample_unchecked(t f32) T {
	return c.sample_clamped(t)
}

// sample_clamped samples at `t` clamped to the domain (the core clamps).
pub fn (c UnevenSampleCurve[T]) sample_clamped(t f32) T {
	return c.core.sample_with(t, c.interpolation)
}

// map_sample_times returns the curve with its keyframe times moved by `f`
// (Bevy's `UnevenSampleCurve::map_sample_times`; see
// `UnevenCore.map_sample_times`).
pub fn (c UnevenSampleCurve[T]) map_sample_times(f fn (f32) f32) UnevenSampleCurve[T] {
	return UnevenSampleCurve[T]{
		core:          c.core.map_sample_times(f)
		interpolation: c.interpolation
	}
}

// core returns the curve's keyframes.
pub fn (c UnevenSampleCurve[T]) core() UnevenCore[T] {
	return c.core
}

// --- UnevenSampleAutoCurve ------------------------------------------------------

// UnevenSampleAutoCurve interpolates keyframes with `math.interpolate_stable`
// (Bevy's `UnevenSampleAutoCurve<T>`).
pub struct UnevenSampleAutoCurve[T] {
	core UnevenCore[T]
}

// uneven_sample_auto_curve creates an UnevenSampleAutoCurve from (time,
// sample) pairs (Bevy's `UnevenSampleAutoCurve::new`). It fails as
// `uneven_core` does.
pub fn uneven_sample_auto_curve[T](timed_samples []Pair[f32, T]) !UnevenSampleAutoCurve[T] {
	return UnevenSampleAutoCurve[T]{
		core: uneven_core(timed_samples)!
	}
}

// domain returns [first time, last time].
pub fn (c UnevenSampleAutoCurve[T]) domain() Interval {
	return c.core.domain()
}

// sample_unchecked samples at `t`, clamped to the domain.
pub fn (c UnevenSampleAutoCurve[T]) sample_unchecked(t f32) T {
	return c.sample_clamped(t)
}

// sample_clamped samples at `t` clamped to the domain (the core clamps).
pub fn (c UnevenSampleAutoCurve[T]) sample_clamped(t f32) T {
	d := uneven_interp(c.core.times, t)
	if d.kind == .between {
		return math.interpolate_stable(c.core.samples[d.a], c.core.samples[d.b], d.s)
	}
	return c.core.samples[d.a]
}

// map_sample_times returns the curve with its keyframe times moved by `f`
// (Bevy's `UnevenSampleAutoCurve::map_sample_times`).
pub fn (c UnevenSampleAutoCurve[T]) map_sample_times(f fn (f32) f32) UnevenSampleAutoCurve[T] {
	return UnevenSampleAutoCurve[T]{
		core: c.core.map_sample_times(f)
	}
}

// core returns the curve's keyframes.
pub fn (c UnevenSampleAutoCurve[T]) core() UnevenCore[T] {
	return c.core
}

// --- resampling (Bevy's `CurveResampleExt`) -------------------------------------

// resample samples `c` at `segments + 1` evenly spaced times and returns the
// SampleCurve that interpolates them with `interpolation` (Bevy's
// `CurveResampleExt::resample`). It fails when `segments` is 0 or the domain
// is unbounded.
pub fn resample[T](c Curve[T], segments int, interpolation fn (T, T, f32) T) !SampleCurve[T] {
	s := samples(c, segments + 1)!
	return SampleCurve[T]{
		core:          EvenCore[T]{
			domain:  c.domain()
			samples: s
		}
		interpolation: interpolation
	}
}

// resample_auto is `resample` with `math.interpolate_stable` (Bevy's
// `CurveResampleExt::resample_auto`).
pub fn resample_auto[T](c Curve[T], segments int) !SampleAutoCurve[T] {
	s := samples(c, segments + 1)!
	return SampleAutoCurve[T]{
		core: EvenCore[T]{
			domain:  c.domain()
			samples: s
		}
	}
}

// resample_uneven samples `c` at `sample_times` and returns the
// UnevenSampleCurve that interpolates them with `interpolation` (Bevy's
// `CurveResampleExt::resample_uneven`). Times that are not finite or lie
// outside the domain are dropped and repeats removed; the new domain runs
// from the first time left to the last. It fails with fewer than two times
// left.
pub fn resample_uneven[T](c Curve[T], sample_times []f32, interpolation fn (T, T, f32) T) !UnevenSampleCurve[T] {
	times := resample_times(c.domain(), sample_times)!
	return UnevenSampleCurve[T]{
		core:          UnevenCore[T]{
			times:   times
			samples: sample_iter_unchecked(c, times)
		}
		interpolation: interpolation
	}
}

// resample_uneven_auto is `resample_uneven` with `math.interpolate_stable`
// (Bevy's `CurveResampleExt::resample_uneven_auto`).
pub fn resample_uneven_auto[T](c Curve[T], sample_times []f32) !UnevenSampleAutoCurve[T] {
	times := resample_times(c.domain(), sample_times)!
	return UnevenSampleAutoCurve[T]{
		core: UnevenCore[T]{
			times:   times
			samples: sample_iter_unchecked(c, times)
		}
	}
}

// resample_times keeps the finite times inside `domain`, sorted by
// `total_cmp` without repeats, and fails with fewer than two.
fn resample_times(domain Interval, sample_times []f32) ![]f32 {
	mut inside := []f32{cap: sample_times.len}
	for t in sample_times {
		if is_finite(t) && domain.contains(t) {
			inside << t
		}
	}
	times := filter_sort_dedup_times(inside)
	if times.len < 2 {
		return ResamplingError{
			kind:  .not_enough_samples
			count: times.len
		}
	}
	return times
}
