// Bevy 0.20's `AspectRatio` (bevy_math/src/aspect_ratio.rs): width divided
// by height, created only from a finite, non-zero width and height.
// Conventions: math/README.md.
module math

// AspectRatio is a width-to-height ratio (Bevy's `AspectRatio`). Create one
// with `aspect_ratio(width, height)`; read it with `ratio()`.
pub struct AspectRatio {
	value f32
}

// aspect_ratio_sixteen_nine is the standard 16:9 ratio.
pub const aspect_ratio_sixteen_nine = AspectRatio{f32(16.0) / f32(9.0)}

// aspect_ratio_four_three is the standard 4:3 ratio.
pub const aspect_ratio_four_three = AspectRatio{f32(4.0) / f32(3.0)}

// aspect_ratio_ultrawide is the standard 21:9 ultrawide ratio.
pub const aspect_ratio_ultrawide = AspectRatio{f32(21.0) / f32(9.0)}

// AspectRatioErrorKind is why a width and height cannot form an aspect
// ratio (Bevy's `AspectRatioError` variants).
pub enum AspectRatioErrorKind {
	zero     // width or height is zero
	infinite // width or height is infinite
	nan      // width or height is NaN
}

// AspectRatioError is returned by the `AspectRatio` constructors (Bevy's
// `AspectRatioError`); match it with `err is AspectRatioError`.
pub struct AspectRatioError {
	Error
pub:
	kind AspectRatioErrorKind
}

// msg returns Bevy's message for the error kind.
pub fn (e AspectRatioError) msg() string {
	return match e.kind {
		.zero { 'AspectRatio error: width or height is zero' }
		.infinite { 'AspectRatio error: width or height is infinite' }
		.nan { 'AspectRatio error: width or height is NaN' }
	}
}

// aspect_ratio creates the ratio width / height (Bevy's `try_new`). It fails
// with `AspectRatioError`, checking in Bevy's order: a zero side (`.zero`),
// then an infinite side (`.infinite`), then a NaN (`.nan`).
pub fn aspect_ratio(width f32, height f32) !AspectRatio {
	if width == 0 || height == 0 {
		return AspectRatioError{
			kind: .zero
		}
	}
	if s_is_infinite_f32(width) || s_is_infinite_f32(height) {
		return AspectRatioError{
			kind: .infinite
		}
	}
	if s_is_nan(width) || s_is_nan(height) {
		return AspectRatioError{
			kind: .nan
		}
	}
	return AspectRatio{width / height}
}

// aspect_ratio_from_pixels creates the ratio x / y from pixel counts (Bevy's
// `try_from_pixels`).
pub fn aspect_ratio_from_pixels(x u32, y u32) !AspectRatio {
	return aspect_ratio(f32(x), f32(y))
}

// aspect_ratio_from_vec2 creates the ratio v.x / v.y (Bevy's
// `TryFrom<Vec2>`).
pub fn aspect_ratio_from_vec2(v Vec2) !AspectRatio {
	return aspect_ratio(v.x, v.y)
}

// s_is_infinite_f32 is Rust's `f32::is_infinite`.
fn s_is_infinite_f32(x f32) bool {
	return !s_is_finite(x) && !s_is_nan(x)
}

// ratio returns width / height (Bevy's `ratio` and `Into<f32>`).
pub fn (a AspectRatio) ratio() f32 {
	return a.value
}

// inverse returns height / width.
pub fn (a AspectRatio) inverse() AspectRatio {
	return AspectRatio{f32(1) / a.value}
}

// is_landscape reports whether the ratio is greater than 1 (wider than tall).
pub fn (a AspectRatio) is_landscape() bool {
	return a.value > 1
}

// is_portrait reports whether the ratio is less than 1 (taller than wide).
pub fn (a AspectRatio) is_portrait() bool {
	return a.value < 1
}

// is_square reports whether the ratio is exactly 1.
pub fn (a AspectRatio) is_square() bool {
	return a.value == 1
}

// < compares the ratios (Bevy's `PartialOrd`); V derives `>`, `<=` and `>=`.
pub fn (a AspectRatio) < (b AspectRatio) bool {
	return a.value < b.value
}

// str formats as `AspectRatio(1.7777778)`.
pub fn (a AspectRatio) str() string {
	return 'AspectRatio(${s_str(a.value)})'
}
