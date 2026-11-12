// Bevy 0.20's `LinearRgba` (bevy_color/src/linear_rgba.rs): linear RGB with
// alpha, the space lighting and shaders work in. Conventions: color/README.md.
module color

import volery.pkg.math
import volery.pkg.math.ops

// LinearRgba is linear RGB with alpha. SDR colours are in [0.0, 1.0];
// values above 1.0 are HDR intensities. 16 bytes, red first, as Bevy's
// `#[repr(C)]` struct, so it can be uploaded to the GPU as is.
pub struct LinearRgba {
pub mut:
	red   f32 // [0.0, 1.0] for SDR colours
	green f32 // [0.0, 1.0] for SDR colours
	blue  f32 // [0.0, 1.0] for SDR colours
	alpha f32 // [0.0, 1.0]
}

// linear_rgba_black is opaque black.
pub const linear_rgba_black = LinearRgba{0.0, 0.0, 0.0, 1.0}
// linear_rgba_white is opaque white (Bevy's `Default`).
pub const linear_rgba_white = LinearRgba{1.0, 1.0, 1.0, 1.0}
// linear_rgba_none is fully transparent black.
pub const linear_rgba_none = LinearRgba{0.0, 0.0, 0.0, 0.0}
// linear_rgba_red is opaque red.
pub const linear_rgba_red = LinearRgba{1.0, 0.0, 0.0, 1.0}
// linear_rgba_green is opaque green.
pub const linear_rgba_green = LinearRgba{0.0, 1.0, 0.0, 1.0}
// linear_rgba_blue is opaque blue.
pub const linear_rgba_blue = LinearRgba{0.0, 0.0, 1.0, 1.0}
// linear_rgba_nan has every component NaN: an invalid colour some renderers
// skip (Bevy's `NAN`).
pub const linear_rgba_nan = LinearRgba{math.f32_nan, math.f32_nan, math.f32_nan, math.f32_nan}
// linear_rgba_zero has every component 0, alpha included (`VectorSpace::ZERO`).
pub const linear_rgba_zero = LinearRgba{0.0, 0.0, 0.0, 0.0}

// linear_rgba_new creates a LinearRgba from components (Bevy's `LinearRgba::new`).
pub fn linear_rgba_new(red f32, green f32, blue f32, alpha f32) LinearRgba {
	return LinearRgba{red, green, blue, alpha}
}

// linear_rgba_rgb creates an opaque LinearRgba (Bevy's `LinearRgba::rgb`).
pub fn linear_rgba_rgb(red f32, green f32, blue f32) LinearRgba {
	return LinearRgba{red, green, blue, 1.0}
}

// linear_rgba_gray is the grey of the given lightness, 0 black to 1 white.
pub fn linear_rgba_gray(lightness f32) LinearRgba {
	return linear_rgba_black.mix(linear_rgba_white, lightness)
}

// with_red returns the colour with the red channel replaced.
pub fn (c LinearRgba) with_red(red f32) LinearRgba {
	return LinearRgba{
		...c
		red: red
	}
}

// with_green returns the colour with the green channel replaced.
pub fn (c LinearRgba) with_green(green f32) LinearRgba {
	return LinearRgba{
		...c
		green: green
	}
}

// with_blue returns the colour with the blue channel replaced.
pub fn (c LinearRgba) with_blue(blue f32) LinearRgba {
	return LinearRgba{
		...c
		blue: blue
	}
}

// adjust_lightness moves the luminance by `amount`, clamped to [0, 1], by
// mixing toward black or white.
fn (mut c LinearRgba) adjust_lightness(amount f32) {
	luminance := c.luminance()
	target_luminance := fclamp(luminance + amount, 0.0, 1.0)
	if target_luminance < luminance {
		adjustment := (luminance - target_luminance) / luminance
		c.mix_assign(LinearRgba{0.0, 0.0, 0.0, c.alpha}, adjustment)
	} else if target_luminance > luminance {
		adjustment := (target_luminance - luminance) / (1.0 - luminance)
		c.mix_assign(LinearRgba{1.0, 1.0, 1.0, c.alpha}, adjustment)
	}
}

// as_u32 packs the colour as `to_u8_array()` read little-endian: red is the
// least significant byte, alpha the most (Bevy's `as_u32`).
pub fn (c LinearRgba) as_u32() u32 {
	b := c.to_u8_array()
	return u32(b[0]) | (u32(b[1]) << 8) | (u32(b[2]) << 16) | (u32(b[3]) << 24)
}

// --- Luminance, Mix, Alpha, distance -------------------------------------------

// luminance is the CIE relative luminance: 0.2126 R + 0.7152 G + 0.0722 B.
pub fn (c LinearRgba) luminance() f32 {
	return c.red * 0.2126 + c.green * 0.7152 + c.blue * 0.0722
}

// with_luminance scales the colour to the target luminance, keeping its
// chromaticity. The result is not clamped (Bevy PR 25394).
pub fn (c LinearRgba) with_luminance(luminance f32) LinearRgba {
	current_luminance := c.luminance()
	adjustment := luminance / current_luminance
	return LinearRgba{
		red:   c.red * adjustment
		green: c.green * adjustment
		blue:  c.blue * adjustment
		alpha: c.alpha
	}
}

// darker decreases the luminance by `amount`; the target is clamped to
// [0, 1], so this is not for HDR colours.
pub fn (c LinearRgba) darker(amount f32) LinearRgba {
	mut result := c
	result.adjust_lightness(-amount)
	return result
}

// lighter increases the luminance by `amount`; the target is clamped to
// [0, 1], so this is not for HDR colours.
pub fn (c LinearRgba) lighter(amount f32) LinearRgba {
	mut result := c
	result.adjust_lightness(amount)
	return result
}

// mix interpolates linearly toward `other` by `factor`.
pub fn (c LinearRgba) mix(other LinearRgba, factor f32) LinearRgba {
	n_factor := 1.0 - factor
	return LinearRgba{
		red:   c.red * n_factor + other.red * factor
		green: c.green * n_factor + other.green * factor
		blue:  c.blue * n_factor + other.blue * factor
		alpha: c.alpha * n_factor + other.alpha * factor
	}
}

// mix_assign replaces the colour with `c.mix(other, factor)`.
pub fn (mut c LinearRgba) mix_assign(other LinearRgba, factor f32) {
	c = c.mix(other, factor)
}

// with_alpha returns the colour with alpha replaced.
pub fn (c LinearRgba) with_alpha(alpha f32) LinearRgba {
	return LinearRgba{
		...c
		alpha: alpha
	}
}

// alpha returns the alpha channel.
pub fn (c LinearRgba) alpha() f32 {
	return c.alpha
}

// set_alpha sets the alpha channel.
pub fn (mut c LinearRgba) set_alpha(alpha f32) {
	c.alpha = alpha
}

// is_fully_transparent reports whether alpha <= 0.
pub fn (c LinearRgba) is_fully_transparent() bool {
	return c.alpha <= 0.0
}

// is_fully_opaque reports whether alpha >= 1.
pub fn (c LinearRgba) is_fully_opaque() bool {
	return c.alpha >= 1.0
}

// distance_squared is the squared Euclidean distance over red, green and
// blue; alpha is ignored.
pub fn (c LinearRgba) distance_squared(other LinearRgba) f32 {
	dr := c.red - other.red
	dg := c.green - other.green
	db := c.blue - other.blue
	return dr * dr + dg * dg + db * db
}

// distance is the Euclidean distance over red, green and blue.
pub fn (c LinearRgba) distance(other LinearRgba) f32 {
	return ops.sqrt(c.distance_squared(other))
}

// --- components and packing ----------------------------------------------------

// to_f32_array returns `[red, green, blue, alpha]`.
pub fn (c LinearRgba) to_f32_array() [4]f32 {
	return [c.red, c.green, c.blue, c.alpha]!
}

// to_f32_array_no_alpha returns `[red, green, blue]`.
pub fn (c LinearRgba) to_f32_array_no_alpha() [3]f32 {
	return [c.red, c.green, c.blue]!
}

// to_vec4 returns the components as a Vec4.
pub fn (c LinearRgba) to_vec4() math.Vec4 {
	return math.vec4(c.red, c.green, c.blue, c.alpha)
}

// to_vec3 returns red, green and blue as a Vec3.
pub fn (c LinearRgba) to_vec3() math.Vec3 {
	return math.vec3(c.red, c.green, c.blue)
}

// linear_rgba_from_f32_array creates a LinearRgba from `[red, green, blue, alpha]`.
pub fn linear_rgba_from_f32_array(a [4]f32) LinearRgba {
	return LinearRgba{a[0], a[1], a[2], a[3]}
}

// linear_rgba_from_f32_array_no_alpha creates an opaque LinearRgba.
pub fn linear_rgba_from_f32_array_no_alpha(a [3]f32) LinearRgba {
	return LinearRgba{a[0], a[1], a[2], 1.0}
}

// linear_rgba_from_vec4 creates a LinearRgba from a Vec4.
pub fn linear_rgba_from_vec4(v math.Vec4) LinearRgba {
	return LinearRgba{v.x, v.y, v.z, v.w}
}

// linear_rgba_from_vec3 creates an opaque LinearRgba from a Vec3.
pub fn linear_rgba_from_vec3(v math.Vec3) LinearRgba {
	return LinearRgba{v.x, v.y, v.z, 1.0}
}

// to_u8_array packs each channel as `round(clamp(v, 0, 1) * 255)`.
pub fn (c LinearRgba) to_u8_array() [4]u8 {
	return [pack_u8(c.red), pack_u8(c.green), pack_u8(c.blue), pack_u8(c.alpha)]!
}

// to_u8_array_no_alpha packs red, green and blue.
pub fn (c LinearRgba) to_u8_array_no_alpha() [3]u8 {
	return [pack_u8(c.red), pack_u8(c.green), pack_u8(c.blue)]!
}

// linear_rgba_from_u8_array creates a LinearRgba from 0–255 channels.
pub fn linear_rgba_from_u8_array(a [4]u8) LinearRgba {
	return LinearRgba{unpack_u8(a[0]), unpack_u8(a[1]), unpack_u8(a[2]), unpack_u8(a[3])}
}

// linear_rgba_from_u8_array_no_alpha creates an opaque LinearRgba from 0–255
// channels.
pub fn linear_rgba_from_u8_array_no_alpha(a [3]u8) LinearRgba {
	return LinearRgba{unpack_u8(a[0]), unpack_u8(a[1]), unpack_u8(a[2]), 1.0}
}

// --- vector space (Bevy's `impl_componentwise_vector_space!`) ------------------

// + adds component-wise, alpha included.
pub fn (a LinearRgba) + (b LinearRgba) LinearRgba {
	return LinearRgba{a.red + b.red, a.green + b.green, a.blue + b.blue, a.alpha + b.alpha}
}

// - subtracts component-wise, alpha included.
pub fn (a LinearRgba) - (b LinearRgba) LinearRgba {
	return LinearRgba{a.red - b.red, a.green - b.green, a.blue - b.blue, a.alpha - b.alpha}
}

// neg negates every component (Bevy's unary `-`).
pub fn (c LinearRgba) neg() LinearRgba {
	return LinearRgba{-c.red, -c.green, -c.blue, -c.alpha}
}

// mul_scalar multiplies every component by `s`.
pub fn (c LinearRgba) mul_scalar(s f32) LinearRgba {
	return LinearRgba{c.red * s, c.green * s, c.blue * s, c.alpha * s}
}

// div_scalar divides every component by `s`.
pub fn (c LinearRgba) div_scalar(s f32) LinearRgba {
	return LinearRgba{c.red / s, c.green / s, c.blue / s, c.alpha / s}
}

// interpolate_stable is `self * (1 - t) + other * t` (Bevy's
// `StableInterpolate`, through `VectorSpace::lerp`).
pub fn (c LinearRgba) interpolate_stable(other LinearRgba, t f32) LinearRgba {
	return c.mul_scalar(1.0 - t) + other.mul_scalar(t)
}

// --- conversions (Bevy's routes) ------------------------------------------------

// to_linear_rgba returns the colour unchanged.
pub fn (c LinearRgba) to_linear_rgba() LinearRgba {
	return c
}

// to_srgba applies the inverse sRGB transfer function to each colour
// channel (Bevy's `From<LinearRgba> for Srgba`).
pub fn (c LinearRgba) to_srgba() Srgba {
	return Srgba{
		red:   srgba_gamma_function_inverse(c.red)
		green: srgba_gamma_function_inverse(c.green)
		blue:  srgba_gamma_function_inverse(c.blue)
		alpha: c.alpha
	}
}

// to_xyza converts with the sRGB to XYZ matrix (D65; Bruce Lindbloom's
// values, as Bevy's `From<LinearRgba> for Xyza`).
pub fn (c LinearRgba) to_xyza() Xyza {
	r := c.red
	g := c.green
	b := c.blue
	x := r * 0.4124564 + g * 0.3575761 + b * 0.1804375
	y := r * 0.2126729 + g * 0.7151522 + b * 0.072175
	z := r * 0.0193339 + g * 0.119192 + b * 0.9503041
	return Xyza{x, y, z, c.alpha}
}

// to_hwba converts through Srgba.
pub fn (c LinearRgba) to_hwba() Hwba {
	return c.to_srgba().to_hwba()
}

// to_hsva converts through Hwba.
pub fn (c LinearRgba) to_hsva() Hsva {
	return c.to_hwba().to_hsva()
}

// to_hsla converts through Hsva.
pub fn (c LinearRgba) to_hsla() Hsla {
	return c.to_hsva().to_hsla()
}
