// Bevy 0.20's `Color` (bevy_color/src/color.rs): any colour in any of the
// thirteen spaces, as a V sum type. Conversions to a space use that
// space's `to_<space>()` route, so they match Bevy's `From<Color>` bit for
// bit. Luminance, hue, saturation and distance go through the space Bevy
// chooses for each variant (Oklch, HSL or Okhsv). Conventions:
// color/README.md.
module color

import volery.pkg.math
import volery.pkg.math.ops

// Color is a colour in any of the supported spaces (Bevy's `Color` enum).
// Wrap a space with a cast: `Color(srgba_rgb(1, 0, 0))` (Bevy's `From`).
pub type Color = Srgba
	| LinearRgba
	| Hsla
	| Hsva
	| Hwba
	| Laba
	| Lcha
	| Oklaba
	| Oklcha
	| Xyza
	| Okhsla
	| Okhsva
	| Okhwba

// color_white is linear white (Bevy's `Color::WHITE` and `Default`).
pub const color_white = Color(LinearRgba{1.0, 1.0, 1.0, 1.0})
// color_black is linear black (Bevy's `Color::BLACK`).
pub const color_black = Color(LinearRgba{0.0, 0.0, 0.0, 1.0})
// color_none is transparent linear black (Bevy's `Color::NONE`).
pub const color_none = Color(LinearRgba{0.0, 0.0, 0.0, 0.0})

// --- constructors (Bevy's `Color::srgb` and friends) -------------------------------

// srgba creates a Color in Srgba (Bevy's `Color::srgba`).
pub fn srgba(red f32, green f32, blue f32, alpha f32) Color {
	return Srgba{red, green, blue, alpha}
}

// srgb creates a Color in Srgba (Bevy's `Color::srgb`).
pub fn srgb(red f32, green f32, blue f32) Color {
	return Srgba{red, green, blue, 1.0}
}

// linear_rgba creates a Color in LinearRgba (Bevy's `Color::linear_rgba`).
pub fn linear_rgba(red f32, green f32, blue f32, alpha f32) Color {
	return LinearRgba{red, green, blue, alpha}
}

// linear_rgb creates a Color in LinearRgba (Bevy's `Color::linear_rgb`).
pub fn linear_rgb(red f32, green f32, blue f32) Color {
	return LinearRgba{red, green, blue, 1.0}
}

// hsla creates a Color in Hsla (Bevy's `Color::hsla`).
pub fn hsla(hue f32, saturation f32, lightness f32, alpha f32) Color {
	return Hsla{hue, saturation, lightness, alpha}
}

// hsl creates a Color in Hsla (Bevy's `Color::hsl`).
pub fn hsl(hue f32, saturation f32, lightness f32) Color {
	return Hsla{hue, saturation, lightness, 1.0}
}

// hsva creates a Color in Hsva (Bevy's `Color::hsva`).
pub fn hsva(hue f32, saturation f32, value f32, alpha f32) Color {
	return Hsva{hue, saturation, value, alpha}
}

// hsv creates a Color in Hsva (Bevy's `Color::hsv`).
pub fn hsv(hue f32, saturation f32, value f32) Color {
	return Hsva{hue, saturation, value, 1.0}
}

// hwba creates a Color in Hwba (Bevy's `Color::hwba`).
pub fn hwba(hue f32, whiteness f32, blackness f32, alpha f32) Color {
	return Hwba{hue, whiteness, blackness, alpha}
}

// hwb creates a Color in Hwba (Bevy's `Color::hwb`).
pub fn hwb(hue f32, whiteness f32, blackness f32) Color {
	return Hwba{hue, whiteness, blackness, 1.0}
}

// laba creates a Color in Laba (Bevy's `Color::laba`).
pub fn laba(lightness f32, a f32, b f32, alpha f32) Color {
	return Laba{lightness, a, b, alpha}
}

// lab creates a Color in Laba (Bevy's `Color::lab`).
pub fn lab(lightness f32, a f32, b f32) Color {
	return Laba{lightness, a, b, 1.0}
}

// lcha creates a Color in Lcha (Bevy's `Color::lcha`).
pub fn lcha(lightness f32, chroma f32, hue f32, alpha f32) Color {
	return Lcha{lightness, chroma, hue, alpha}
}

// lch creates a Color in Lcha (Bevy's `Color::lch`).
pub fn lch(lightness f32, chroma f32, hue f32) Color {
	return Lcha{lightness, chroma, hue, 1.0}
}

// oklaba creates a Color in Oklaba (Bevy's `Color::oklaba`).
pub fn oklaba(lightness f32, a f32, b f32, alpha f32) Color {
	return Oklaba{lightness, a, b, alpha}
}

// oklab creates a Color in Oklaba (Bevy's `Color::oklab`).
pub fn oklab(lightness f32, a f32, b f32) Color {
	return Oklaba{lightness, a, b, 1.0}
}

// oklcha creates a Color in Oklcha (Bevy's `Color::oklcha`).
pub fn oklcha(lightness f32, chroma f32, hue f32, alpha f32) Color {
	return Oklcha{lightness, chroma, hue, alpha}
}

// oklch creates a Color in Oklcha (Bevy's `Color::oklch`).
pub fn oklch(lightness f32, chroma f32, hue f32) Color {
	return Oklcha{lightness, chroma, hue, 1.0}
}

// xyza creates a Color in Xyza (Bevy's `Color::xyza`).
pub fn xyza(x f32, y f32, z f32, alpha f32) Color {
	return Xyza{x, y, z, alpha}
}

// xyz creates a Color in Xyza (Bevy's `Color::xyz`).
pub fn xyz(x f32, y f32, z f32) Color {
	return Xyza{x, y, z, 1.0}
}

// okhsla creates a Color in Okhsla (Bevy's `Color::okhsla`).
pub fn okhsla(hue f32, saturation f32, lightness f32, alpha f32) Color {
	return Okhsla{hue, saturation, lightness, alpha}
}

// okhsl creates a Color in Okhsla (Bevy's `Color::okhsl`).
pub fn okhsl(hue f32, saturation f32, lightness f32) Color {
	return Okhsla{hue, saturation, lightness, 1.0}
}

// okhsva creates a Color in Okhsva (Bevy's `Color::okhsva`).
pub fn okhsva(hue f32, saturation f32, value f32, alpha f32) Color {
	return Okhsva{hue, saturation, value, alpha}
}

// okhsv creates a Color in Okhsva (Bevy's `Color::okhsv`).
pub fn okhsv(hue f32, saturation f32, value f32) Color {
	return Okhsva{hue, saturation, value, 1.0}
}

// okhwba creates a Color in Okhwba (Bevy's `Color::okhwba`).
pub fn okhwba(hue f32, whiteness f32, blackness f32, alpha f32) Color {
	return Okhwba{hue, whiteness, blackness, alpha}
}

// okhwb creates a Color in Okhwba (Bevy's `Color::okhwb`).
pub fn okhwb(hue f32, whiteness f32, blackness f32) Color {
	return Okhwba{hue, whiteness, blackness, 1.0}
}

// srgb_from_array creates an opaque sRGB Color from `[red, green, blue]`
// (Bevy's `Color::srgb_from_array`).
pub fn srgb_from_array(array [3]f32) Color {
	return Srgba{array[0], array[1], array[2], 1.0}
}

// srgba_u8 creates an sRGB Color from 8-bit components (Bevy's
// `Color::srgba_u8`).
pub fn srgba_u8(red u8, green u8, blue u8, alpha u8) Color {
	return Srgba{f32(red) / 255.0, f32(green) / 255.0, f32(blue) / 255.0, f32(alpha) / 255.0}
}

// srgb_u8 creates an opaque sRGB Color from 8-bit components (Bevy's
// `Color::srgb_u8`).
pub fn srgb_u8(red u8, green u8, blue u8) Color {
	return Srgba{f32(red) / 255.0, f32(green) / 255.0, f32(blue) / 255.0, 1.0}
}

// srgb_u32 creates an opaque sRGB Color from `0x00RRGGBB` (Bevy's
// `Color::srgb_u32`).
pub fn srgb_u32(color u32) Color {
	return srgba_rgb(f32((color >> 16) & 0xff) / 255.0, f32((color >> 8) & 0xff) / 255.0,
		f32(color & 0xff) / 255.0)
}

// srgba_u32 creates an sRGB Color from `0xRRGGBBAA` (Bevy's
// `Color::srgba_u32`).
pub fn srgba_u32(color u32) Color {
	return srgba_new(f32((color >> 24) & 0xff) / 255.0, f32((color >> 16) & 0xff) / 255.0,
		f32((color >> 8) & 0xff) / 255.0, f32(color & 0xff) / 255.0)
}

// --- conversions (Bevy's `From<Color>`) --------------------------------------------

// to_linear converts to LinearRgba (Bevy's `Color::to_linear`).
pub fn (c Color) to_linear() LinearRgba {
	return c.to_linear_rgba()
}

// to_srgba converts to Srgba along Bevy's route from the variant's space.
pub fn (c Color) to_srgba() Srgba {
	return match c {
		Srgba { c }
		LinearRgba { c.to_srgba() }
		Hsla { c.to_srgba() }
		Hsva { c.to_srgba() }
		Hwba { c.to_srgba() }
		Laba { c.to_srgba() }
		Lcha { c.to_srgba() }
		Oklaba { c.to_srgba() }
		Oklcha { c.to_srgba() }
		Xyza { c.to_srgba() }
		Okhsla { c.to_srgba() }
		Okhsva { c.to_srgba() }
		Okhwba { c.to_srgba() }
	}
}

// to_linear_rgba converts to LinearRgba along Bevy's route from the variant's space.
pub fn (c Color) to_linear_rgba() LinearRgba {
	return match c {
		Srgba { c.to_linear_rgba() }
		LinearRgba { c }
		Hsla { c.to_linear_rgba() }
		Hsva { c.to_linear_rgba() }
		Hwba { c.to_linear_rgba() }
		Laba { c.to_linear_rgba() }
		Lcha { c.to_linear_rgba() }
		Oklaba { c.to_linear_rgba() }
		Oklcha { c.to_linear_rgba() }
		Xyza { c.to_linear_rgba() }
		Okhsla { c.to_linear_rgba() }
		Okhsva { c.to_linear_rgba() }
		Okhwba { c.to_linear_rgba() }
	}
}

// to_hsla converts to Hsla along Bevy's route from the variant's space.
pub fn (c Color) to_hsla() Hsla {
	return match c {
		Srgba { c.to_hsla() }
		LinearRgba { c.to_hsla() }
		Hsla { c }
		Hsva { c.to_hsla() }
		Hwba { c.to_hsla() }
		Laba { c.to_hsla() }
		Lcha { c.to_hsla() }
		Oklaba { c.to_hsla() }
		Oklcha { c.to_hsla() }
		Xyza { c.to_hsla() }
		Okhsla { c.to_hsla() }
		Okhsva { c.to_hsla() }
		Okhwba { c.to_hsla() }
	}
}

// to_hsva converts to Hsva along Bevy's route from the variant's space.
pub fn (c Color) to_hsva() Hsva {
	return match c {
		Srgba { c.to_hsva() }
		LinearRgba { c.to_hsva() }
		Hsla { c.to_hsva() }
		Hsva { c }
		Hwba { c.to_hsva() }
		Laba { c.to_hsva() }
		Lcha { c.to_hsva() }
		Oklaba { c.to_hsva() }
		Oklcha { c.to_hsva() }
		Xyza { c.to_hsva() }
		Okhsla { c.to_hsva() }
		Okhsva { c.to_hsva() }
		Okhwba { c.to_hsva() }
	}
}

// to_hwba converts to Hwba along Bevy's route from the variant's space.
pub fn (c Color) to_hwba() Hwba {
	return match c {
		Srgba { c.to_hwba() }
		LinearRgba { c.to_hwba() }
		Hsla { c.to_hwba() }
		Hsva { c.to_hwba() }
		Hwba { c }
		Laba { c.to_hwba() }
		Lcha { c.to_hwba() }
		Oklaba { c.to_hwba() }
		Oklcha { c.to_hwba() }
		Xyza { c.to_hwba() }
		Okhsla { c.to_hwba() }
		Okhsva { c.to_hwba() }
		Okhwba { c.to_hwba() }
	}
}

// to_laba converts to Laba along Bevy's route from the variant's space.
pub fn (c Color) to_laba() Laba {
	return match c {
		Srgba { c.to_laba() }
		LinearRgba { c.to_laba() }
		Hsla { c.to_laba() }
		Hsva { c.to_laba() }
		Hwba { c.to_laba() }
		Laba { c }
		Lcha { c.to_laba() }
		Oklaba { c.to_laba() }
		Oklcha { c.to_laba() }
		Xyza { c.to_laba() }
		Okhsla { c.to_laba() }
		Okhsva { c.to_laba() }
		Okhwba { c.to_laba() }
	}
}

// to_lcha converts to Lcha along Bevy's route from the variant's space.
pub fn (c Color) to_lcha() Lcha {
	return match c {
		Srgba { c.to_lcha() }
		LinearRgba { c.to_lcha() }
		Hsla { c.to_lcha() }
		Hsva { c.to_lcha() }
		Hwba { c.to_lcha() }
		Laba { c.to_lcha() }
		Lcha { c }
		Oklaba { c.to_lcha() }
		Oklcha { c.to_lcha() }
		Xyza { c.to_lcha() }
		Okhsla { c.to_lcha() }
		Okhsva { c.to_lcha() }
		Okhwba { c.to_lcha() }
	}
}

// to_oklaba converts to Oklaba along Bevy's route from the variant's space.
pub fn (c Color) to_oklaba() Oklaba {
	return match c {
		Srgba { c.to_oklaba() }
		LinearRgba { c.to_oklaba() }
		Hsla { c.to_oklaba() }
		Hsva { c.to_oklaba() }
		Hwba { c.to_oklaba() }
		Laba { c.to_oklaba() }
		Lcha { c.to_oklaba() }
		Oklaba { c }
		Oklcha { c.to_oklaba() }
		Xyza { c.to_oklaba() }
		Okhsla { c.to_oklaba() }
		Okhsva { c.to_oklaba() }
		Okhwba { c.to_oklaba() }
	}
}

// to_oklcha converts to Oklcha along Bevy's route from the variant's space.
pub fn (c Color) to_oklcha() Oklcha {
	return match c {
		Srgba { c.to_oklcha() }
		LinearRgba { c.to_oklcha() }
		Hsla { c.to_oklcha() }
		Hsva { c.to_oklcha() }
		Hwba { c.to_oklcha() }
		Laba { c.to_oklcha() }
		Lcha { c.to_oklcha() }
		Oklaba { c.to_oklcha() }
		Oklcha { c }
		Xyza { c.to_oklcha() }
		Okhsla { c.to_oklcha() }
		Okhsva { c.to_oklcha() }
		Okhwba { c.to_oklcha() }
	}
}

// to_xyza converts to Xyza along Bevy's route from the variant's space.
pub fn (c Color) to_xyza() Xyza {
	return match c {
		Srgba { c.to_xyza() }
		LinearRgba { c.to_xyza() }
		Hsla { c.to_xyza() }
		Hsva { c.to_xyza() }
		Hwba { c.to_xyza() }
		Laba { c.to_xyza() }
		Lcha { c.to_xyza() }
		Oklaba { c.to_xyza() }
		Oklcha { c.to_xyza() }
		Xyza { c }
		Okhsla { c.to_xyza() }
		Okhsva { c.to_xyza() }
		Okhwba { c.to_xyza() }
	}
}

// to_okhsla converts to Okhsla along Bevy's route from the variant's space.
pub fn (c Color) to_okhsla() Okhsla {
	return match c {
		Srgba { c.to_okhsla() }
		LinearRgba { c.to_okhsla() }
		Hsla { c.to_okhsla() }
		Hsva { c.to_okhsla() }
		Hwba { c.to_okhsla() }
		Laba { c.to_okhsla() }
		Lcha { c.to_okhsla() }
		Oklaba { c.to_okhsla() }
		Oklcha { c.to_okhsla() }
		Xyza { c.to_okhsla() }
		Okhsla { c }
		Okhsva { c.to_okhsla() }
		Okhwba { c.to_okhsla() }
	}
}

// to_okhsva converts to Okhsva along Bevy's route from the variant's space.
pub fn (c Color) to_okhsva() Okhsva {
	return match c {
		Srgba { c.to_okhsva() }
		LinearRgba { c.to_okhsva() }
		Hsla { c.to_okhsva() }
		Hsva { c.to_okhsva() }
		Hwba { c.to_okhsva() }
		Laba { c.to_okhsva() }
		Lcha { c.to_okhsva() }
		Oklaba { c.to_okhsva() }
		Oklcha { c.to_okhsva() }
		Xyza { c.to_okhsva() }
		Okhsla { c.to_okhsva() }
		Okhsva { c }
		Okhwba { c.to_okhsva() }
	}
}

// to_okhwba converts to Okhwba along Bevy's route from the variant's space.
pub fn (c Color) to_okhwba() Okhwba {
	return match c {
		Srgba { c.to_okhwba() }
		LinearRgba { c.to_okhwba() }
		Hsla { c.to_okhwba() }
		Hsva { c.to_okhwba() }
		Hwba { c.to_okhwba() }
		Laba { c.to_okhwba() }
		Lcha { c.to_okhwba() }
		Oklaba { c.to_okhwba() }
		Oklcha { c.to_okhwba() }
		Xyza { c.to_okhwba() }
		Okhsla { c.to_okhwba() }
		Okhsva { c.to_okhwba() }
		Okhwba { c }
	}
}

// --- Alpha ----------------------------------------------------------------------------

// with_alpha returns the colour with alpha replaced, in the same space.
pub fn (c Color) with_alpha(alpha f32) Color {
	return match c {
		Srgba { Color(c.with_alpha(alpha)) }
		LinearRgba { Color(c.with_alpha(alpha)) }
		Hsla { Color(c.with_alpha(alpha)) }
		Hsva { Color(c.with_alpha(alpha)) }
		Hwba { Color(c.with_alpha(alpha)) }
		Laba { Color(c.with_alpha(alpha)) }
		Lcha { Color(c.with_alpha(alpha)) }
		Oklaba { Color(c.with_alpha(alpha)) }
		Oklcha { Color(c.with_alpha(alpha)) }
		Xyza { Color(c.with_alpha(alpha)) }
		Okhsla { Color(c.with_alpha(alpha)) }
		Okhsva { Color(c.with_alpha(alpha)) }
		Okhwba { Color(c.with_alpha(alpha)) }
	}
}

// alpha returns the alpha channel.
pub fn (c Color) alpha() f32 {
	return match c {
		Srgba { c.alpha }
		LinearRgba { c.alpha }
		Hsla { c.alpha }
		Hsva { c.alpha }
		Hwba { c.alpha }
		Laba { c.alpha }
		Lcha { c.alpha }
		Oklaba { c.alpha }
		Oklcha { c.alpha }
		Xyza { c.alpha }
		Okhsla { c.alpha }
		Okhsva { c.alpha }
		Okhwba { c.alpha }
	}
}

// set_alpha sets the alpha channel, keeping the space.
pub fn (mut c Color) set_alpha(alpha f32) {
	c = c.with_alpha(alpha)
}

// is_fully_transparent reports whether alpha <= 0.
pub fn (c Color) is_fully_transparent() bool {
	return c.alpha() <= 0.0
}

// is_fully_opaque reports whether alpha >= 1.
pub fn (c Color) is_fully_opaque() bool {
	return c.alpha() >= 1.0
}

// --- Luminance (Oklch for HSV, HWB, Okhsv, Okhwb, as Bevy) -------------------------

// luminance returns the luminance in the variant's space, or in Oklch for
// Hsva, Hwba, Okhsva and Okhwba (Bevy's `ChosenColorSpace`).
pub fn (c Color) luminance() f32 {
	return match c {
		Srgba { c.luminance() }
		LinearRgba { c.luminance() }
		Hsla { c.luminance() }
		Hsva { c.to_oklcha().luminance() }
		Hwba { c.to_oklcha().luminance() }
		Laba { c.luminance() }
		Lcha { c.luminance() }
		Oklaba { c.luminance() }
		Oklcha { c.luminance() }
		Xyza { c.luminance() }
		Okhsla { c.luminance() }
		Okhsva { c.to_oklcha().luminance() }
		Okhwba { c.to_oklcha().luminance() }
	}
}

// with_luminance returns the colour with luminance replaced (not clamped), in the variant's space or through Oklch as Bevy does.
pub fn (c Color) with_luminance(value f32) Color {
	return match c {
		Srgba { Color(c.with_luminance(value)) }
		LinearRgba { Color(c.with_luminance(value)) }
		Hsla { Color(c.with_luminance(value)) }
		Hsva { Color(c.to_oklcha().with_luminance(value).to_hsva()) }
		Hwba { Color(c.to_oklcha().with_luminance(value).to_hwba()) }
		Laba { Color(c.with_luminance(value)) }
		Lcha { Color(c.with_luminance(value)) }
		Oklaba { Color(c.with_luminance(value)) }
		Oklcha { Color(c.with_luminance(value)) }
		Xyza { Color(c.with_luminance(value)) }
		Okhsla { Color(c.with_luminance(value)) }
		Okhsva { Color(c.to_oklcha().with_luminance(value).to_okhsva()) }
		Okhwba { Color(c.to_oklcha().with_luminance(value).to_okhwba()) }
	}
}

// darker lowers the luminance by `amount`, in the variant's space or through Oklch as Bevy does.
pub fn (c Color) darker(amount f32) Color {
	return match c {
		Srgba { Color(c.darker(amount)) }
		LinearRgba { Color(c.darker(amount)) }
		Hsla { Color(c.darker(amount)) }
		Hsva { Color(c.to_oklcha().darker(amount).to_hsva()) }
		Hwba { Color(c.to_oklcha().darker(amount).to_hwba()) }
		Laba { Color(c.darker(amount)) }
		Lcha { Color(c.darker(amount)) }
		Oklaba { Color(c.darker(amount)) }
		Oklcha { Color(c.darker(amount)) }
		Xyza { Color(c.darker(amount)) }
		Okhsla { Color(c.darker(amount)) }
		Okhsva { Color(c.to_oklcha().darker(amount).to_okhsva()) }
		Okhwba { Color(c.to_oklcha().darker(amount).to_okhwba()) }
	}
}

// lighter raises the luminance by `amount`, in the variant's space or through Oklch as Bevy does.
pub fn (c Color) lighter(amount f32) Color {
	return match c {
		Srgba { Color(c.lighter(amount)) }
		LinearRgba { Color(c.lighter(amount)) }
		Hsla { Color(c.lighter(amount)) }
		Hsva { Color(c.to_oklcha().lighter(amount).to_hsva()) }
		Hwba { Color(c.to_oklcha().lighter(amount).to_hwba()) }
		Laba { Color(c.lighter(amount)) }
		Lcha { Color(c.lighter(amount)) }
		Oklaba { Color(c.lighter(amount)) }
		Oklcha { Color(c.lighter(amount)) }
		Xyza { Color(c.lighter(amount)) }
		Okhsla { Color(c.lighter(amount)) }
		Okhsva { Color(c.to_oklcha().lighter(amount).to_okhsva()) }
		Okhwba { Color(c.to_oklcha().lighter(amount).to_okhwba()) }
	}
}

// --- Hue (Oklch for sRGB, linear, Lab, Oklab, XYZ, as Bevy) --------------------------

// with_hue returns the colour with hue replaced, in the variant's space or
// through Oklch for spaces without a hue.
pub fn (c Color) with_hue(hue f32) Color {
	return match c {
		Srgba { Color(c.to_oklcha().with_hue(hue).to_srgba()) }
		LinearRgba { Color(c.to_oklcha().with_hue(hue).to_linear_rgba()) }
		Hsla { Color(c.with_hue(hue)) }
		Hsva { Color(c.with_hue(hue)) }
		Hwba { Color(c.with_hue(hue)) }
		Laba { Color(c.to_oklcha().with_hue(hue).to_laba()) }
		Lcha { Color(c.with_hue(hue)) }
		Oklaba { Color(c.to_oklcha().with_hue(hue).to_oklaba()) }
		Oklcha { Color(c.with_hue(hue)) }
		Xyza { Color(c.to_oklcha().with_hue(hue).to_xyza()) }
		Okhsla { Color(c.with_hue(hue)) }
		Okhsva { Color(c.with_hue(hue)) }
		Okhwba { Color(c.with_hue(hue)) }
	}
}

// hue returns the hue in degrees, through Oklch for spaces without a hue.
pub fn (c Color) hue() f32 {
	return match c {
		Srgba { c.to_oklcha().hue }
		LinearRgba { c.to_oklcha().hue }
		Hsla { c.hue }
		Hsva { c.hue }
		Hwba { c.hue }
		Laba { c.to_oklcha().hue }
		Lcha { c.hue }
		Oklaba { c.to_oklcha().hue }
		Oklcha { c.hue }
		Xyza { c.to_oklcha().hue }
		Okhsla { c.hue }
		Okhsva { c.hue }
		Okhwba { c.hue }
	}
}

// set_hue sets the hue (Bevy: `*self = self.with_hue(hue)`).
pub fn (mut c Color) set_hue(hue f32) {
	c = c.with_hue(hue)
}

// rotate_hue returns the colour with its hue turned by `degrees`, wrapped
// to [0, 360).
pub fn (c Color) rotate_hue(degrees f32) Color {
	return c.with_hue(ops.rem_euclid(c.hue() + degrees, 360.0))
}

// --- Saturation (HSL, or Okhsv for Okhwb, as Bevy) ---------------------------------

// with_saturation returns the colour with saturation replaced, in the
// variant's space or through HSL (Okhsv for Okhwba).
pub fn (c Color) with_saturation(saturation f32) Color {
	return match c {
		Srgba { Color(c.to_hsla().with_saturation(saturation).to_srgba()) }
		LinearRgba { Color(c.to_hsla().with_saturation(saturation).to_linear_rgba()) }
		Hsla { Color(c.with_saturation(saturation)) }
		Hsva { Color(c.with_saturation(saturation)) }
		Hwba { Color(c.to_hsla().with_saturation(saturation).to_hwba()) }
		Laba { Color(c.to_hsla().with_saturation(saturation).to_laba()) }
		Lcha { Color(c.to_hsla().with_saturation(saturation).to_lcha()) }
		Oklaba { Color(c.to_hsla().with_saturation(saturation).to_oklaba()) }
		Oklcha { Color(c.to_hsla().with_saturation(saturation).to_oklcha()) }
		Xyza { Color(c.to_hsla().with_saturation(saturation).to_xyza()) }
		Okhsla { Color(c.with_saturation(saturation)) }
		Okhsva { Color(c.with_saturation(saturation)) }
		Okhwba { Color(c.to_okhsva().with_saturation(saturation).to_okhwba()) }
	}
}

// saturation returns the saturation, through HSL (Okhsv for Okhwba) for
// spaces without one.
pub fn (c Color) saturation() f32 {
	return match c {
		Srgba { c.to_hsla().saturation }
		LinearRgba { c.to_hsla().saturation }
		Hsla { c.saturation }
		Hsva { c.saturation }
		Hwba { c.to_hsla().saturation }
		Laba { c.to_hsla().saturation }
		Lcha { c.to_hsla().saturation }
		Oklaba { c.to_hsla().saturation }
		Oklcha { c.to_hsla().saturation }
		Xyza { c.to_hsla().saturation }
		Okhsla { c.saturation }
		Okhsva { c.saturation }
		Okhwba { c.to_okhsva().saturation }
	}
}

// set_saturation sets the saturation (Bevy: `*self = self.with_saturation(s)`).
pub fn (mut c Color) set_saturation(saturation f32) {
	c = c.with_saturation(saturation)
}

// --- Mix, distance, interpolation --------------------------------------------------

// mix interpolates toward `other` by `factor` in this colour's space;
// `other` is converted to it first.
pub fn (c Color) mix(other Color, factor f32) Color {
	return match c {
		Srgba { Color(c.mix(other.to_srgba(), factor)) }
		LinearRgba { Color(c.mix(other.to_linear_rgba(), factor)) }
		Hsla { Color(c.mix(other.to_hsla(), factor)) }
		Hsva { Color(c.mix(other.to_hsva(), factor)) }
		Hwba { Color(c.mix(other.to_hwba(), factor)) }
		Laba { Color(c.mix(other.to_laba(), factor)) }
		Lcha { Color(c.mix(other.to_lcha(), factor)) }
		Oklaba { Color(c.mix(other.to_oklaba(), factor)) }
		Oklcha { Color(c.mix(other.to_oklcha(), factor)) }
		Xyza { Color(c.mix(other.to_xyza(), factor)) }
		Okhsla { Color(c.mix(other.to_okhsla(), factor)) }
		Okhsva { Color(c.mix(other.to_okhsva(), factor)) }
		Okhwba { Color(c.mix(other.to_okhwba(), factor)) }
	}
}

// mix_assign replaces the colour with `c.mix(other, factor)`.
pub fn (mut c Color) mix_assign(other Color, factor f32) {
	c = c.mix(other, factor)
}

// distance_squared is the squared Euclidean distance in this colour's
// space for sRGB, linear, Oklab and Oklch, and in Oklch otherwise; `other`
// is converted to that space.
pub fn (c Color) distance_squared(other Color) f32 {
	return match c {
		Srgba { c.distance_squared(other.to_srgba()) }
		LinearRgba { c.distance_squared(other.to_linear_rgba()) }
		Hsla { c.to_oklcha().distance_squared(other.to_oklcha()) }
		Hsva { c.to_oklcha().distance_squared(other.to_oklcha()) }
		Hwba { c.to_oklcha().distance_squared(other.to_oklcha()) }
		Laba { c.to_oklcha().distance_squared(other.to_oklcha()) }
		Lcha { c.to_oklcha().distance_squared(other.to_oklcha()) }
		Oklaba { c.distance_squared(other.to_oklaba()) }
		Oklcha { c.distance_squared(other.to_oklcha()) }
		Xyza { c.to_oklcha().distance_squared(other.to_oklcha()) }
		Okhsla { c.to_oklcha().distance_squared(other.to_oklcha()) }
		Okhsva { c.to_oklcha().distance_squared(other.to_oklcha()) }
		Okhwba { c.to_oklcha().distance_squared(other.to_oklcha()) }
	}
}

// distance is the Euclidean distance (see distance_squared).
pub fn (c Color) distance(other Color) f32 {
	return ops.sqrt(c.distance_squared(other))
}

// try_interpolate_stable mixes two colours of the same space by `t`, or
// fails with a MismatchedUnitsError if their spaces differ (Bevy's
// `TryStableInterpolate` for Color).
pub fn (c Color) try_interpolate_stable(other Color, t f32) !Color {
	match c {
		Srgba {
			if other is Srgba {
				return Color(c.mix(other, t))
			}
		}
		LinearRgba {
			if other is LinearRgba {
				return Color(c.mix(other, t))
			}
		}
		Hsla {
			if other is Hsla {
				return Color(c.mix(other, t))
			}
		}
		Hsva {
			if other is Hsva {
				return Color(c.mix(other, t))
			}
		}
		Hwba {
			if other is Hwba {
				return Color(c.mix(other, t))
			}
		}
		Laba {
			if other is Laba {
				return Color(c.mix(other, t))
			}
		}
		Lcha {
			if other is Lcha {
				return Color(c.mix(other, t))
			}
		}
		Oklaba {
			if other is Oklaba {
				return Color(c.mix(other, t))
			}
		}
		Oklcha {
			if other is Oklcha {
				return Color(c.mix(other, t))
			}
		}
		Xyza {
			if other is Xyza {
				return Color(c.mix(other, t))
			}
		}
		Okhsla {
			if other is Okhsla {
				return Color(c.mix(other, t))
			}
		}
		Okhsva {
			if other is Okhsva {
				return Color(c.mix(other, t))
			}
		}
		Okhwba {
			if other is Okhwba {
				return Color(c.mix(other, t))
			}
		}
	}
	return math.MismatchedUnitsError{}
}
