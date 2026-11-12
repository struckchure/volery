module color

import volery.pkg.curve

// ColorCurve is a curve through evenly spaced colours, mixing neighbours in
// their own space (Bevy's `ColorCurve`, `color_gradient.rs`). Its domain is
// [0, n - 1] for n colours, so colour i sits at t = i. It satisfies
// `curve.Curve[T]`, so the `curve` module's functions (`curve.sample`,
// `curve.map`, `curve.reverse`, …) work on it. Like Bevy's, it is built on
// the curve module's `EvenCore`.
pub struct ColorCurve[T] {
	core curve.EvenCore[T]
}

// EvenCoreErrorKind is `curve.EvenCoreErrorKind` (Bevy's `EvenCoreError`
// variants), named here as Bevy's `bevy_color` re-exports it.
pub type EvenCoreErrorKind = curve.EvenCoreErrorKind

// EvenCoreError is `curve.EvenCoreError` (Bevy's `EvenCoreError`): fewer
// than two colours, or an unbounded domain.
pub type EvenCoreError = curve.EvenCoreError

// color_curve creates a ColorCurve through `colors`, which must hold at least
// two colours of a type with `mix` (Bevy's `ColorCurve::new`).
pub fn color_curve[T](colors []T) !ColorCurve[T] {
	// Rust's `len.saturating_sub(1) as f32`; an invalid interval (no colours)
	// is reported as too few samples, as Bevy maps it.
	last := if colors.len > 0 { f32(colors.len - 1) } else { f32(0) }
	dom := curve.interval(0.0, last) or {
		return curve.EvenCoreError{
			kind:    .not_enough_samples
			samples: colors.len
		}
	}
	return ColorCurve[T]{
		core: curve.even_core(dom, colors)!
	}
}

// domain returns [0, n - 1].
pub fn (c ColorCurve[T]) domain() curve.Interval {
	return c.core.domain()
}

// sample_unchecked returns the colour at `t`, clamped to the domain (Bevy's
// `ColorCurve` clamps in `sample_unchecked` as `EvenCore::sample_with` does).
pub fn (c ColorCurve[T]) sample_unchecked(t f32) T {
	return c.sample_clamped(t)
}

// sample_clamped returns the colour at `t` clamped to the domain: the
// nearest end colour outside it, the mix of the two neighbouring colours
// inside it (Bevy's `EvenCore::sample_with(t, T::mix)`; on an inner colour
// `even_interp` reports `.between` with fraction 0, so it is still mixed).
pub fn (c ColorCurve[T]) sample_clamped(t f32) T {
	d := c.core.sample_interp(t)
	if d.kind == .between {
		return d.a.mix(d.b, d.s)
	}
	return d.a
}
