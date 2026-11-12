// Bevy 0.20's `Srgba` (bevy_color/src/srgba.rs): non-linear standard RGB
// with alpha. Conventions: color/README.md.
module color

import volery.pkg.math
import volery.pkg.math.ops

// Srgba is non-linear standard RGB with alpha. SDR colours are in
// [0.0, 1.0]; values above 1.0 are HDR intensities.
pub struct Srgba {
pub mut:
	red   f32 // [0.0, 1.0] for SDR colours
	green f32 // [0.0, 1.0] for SDR colours
	blue  f32 // [0.0, 1.0] for SDR colours
	alpha f32 // [0.0, 1.0]
}

// srgba_black is opaque black.
pub const srgba_black = Srgba{0.0, 0.0, 0.0, 1.0}
// srgba_none is fully transparent black (Bevy's `NONE`).
pub const srgba_none = Srgba{0.0, 0.0, 0.0, 0.0}
// srgba_white is opaque white (Bevy's `Default`).
pub const srgba_white = Srgba{1.0, 1.0, 1.0, 1.0}
// srgba_red is opaque red.
pub const srgba_red = Srgba{1.0, 0.0, 0.0, 1.0}
// srgba_green is opaque green.
pub const srgba_green = Srgba{0.0, 1.0, 0.0, 1.0}
// srgba_blue is opaque blue.
pub const srgba_blue = Srgba{0.0, 0.0, 1.0, 1.0}
// srgba_zero has every component 0, alpha included (`VectorSpace::ZERO`).
pub const srgba_zero = Srgba{0.0, 0.0, 0.0, 0.0}

// srgba_new creates an Srgba from components (Bevy's `Srgba::new`).
pub fn srgba_new(red f32, green f32, blue f32, alpha f32) Srgba {
	return Srgba{red, green, blue, alpha}
}

// srgba_rgb creates an opaque Srgba (Bevy's `Srgba::rgb`).
pub fn srgba_rgb(red f32, green f32, blue f32) Srgba {
	return Srgba{red, green, blue, 1.0}
}

// srgba_rgb_u8 creates an opaque Srgba from 0–255 channels.
pub fn srgba_rgb_u8(r u8, g u8, b u8) Srgba {
	return srgba_from_u8_array_no_alpha([r, g, b]!)
}

// srgba_rgba_u8 creates an Srgba from 0–255 channels.
pub fn srgba_rgba_u8(r u8, g u8, b u8, a u8) Srgba {
	return srgba_from_u8_array([r, g, b, a]!)
}

// srgba_gray is the grey of the given lightness, 0 black to 1 white
// (Bevy's `Gray::gray`).
pub fn srgba_gray(lightness f32) Srgba {
	return srgba_black.mix(srgba_white, lightness)
}

// srgba_gamma_function converts a non-linear sRGB value to linear. Values
// <= 0 pass through unchanged.
pub fn srgba_gamma_function(value f32) f32 {
	if value <= 0.0 {
		return value
	}
	if value <= 0.04045 {
		return value / 12.92 // linear falloff in dark values
	}
	return ops.powf((value + 0.055) / 1.055, 2.4) // gamma curve in other area
}

// srgba_gamma_function_inverse converts a linear sRGB value to non-linear.
// Values <= 0 pass through unchanged.
pub fn srgba_gamma_function_inverse(value f32) f32 {
	if value <= 0.0 {
		return value
	}
	if value <= 0.0031308 {
		return value * 12.92 // linear falloff in dark values
	}
	return (1.055 * ops.powf(value, f32(1.0) / f32(2.4))) - 0.055 // gamma curve in other area
}

// with_red returns the colour with the red channel replaced.
pub fn (c Srgba) with_red(red f32) Srgba {
	return Srgba{
		...c
		red: red
	}
}

// with_green returns the colour with the green channel replaced.
pub fn (c Srgba) with_green(green f32) Srgba {
	return Srgba{
		...c
		green: green
	}
}

// with_blue returns the colour with the blue channel replaced.
pub fn (c Srgba) with_blue(blue f32) Srgba {
	return Srgba{
		...c
		blue: blue
	}
}

// --- hex ---------------------------------------------------------------------

// HexColorErrorKind is why a string is not a hex colour (Bevy's
// `HexColorError` variants).
pub enum HexColorErrorKind {
	parse  // a character is not a hex digit (Bevy's `Parse`)
	length // not 3, 4, 6 or 8 digits (Bevy's `Length`)
	char   // an invalid character (Bevy's `Char`; not produced by `srgba_hex`, as in Bevy)
}

// HexColorError is returned by `srgba_hex` (Bevy's `HexColorError`); match it
// with `err is HexColorError`.
pub struct HexColorError {
	Error
pub:
	kind HexColorErrorKind
	ch   rune // the character, for `.char`
}

// msg returns Bevy's message for the error kind.
pub fn (e HexColorError) msg() string {
	return match e.kind {
		.parse { 'Invalid hex string' }
		.length { 'Unexpected length of hex string' }
		.char { 'Invalid hex char' }
	}
}

// srgba_hex parses a CSS-style hex colour: `RGB`, `RGBA`, `RRGGBB` or
// `RRGGBBAA`, with an optional leading `#` (Bevy's `Srgba::hex`).
pub fn srgba_hex(hex string) !Srgba {
	h := if hex.starts_with('#') { hex[1..] } else { hex }
	match h.len {
		3 {
			v := parse_hex_u32(h)!
			l := u8(v >> 8)
			b := u8(v)
			r, g, bb := l & 0x0F, (b & 0xF0) >> 4, b & 0x0F
			return srgba_rgb_u8((r << 4) | r, (g << 4) | g, (bb << 4) | bb)
		}
		4 {
			v := parse_hex_u32(h)!
			l := u8(v >> 8)
			b := u8(v)
			r, g, bb, a := (l & 0xF0) >> 4, l & 0xF, (b & 0xF0) >> 4, b & 0x0F
			return srgba_rgba_u8((r << 4) | r, (g << 4) | g, (bb << 4) | bb, (a << 4) | a)
		}
		6 {
			v := parse_hex_u32(h)!
			return srgba_rgb_u8(u8(v >> 16), u8(v >> 8), u8(v))
		}
		8 {
			v := parse_hex_u32(h)!
			return srgba_rgba_u8(u8(v >> 24), u8(v >> 16), u8(v >> 8), u8(v))
		}
		else {
			return HexColorError{
				kind: .length
			}
		}
	}
}

// parse_hex_u32 is Rust's `u32::from_str_radix(s, 16)` for at most 8 bytes:
// an optional leading `+`, then hex digits only.
fn parse_hex_u32(s string) !u32 {
	digits := if s.starts_with('+') { s[1..] } else { s }
	if digits.len == 0 {
		return HexColorError{
			kind: .parse
		}
	}
	mut v := u32(0)
	for c in digits {
		d := match c {
			`0`...`9` { c - `0` }
			`a`...`f` { c - `a` + 10 }
			`A`...`F` { c - `A` + 10 }
			else {
				return HexColorError{
					kind: .parse
				}
			}
		}
		v = (v << 4) | u32(d)
	}
	return v
}

// to_hex formats the colour as `#RRGGBB`, or `#RRGGBBAA` when not opaque.
pub fn (c Srgba) to_hex() string {
	b := c.to_u8_array()
	if b[3] == 255 {
		return '#${b[0]:02X}${b[1]:02X}${b[2]:02X}'
	}
	return '#${b[0]:02X}${b[1]:02X}${b[2]:02X}${b[3]:02X}'
}

// --- Luminance, Mix, Alpha, distance -------------------------------------------

// luminance returns the luminance of the linear colour.
pub fn (c Srgba) luminance() f32 {
	return c.to_linear_rgba().luminance()
}

// with_luminance scales the linear colour to the target luminance; the
// result is not clamped.
pub fn (c Srgba) with_luminance(luminance f32) Srgba {
	return c.to_linear_rgba().with_luminance(srgba_gamma_function(luminance)).to_srgba()
}

// darker decreases the linear luminance by `amount`, clamping at black.
pub fn (c Srgba) darker(amount f32) Srgba {
	return c.to_linear_rgba().darker(amount).to_srgba()
}

// lighter increases the linear luminance by `amount`, clamping at white.
pub fn (c Srgba) lighter(amount f32) Srgba {
	return c.to_linear_rgba().lighter(amount).to_srgba()
}

// mix interpolates linearly toward `other` by `factor` in sRGB space.
pub fn (c Srgba) mix(other Srgba, factor f32) Srgba {
	n_factor := 1.0 - factor
	return Srgba{
		red:   c.red * n_factor + other.red * factor
		green: c.green * n_factor + other.green * factor
		blue:  c.blue * n_factor + other.blue * factor
		alpha: c.alpha * n_factor + other.alpha * factor
	}
}

// mix_assign replaces the colour with `c.mix(other, factor)`.
pub fn (mut c Srgba) mix_assign(other Srgba, factor f32) {
	c = c.mix(other, factor)
}

// with_alpha returns the colour with alpha replaced.
pub fn (c Srgba) with_alpha(alpha f32) Srgba {
	return Srgba{
		...c
		alpha: alpha
	}
}

// alpha returns the alpha channel (Bevy's `Alpha::alpha`).
pub fn (c Srgba) alpha() f32 {
	return c.alpha
}

// set_alpha sets the alpha channel.
pub fn (mut c Srgba) set_alpha(alpha f32) {
	c.alpha = alpha
}

// is_fully_transparent reports whether alpha <= 0.
pub fn (c Srgba) is_fully_transparent() bool {
	return c.alpha <= 0.0
}

// is_fully_opaque reports whether alpha >= 1.
pub fn (c Srgba) is_fully_opaque() bool {
	return c.alpha >= 1.0
}

// distance_squared is the squared Euclidean distance over red, green and
// blue; alpha is ignored.
pub fn (c Srgba) distance_squared(other Srgba) f32 {
	dr := c.red - other.red
	dg := c.green - other.green
	db := c.blue - other.blue
	return dr * dr + dg * dg + db * db
}

// distance is the Euclidean distance over red, green and blue.
pub fn (c Srgba) distance(other Srgba) f32 {
	return ops.sqrt(c.distance_squared(other))
}

// --- components and packing ----------------------------------------------------

// to_f32_array returns `[red, green, blue, alpha]`.
pub fn (c Srgba) to_f32_array() [4]f32 {
	return [c.red, c.green, c.blue, c.alpha]!
}

// to_f32_array_no_alpha returns `[red, green, blue]`.
pub fn (c Srgba) to_f32_array_no_alpha() [3]f32 {
	return [c.red, c.green, c.blue]!
}

// to_vec4 returns the components as a Vec4.
pub fn (c Srgba) to_vec4() math.Vec4 {
	return math.vec4(c.red, c.green, c.blue, c.alpha)
}

// to_vec3 returns red, green and blue as a Vec3.
pub fn (c Srgba) to_vec3() math.Vec3 {
	return math.vec3(c.red, c.green, c.blue)
}

// srgba_from_f32_array creates an Srgba from `[red, green, blue, alpha]`.
pub fn srgba_from_f32_array(a [4]f32) Srgba {
	return Srgba{a[0], a[1], a[2], a[3]}
}

// srgba_from_f32_array_no_alpha creates an opaque Srgba from `[red, green, blue]`.
pub fn srgba_from_f32_array_no_alpha(a [3]f32) Srgba {
	return Srgba{a[0], a[1], a[2], 1.0}
}

// srgba_from_vec4 creates an Srgba from a Vec4.
pub fn srgba_from_vec4(v math.Vec4) Srgba {
	return Srgba{v.x, v.y, v.z, v.w}
}

// srgba_from_vec3 creates an opaque Srgba from a Vec3.
pub fn srgba_from_vec3(v math.Vec3) Srgba {
	return Srgba{v.x, v.y, v.z, 1.0}
}

// to_u8_array packs each channel as `round(clamp(v, 0, 1) * 255)`.
pub fn (c Srgba) to_u8_array() [4]u8 {
	return [pack_u8(c.red), pack_u8(c.green), pack_u8(c.blue), pack_u8(c.alpha)]!
}

// to_u8_array_no_alpha packs red, green and blue.
pub fn (c Srgba) to_u8_array_no_alpha() [3]u8 {
	return [pack_u8(c.red), pack_u8(c.green), pack_u8(c.blue)]!
}

// srgba_from_u8_array creates an Srgba from 0–255 channels.
pub fn srgba_from_u8_array(a [4]u8) Srgba {
	return Srgba{unpack_u8(a[0]), unpack_u8(a[1]), unpack_u8(a[2]), unpack_u8(a[3])}
}

// srgba_from_u8_array_no_alpha creates an opaque Srgba from 0–255 channels.
pub fn srgba_from_u8_array_no_alpha(a [3]u8) Srgba {
	return Srgba{unpack_u8(a[0]), unpack_u8(a[1]), unpack_u8(a[2]), 1.0}
}

// --- vector space (Bevy's `impl_componentwise_vector_space!`) ------------------

// + adds component-wise, alpha included.
pub fn (a Srgba) + (b Srgba) Srgba {
	return Srgba{a.red + b.red, a.green + b.green, a.blue + b.blue, a.alpha + b.alpha}
}

// - subtracts component-wise, alpha included.
pub fn (a Srgba) - (b Srgba) Srgba {
	return Srgba{a.red - b.red, a.green - b.green, a.blue - b.blue, a.alpha - b.alpha}
}

// neg negates every component (Bevy's unary `-`).
pub fn (c Srgba) neg() Srgba {
	return Srgba{-c.red, -c.green, -c.blue, -c.alpha}
}

// mul_scalar multiplies every component by `s` (Bevy's `c * s`, `s * c`).
pub fn (c Srgba) mul_scalar(s f32) Srgba {
	return Srgba{c.red * s, c.green * s, c.blue * s, c.alpha * s}
}

// div_scalar divides every component by `s`.
pub fn (c Srgba) div_scalar(s f32) Srgba {
	return Srgba{c.red / s, c.green / s, c.blue / s, c.alpha / s}
}

// interpolate_stable is `self * (1 - t) + other * t` (Bevy's
// `StableInterpolate`, through `VectorSpace::lerp`).
pub fn (c Srgba) interpolate_stable(other Srgba, t f32) Srgba {
	return c.mul_scalar(1.0 - t) + other.mul_scalar(t)
}

// --- conversions (Bevy's routes) ------------------------------------------------

// to_srgba returns the colour unchanged.
pub fn (c Srgba) to_srgba() Srgba {
	return c
}

// to_linear_rgba applies the sRGB transfer function to each colour channel
// (Bevy's `From<Srgba> for LinearRgba`).
pub fn (c Srgba) to_linear_rgba() LinearRgba {
	return LinearRgba{
		red:   srgba_gamma_function(c.red)
		green: srgba_gamma_function(c.green)
		blue:  srgba_gamma_function(c.blue)
		alpha: c.alpha
	}
}

// to_xyza converts through LinearRgba.
pub fn (c Srgba) to_xyza() Xyza {
	return c.to_linear_rgba().to_xyza()
}

// to_hwba converts with Smith's HWB formulas (Bevy's `From<Srgba> for Hwba`).
pub fn (c Srgba) to_hwba() Hwba {
	// Based on "HWB - A More Intuitive Hue-Based Color Model" Appendix B
	x_max := fmax(fmax(fmax(0.0, c.red), c.green), c.blue)
	x_min := fmin(fmin(fmin(1.0, c.red), c.green), c.blue)
	chroma := x_max - x_min
	mut hue := f32(0.0)
	if chroma == 0.0 {
		hue = 0.0
	} else if c.red == x_max {
		hue = 60.0 * (c.green - c.blue) / chroma
	} else if c.green == x_max {
		hue = 60.0 * (2.0 + (c.blue - c.red) / chroma)
	} else {
		hue = 60.0 * (4.0 + (c.red - c.green) / chroma)
	}
	if hue < 0.0 {
		hue = 360.0 + hue
	}
	return Hwba{
		hue:       hue
		whiteness: x_min
		blackness: 1.0 - x_max
		alpha:     c.alpha
	}
}

// to_hsva converts through Hwba.
pub fn (c Srgba) to_hsva() Hsva {
	return c.to_hwba().to_hsva()
}

// to_hsla converts through Hsva.
pub fn (c Srgba) to_hsla() Hsla {
	return c.to_hsva().to_hsla()
}
