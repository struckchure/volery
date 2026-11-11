module color

import volery.curve
import volery.math.ops

// ColorCurve is a curve through evenly spaced colours, mixing neighbours in
// their own space (Bevy's `ColorCurve`, `color_gradient.rs`). Its domain is
// [0, n - 1] for n colours, so colour i sits at t = i. It satisfies
// `curve.Curve[T]`, so the `curve` module's functions (`curve.sample`,
// `curve.map`, `curve.reverse`, …) work on it.
//
// Bevy builds it on `bevy_curve`'s `EvenCore`; until `volery.curve` has its
// cores (T11b), the same arithmetic (`even_interp`) lives here.
pub struct ColorCurve[T] {
	dom     curve.Interval
	samples []T
}

// EvenCoreErrorKind says why a ColorCurve could not be built (Bevy's
// `EvenCoreError` variants).
pub enum EvenCoreErrorKind {
	not_enough_samples
	unbounded_domain
}

// EvenCoreError is Bevy's `EvenCoreError`: fewer than two colours, or an
// unbounded domain.
pub struct EvenCoreError {
	Error
pub:
	kind    EvenCoreErrorKind
	samples int // the number of samples given, for `.not_enough_samples`
}

// msg returns Bevy's message for the error.
pub fn (e EvenCoreError) msg() string {
	return match e.kind {
		.not_enough_samples {
			'Need at least two samples to create an EvenCore, but ${e.samples} were provided'
		}
		.unbounded_domain { 'Cannot create an EvenCore over an unbounded domain' }
	}
}

// color_curve creates a ColorCurve through `colors`, which must hold at least
// two colours of a type with `mix` (Bevy's `ColorCurve::new`).
pub fn color_curve[T](colors []T) !ColorCurve[T] {
	// Rust's `len.saturating_sub(1) as f32`.
	last := if colors.len > 0 { f32(colors.len - 1) } else { f32(0) }
	dom := curve.interval(0.0, last) or {
		return EvenCoreError{
			kind:    .not_enough_samples
			samples: colors.len
		}
	}
	if colors.len < 2 {
		return EvenCoreError{
			kind:    .not_enough_samples
			samples: colors.len
		}
	}
	if !dom.is_bounded() {
		return EvenCoreError{
			kind: .unbounded_domain
		}
	}
	return ColorCurve[T]{
		dom:     dom
		samples: colors.clone()
	}
}

// domain returns [0, n - 1].
pub fn (c ColorCurve[T]) domain() curve.Interval {
	return c.dom
}

// sample_unchecked returns the colour at `t`, clamped to the domain (Bevy's
// `ColorCurve` clamps in `sample_unchecked` as `EvenCore::sample_with` does).
pub fn (c ColorCurve[T]) sample_unchecked(t f32) T {
	return c.sample_clamped(t)
}

// sample_clamped returns the colour at `t` clamped to the domain: the
// nearest end colour outside it, the mix of the two neighbouring colours
// inside it.
pub fn (c ColorCurve[T]) sample_clamped(t f32) T {
	lower, upper, s := even_interp(c.dom, c.samples.len, t)
	if lower == upper {
		return c.samples[lower]
	}
	return c.samples[lower].mix(c.samples[upper], s)
}

// even_interp is `bevy_curve`'s `even_interp` for `samples` evenly spaced
// samples over `domain` (bounded, at least two samples): the indices of the
// samples around `t` and the fraction between them. At or beyond either end
// both indices are that end sample (Bevy's `LeftTail` / `RightTail`); on an
// inner sample the fraction is 0 and the colours are still mixed, as Bevy's
// `Between` does.
fn even_interp(domain curve.Interval, samples int, t f32) (int, int, f32) {
	subdivs := samples - 1
	step := domain.length() / f32(subdivs)
	t_shifted := t - domain.start()
	steps_taken := t_shifted / step
	if steps_taken <= 0.0 {
		return 0, 0, f32(0)
	} else if steps_taken >= f32(subdivs) {
		return samples - 1, samples - 1, f32(0)
	}
	lower := int(ops.floor(steps_taken))
	return lower, lower + 1, ops.fract(steps_taken)
}
