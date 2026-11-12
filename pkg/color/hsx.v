// Bevy 0.20's hue-based spaces: `Hsla`, `Hsva` and `Hwba`
// (bevy_color/src/hsla.rs, hsva.rs, hwba.rs). Bevy defines HSV by its
// relation to HWB and HSL by its relation to HSV, so conversions chain
// Hsla <-> Hsva <-> Hwba <-> Srgba. Conventions: color/README.md.
module color

import volery.pkg.math
import volery.pkg.math.libm
import volery.pkg.math.ops

// ==== Hsla ======================================================================

// Hsla is hue-saturation-lightness with alpha.
pub struct Hsla {
pub mut:
	hue        f32 // [0.0, 360.0]
	saturation f32 // [0.0, 1.0]
	lightness  f32 // [0.0, 1.0]
	alpha      f32 // [0.0, 1.0]
}

// hsla_black is Bevy's `Gray::BLACK` for Hsla.
pub const hsla_black = Hsla{0.0, 0.0, 0.0, 1.0}
// hsla_white is Bevy's `Gray::WHITE` and `Default` for Hsla.
pub const hsla_white = Hsla{0.0, 0.0, 1.0, 1.0}

// hsla_new creates an Hsla from components (Bevy's `Hsla::new`).
pub fn hsla_new(hue f32, saturation f32, lightness f32, alpha f32) Hsla {
	return Hsla{hue, saturation, lightness, alpha}
}

// hsla_hsl creates an opaque Hsla (Bevy's `Hsla::hsl`).
pub fn hsla_hsl(hue f32, saturation f32, lightness f32) Hsla {
	return Hsla{hue, saturation, lightness, 1.0}
}

// hsla_gray is the grey of the given lightness, 0 black to 1 white.
pub fn hsla_gray(lightness f32) Hsla {
	return hsla_black.mix(hsla_white, lightness)
}

// hsla_sequential_dispersed returns a deterministic, quasi-randomly
// distributed fully saturated colour for `index`, for debug colours: nearby
// indices get distant hues (Bevy's `sequential_dispersed`).
pub fn hsla_sequential_dispersed(index u32) Hsla {
	frac_u32max_golden_ratio := u32(2654435769) // (u32::MAX / Φ) rounded up
	ratio_360 := f32(360.0) / f32(u32(0xFFFF_FFFF))
	// https://extremelearning.com.au/unreasonable-effectiveness-of-quasirandom-sequences/
	hue := f32(index * frac_u32max_golden_ratio) * ratio_360
	return hsla_hsl(hue, 1.0, 0.5)
}

// with_saturation returns the colour with saturation replaced.
pub fn (c Hsla) with_saturation(saturation f32) Hsla {
	return Hsla{
		...c
		saturation: saturation
	}
}

// with_lightness returns the colour with lightness replaced.
pub fn (c Hsla) with_lightness(lightness f32) Hsla {
	return Hsla{
		...c
		lightness: lightness
	}
}

// mix interpolates toward `other` by `factor`; hue takes the shortest way
// round the colour wheel.
pub fn (c Hsla) mix(other Hsla, factor f32) Hsla {
	n_factor := 1.0 - factor
	return Hsla{
		hue:        lerp_hue(c.hue, other.hue, factor)
		saturation: c.saturation * n_factor + other.saturation * factor
		lightness:  c.lightness * n_factor + other.lightness * factor
		alpha:      c.alpha * n_factor + other.alpha * factor
	}
}

// mix_assign replaces the colour with `c.mix(other, factor)`.
pub fn (mut c Hsla) mix_assign(other Hsla, factor f32) {
	c = c.mix(other, factor)
}

// with_alpha returns the colour with alpha replaced.
pub fn (c Hsla) with_alpha(alpha f32) Hsla {
	return Hsla{
		...c
		alpha: alpha
	}
}

// alpha returns the alpha channel.
pub fn (c Hsla) alpha() f32 {
	return c.alpha
}

// set_alpha sets the alpha channel.
pub fn (mut c Hsla) set_alpha(alpha f32) {
	c.alpha = alpha
}

// is_fully_transparent reports whether alpha <= 0.
pub fn (c Hsla) is_fully_transparent() bool {
	return c.alpha <= 0.0
}

// is_fully_opaque reports whether alpha >= 1.
pub fn (c Hsla) is_fully_opaque() bool {
	return c.alpha >= 1.0
}

// with_hue returns the colour with hue replaced.
pub fn (c Hsla) with_hue(hue f32) Hsla {
	return Hsla{
		...c
		hue: hue
	}
}

// hue returns the hue in degrees.
pub fn (c Hsla) hue() f32 {
	return c.hue
}

// set_hue sets the hue in degrees.
pub fn (mut c Hsla) set_hue(hue f32) {
	c.hue = hue
}

// rotate_hue returns the colour with its hue turned by `degrees`, wrapped
// to [0, 360).
pub fn (c Hsla) rotate_hue(degrees f32) Hsla {
	return c.with_hue(ops.rem_euclid(c.hue + degrees, 360.0))
}

// saturation returns the saturation.
pub fn (c Hsla) saturation() f32 {
	return c.saturation
}

// set_saturation sets the saturation.
pub fn (mut c Hsla) set_saturation(saturation f32) {
	c.saturation = saturation
}

// luminance returns the lightness (Bevy's `Luminance` for Hsla).
pub fn (c Hsla) luminance() f32 {
	return c.lightness
}

// with_luminance returns the colour with lightness replaced.
pub fn (c Hsla) with_luminance(lightness f32) Hsla {
	return Hsla{
		...c
		lightness: lightness
	}
}

// darker lowers the lightness by `amount`, clamped to [0, 1].
pub fn (c Hsla) darker(amount f32) Hsla {
	return Hsla{
		...c
		lightness: fclamp(c.lightness - amount, 0.0, 1.0)
	}
}

// lighter raises the lightness by `amount`, at most 1.
pub fn (c Hsla) lighter(amount f32) Hsla {
	return Hsla{
		...c
		lightness: fmin(c.lightness + amount, 1.0)
	}
}

// to_f32_array returns `[hue, saturation, lightness, alpha]`.
pub fn (c Hsla) to_f32_array() [4]f32 {
	return [c.hue, c.saturation, c.lightness, c.alpha]!
}

// to_f32_array_no_alpha returns `[hue, saturation, lightness]`.
pub fn (c Hsla) to_f32_array_no_alpha() [3]f32 {
	return [c.hue, c.saturation, c.lightness]!
}

// to_vec4 returns the components as a Vec4.
pub fn (c Hsla) to_vec4() math.Vec4 {
	return math.vec4(c.hue, c.saturation, c.lightness, c.alpha)
}

// to_vec3 returns hue, saturation and lightness as a Vec3.
pub fn (c Hsla) to_vec3() math.Vec3 {
	return math.vec3(c.hue, c.saturation, c.lightness)
}

// hsla_from_f32_array creates an Hsla from `[hue, saturation, lightness, alpha]`.
pub fn hsla_from_f32_array(a [4]f32) Hsla {
	return Hsla{a[0], a[1], a[2], a[3]}
}

// hsla_from_f32_array_no_alpha creates an opaque Hsla.
pub fn hsla_from_f32_array_no_alpha(a [3]f32) Hsla {
	return Hsla{a[0], a[1], a[2], 1.0}
}

// hsla_from_vec4 creates an Hsla from a Vec4.
pub fn hsla_from_vec4(v math.Vec4) Hsla {
	return Hsla{v.x, v.y, v.z, v.w}
}

// hsla_from_vec3 creates an opaque Hsla from a Vec3.
pub fn hsla_from_vec3(v math.Vec3) Hsla {
	return Hsla{v.x, v.y, v.z, 1.0}
}

// to_hsla returns the colour unchanged.
pub fn (c Hsla) to_hsla() Hsla {
	return c
}

// to_hsva converts HSL to HSV (Wikipedia's "HSL to HSV"; Bevy's
// `From<Hsla> for Hsva`).
pub fn (c Hsla) to_hsva() Hsva {
	value := c.lightness + c.saturation * fmin(c.lightness, 1.0 - c.lightness)
	saturation := if value == 0.0 { f32(0.0) } else { 2.0 * (1.0 - (c.lightness / value)) }
	return Hsva{c.hue, saturation, value, c.alpha}
}

// to_hwba converts through Hsva.
pub fn (c Hsla) to_hwba() Hwba {
	return c.to_hsva().to_hwba()
}

// to_srgba converts through Hsva.
pub fn (c Hsla) to_srgba() Srgba {
	return c.to_hsva().to_srgba()
}

// to_linear_rgba converts through Hsva.
pub fn (c Hsla) to_linear_rgba() LinearRgba {
	return c.to_hsva().to_linear_rgba()
}

// to_xyza converts through Hsva.
pub fn (c Hsla) to_xyza() Xyza {
	return c.to_hsva().to_xyza()
}

// ==== Hsva ======================================================================

// Hsva is hue-saturation-value with alpha.
pub struct Hsva {
pub mut:
	hue        f32 // [0.0, 360.0]
	saturation f32 // [0.0, 1.0]
	value      f32 // [0.0, 1.0]
	alpha      f32 // [0.0, 1.0]
}

// hsva_black is Bevy's `Gray::BLACK` for Hsva.
pub const hsva_black = Hsva{0.0, 0.0, 0.0, 1.0}
// hsva_white is Bevy's `Gray::WHITE` and `Default` for Hsva.
pub const hsva_white = Hsva{0.0, 0.0, 1.0, 1.0}

// hsva_new creates an Hsva from components (Bevy's `Hsva::new`).
pub fn hsva_new(hue f32, saturation f32, value f32, alpha f32) Hsva {
	return Hsva{hue, saturation, value, alpha}
}

// hsva_hsv creates an opaque Hsva (Bevy's `Hsva::hsv`).
pub fn hsva_hsv(hue f32, saturation f32, value f32) Hsva {
	return Hsva{hue, saturation, value, 1.0}
}

// hsva_gray is the grey of the given lightness, 0 black to 1 white.
pub fn hsva_gray(lightness f32) Hsva {
	return hsva_black.mix(hsva_white, lightness)
}

// with_saturation returns the colour with saturation replaced.
pub fn (c Hsva) with_saturation(saturation f32) Hsva {
	return Hsva{
		...c
		saturation: saturation
	}
}

// with_value returns the colour with value replaced.
pub fn (c Hsva) with_value(value f32) Hsva {
	return Hsva{
		...c
		value: value
	}
}

// mix interpolates toward `other` by `factor`; hue takes the shortest way
// round the colour wheel.
pub fn (c Hsva) mix(other Hsva, factor f32) Hsva {
	n_factor := 1.0 - factor
	return Hsva{
		hue:        lerp_hue(c.hue, other.hue, factor)
		saturation: c.saturation * n_factor + other.saturation * factor
		value:      c.value * n_factor + other.value * factor
		alpha:      c.alpha * n_factor + other.alpha * factor
	}
}

// mix_assign replaces the colour with `c.mix(other, factor)`.
pub fn (mut c Hsva) mix_assign(other Hsva, factor f32) {
	c = c.mix(other, factor)
}

// with_alpha returns the colour with alpha replaced.
pub fn (c Hsva) with_alpha(alpha f32) Hsva {
	return Hsva{
		...c
		alpha: alpha
	}
}

// alpha returns the alpha channel.
pub fn (c Hsva) alpha() f32 {
	return c.alpha
}

// set_alpha sets the alpha channel.
pub fn (mut c Hsva) set_alpha(alpha f32) {
	c.alpha = alpha
}

// is_fully_transparent reports whether alpha <= 0.
pub fn (c Hsva) is_fully_transparent() bool {
	return c.alpha <= 0.0
}

// is_fully_opaque reports whether alpha >= 1.
pub fn (c Hsva) is_fully_opaque() bool {
	return c.alpha >= 1.0
}

// with_hue returns the colour with hue replaced.
pub fn (c Hsva) with_hue(hue f32) Hsva {
	return Hsva{
		...c
		hue: hue
	}
}

// hue returns the hue in degrees.
pub fn (c Hsva) hue() f32 {
	return c.hue
}

// set_hue sets the hue in degrees.
pub fn (mut c Hsva) set_hue(hue f32) {
	c.hue = hue
}

// rotate_hue returns the colour with its hue turned by `degrees`, wrapped
// to [0, 360).
pub fn (c Hsva) rotate_hue(degrees f32) Hsva {
	return c.with_hue(ops.rem_euclid(c.hue + degrees, 360.0))
}

// saturation returns the saturation.
pub fn (c Hsva) saturation() f32 {
	return c.saturation
}

// set_saturation sets the saturation.
pub fn (mut c Hsva) set_saturation(saturation f32) {
	c.saturation = saturation
}

// to_f32_array returns `[hue, saturation, value, alpha]`.
pub fn (c Hsva) to_f32_array() [4]f32 {
	return [c.hue, c.saturation, c.value, c.alpha]!
}

// to_f32_array_no_alpha returns `[hue, saturation, value]`.
pub fn (c Hsva) to_f32_array_no_alpha() [3]f32 {
	return [c.hue, c.saturation, c.value]!
}

// to_vec4 returns the components as a Vec4.
pub fn (c Hsva) to_vec4() math.Vec4 {
	return math.vec4(c.hue, c.saturation, c.value, c.alpha)
}

// to_vec3 returns hue, saturation and value as a Vec3.
pub fn (c Hsva) to_vec3() math.Vec3 {
	return math.vec3(c.hue, c.saturation, c.value)
}

// hsva_from_f32_array creates an Hsva from `[hue, saturation, value, alpha]`.
pub fn hsva_from_f32_array(a [4]f32) Hsva {
	return Hsva{a[0], a[1], a[2], a[3]}
}

// hsva_from_f32_array_no_alpha creates an opaque Hsva.
pub fn hsva_from_f32_array_no_alpha(a [3]f32) Hsva {
	return Hsva{a[0], a[1], a[2], 1.0}
}

// hsva_from_vec4 creates an Hsva from a Vec4.
pub fn hsva_from_vec4(v math.Vec4) Hsva {
	return Hsva{v.x, v.y, v.z, v.w}
}

// hsva_from_vec3 creates an opaque Hsva from a Vec3.
pub fn hsva_from_vec3(v math.Vec3) Hsva {
	return Hsva{v.x, v.y, v.z, 1.0}
}

// to_hsva returns the colour unchanged.
pub fn (c Hsva) to_hsva() Hsva {
	return c
}

// to_hsla converts HSV to HSL (Wikipedia's "HSV to HSL"; Bevy's
// `From<Hsva> for Hsla`).
pub fn (c Hsva) to_hsla() Hsla {
	lightness := c.value * (1.0 - c.saturation / 2.0)
	saturation := if lightness == 0.0 || lightness == 1.0 {
		f32(0.0)
	} else {
		(c.value - lightness) / fmin(lightness, 1.0 - lightness)
	}
	return Hsla{c.hue, saturation, lightness, c.alpha}
}

// to_hwba converts HSV to HWB (Wikipedia's "HWB conversion"; Bevy's
// `From<Hsva> for Hwba`).
pub fn (c Hsva) to_hwba() Hwba {
	whiteness := (1.0 - c.saturation) * c.value
	blackness := 1.0 - c.value
	return Hwba{c.hue, whiteness, blackness, c.alpha}
}

// to_srgba converts through Hwba.
pub fn (c Hsva) to_srgba() Srgba {
	return c.to_hwba().to_srgba()
}

// to_linear_rgba converts through Hwba.
pub fn (c Hsva) to_linear_rgba() LinearRgba {
	return c.to_hwba().to_linear_rgba()
}

// to_xyza converts through Hwba.
pub fn (c Hsva) to_xyza() Xyza {
	return c.to_hwba().to_xyza()
}

// ==== Hwba ======================================================================

// Hwba is hue-whiteness-blackness with alpha (Smith's HWB model).
pub struct Hwba {
pub mut:
	hue       f32 // [0.0, 360.0]
	whiteness f32 // [0.0, 1.0]
	blackness f32 // [0.0, 1.0]
	alpha     f32 // [0.0, 1.0]
}

// hwba_black is Bevy's `Gray::BLACK` and `Default` for Hwba.
pub const hwba_black = Hwba{0.0, 0.0, 1.0, 1.0}
// hwba_white is Bevy's `Gray::WHITE` for Hwba.
pub const hwba_white = Hwba{0.0, 1.0, 0.0, 1.0}

// hwba_new creates an Hwba from components (Bevy's `Hwba::new`).
pub fn hwba_new(hue f32, whiteness f32, blackness f32, alpha f32) Hwba {
	return Hwba{hue, whiteness, blackness, alpha}
}

// hwba_hwb creates an opaque Hwba (Bevy's `Hwba::hwb`).
pub fn hwba_hwb(hue f32, whiteness f32, blackness f32) Hwba {
	return Hwba{hue, whiteness, blackness, 1.0}
}

// hwba_gray is the grey of the given lightness, 0 black to 1 white.
pub fn hwba_gray(lightness f32) Hwba {
	return hwba_black.mix(hwba_white, lightness)
}

// with_whiteness returns the colour with whiteness replaced.
pub fn (c Hwba) with_whiteness(whiteness f32) Hwba {
	return Hwba{
		...c
		whiteness: whiteness
	}
}

// with_blackness returns the colour with blackness replaced.
pub fn (c Hwba) with_blackness(blackness f32) Hwba {
	return Hwba{
		...c
		blackness: blackness
	}
}

// mix interpolates toward `other` by `factor`; hue takes the shortest way
// round the colour wheel.
pub fn (c Hwba) mix(other Hwba, factor f32) Hwba {
	n_factor := 1.0 - factor
	return Hwba{
		hue:       lerp_hue(c.hue, other.hue, factor)
		whiteness: c.whiteness * n_factor + other.whiteness * factor
		blackness: c.blackness * n_factor + other.blackness * factor
		alpha:     c.alpha * n_factor + other.alpha * factor
	}
}

// mix_assign replaces the colour with `c.mix(other, factor)`.
pub fn (mut c Hwba) mix_assign(other Hwba, factor f32) {
	c = c.mix(other, factor)
}

// with_alpha returns the colour with alpha replaced.
pub fn (c Hwba) with_alpha(alpha f32) Hwba {
	return Hwba{
		...c
		alpha: alpha
	}
}

// alpha returns the alpha channel.
pub fn (c Hwba) alpha() f32 {
	return c.alpha
}

// set_alpha sets the alpha channel.
pub fn (mut c Hwba) set_alpha(alpha f32) {
	c.alpha = alpha
}

// is_fully_transparent reports whether alpha <= 0.
pub fn (c Hwba) is_fully_transparent() bool {
	return c.alpha <= 0.0
}

// is_fully_opaque reports whether alpha >= 1.
pub fn (c Hwba) is_fully_opaque() bool {
	return c.alpha >= 1.0
}

// with_hue returns the colour with hue replaced.
pub fn (c Hwba) with_hue(hue f32) Hwba {
	return Hwba{
		...c
		hue: hue
	}
}

// hue returns the hue in degrees.
pub fn (c Hwba) hue() f32 {
	return c.hue
}

// set_hue sets the hue in degrees.
pub fn (mut c Hwba) set_hue(hue f32) {
	c.hue = hue
}

// rotate_hue returns the colour with its hue turned by `degrees`, wrapped
// to [0, 360).
pub fn (c Hwba) rotate_hue(degrees f32) Hwba {
	return c.with_hue(ops.rem_euclid(c.hue + degrees, 360.0))
}

// to_f32_array returns `[hue, whiteness, blackness, alpha]`.
pub fn (c Hwba) to_f32_array() [4]f32 {
	return [c.hue, c.whiteness, c.blackness, c.alpha]!
}

// to_f32_array_no_alpha returns `[hue, whiteness, blackness]`.
pub fn (c Hwba) to_f32_array_no_alpha() [3]f32 {
	return [c.hue, c.whiteness, c.blackness]!
}

// to_vec4 returns the components as a Vec4.
pub fn (c Hwba) to_vec4() math.Vec4 {
	return math.vec4(c.hue, c.whiteness, c.blackness, c.alpha)
}

// to_vec3 returns hue, whiteness and blackness as a Vec3.
pub fn (c Hwba) to_vec3() math.Vec3 {
	return math.vec3(c.hue, c.whiteness, c.blackness)
}

// hwba_from_f32_array creates an Hwba from `[hue, whiteness, blackness, alpha]`.
pub fn hwba_from_f32_array(a [4]f32) Hwba {
	return Hwba{a[0], a[1], a[2], a[3]}
}

// hwba_from_f32_array_no_alpha creates an opaque Hwba.
pub fn hwba_from_f32_array_no_alpha(a [3]f32) Hwba {
	return Hwba{a[0], a[1], a[2], 1.0}
}

// hwba_from_vec4 creates an Hwba from a Vec4.
pub fn hwba_from_vec4(v math.Vec4) Hwba {
	return Hwba{v.x, v.y, v.z, v.w}
}

// hwba_from_vec3 creates an opaque Hwba from a Vec3.
pub fn hwba_from_vec3(v math.Vec3) Hwba {
	return Hwba{v.x, v.y, v.z, 1.0}
}

// to_hwba returns the colour unchanged.
pub fn (c Hwba) to_hwba() Hwba {
	return c
}

// to_hsva converts HWB to HSV (Bevy's `From<Hwba> for Hsva`).
pub fn (c Hwba) to_hsva() Hsva {
	value := 1.0 - c.blackness
	saturation := if value != 0.0 { 1.0 - (c.whiteness / value) } else { f32(0.0) }
	return Hsva{c.hue, saturation, value, c.alpha}
}

// to_hsla converts through Hsva.
pub fn (c Hwba) to_hsla() Hsla {
	return c.to_hsva().to_hsla()
}

// to_srgba converts with Smith's HWB formulas (Bevy's `From<Hwba> for
// Srgba`).
pub fn (c Hwba) to_srgba() Srgba {
	// Based on "HWB - A More Intuitive Hue-Based Color Model" Appendix B
	w := c.whiteness
	v := 1.0 - c.blackness
	h := libm.fmodf(c.hue, 360.0) / 60.0
	i_f := ops.floor(h)
	mut f := h - i_f
	i := f32_as_u8(i_f)
	if i % 2 != 0 {
		f = 1.0 - f
	}
	n := w + f * (v - w)
	return match i {
		0 { Srgba{v, n, w, c.alpha} }
		1 { Srgba{n, v, w, c.alpha} }
		2 { Srgba{w, v, n, c.alpha} }
		3 { Srgba{w, n, v, c.alpha} }
		4 { Srgba{n, w, v, c.alpha} }
		5 { Srgba{v, w, n, c.alpha} }
		else { panic('i is bounded in [0, 6)') }
	}
}

// to_linear_rgba converts through Srgba.
pub fn (c Hwba) to_linear_rgba() LinearRgba {
	return c.to_srgba().to_linear_rgba()
}

// to_xyza converts through Srgba.
pub fn (c Hwba) to_xyza() Xyza {
	return c.to_srgba().to_xyza()
}
