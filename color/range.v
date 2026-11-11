module color

// ColorRange is a start and an end colour in the same space, interpolated
// with the space's `mix` (Bevy's `ColorRange` trait, implemented for
// `Range<T>`; `color_range.rs`). It works for every colour type with `mix`,
// including `Color`.
pub struct ColorRange[T] {
pub:
	start T
	end   T
}

// color_range creates a ColorRange from `start` to `end` (Bevy's
// `start..end`).
pub fn color_range[T](start T, end T) ColorRange[T] {
	return ColorRange[T]{start, end}
}

// at returns the colour at `factor`, clamped to [0, 1]: `start` at 0, `end`
// at 1 (Bevy's `ColorRange::at`). The mix happens in the colours' own space.
pub fn (r ColorRange[T]) at(factor f32) T {
	return r.start.mix(r.end, fclamp(factor, 0.0, 1.0))
}
