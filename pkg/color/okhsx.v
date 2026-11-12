// Bevy 0.20's Okhsl, Okhsv and Okhwb spaces: `Okhsla`, `Okhsva` and
// `Okhwba` (bevy_color/src/okhsla.rs, okhsva.rs, okhwba.rs). Okhsl and Okhsv
// convert directly with Oklaba (okcolor_convert.v), Okhwb with Okhsv; every
// other space goes along Bevy's routes (routes.v). Conventions:
// color/README.md.
module color

import volery.pkg.math
import volery.pkg.math.ops

// ==== Okhsla ====================================================================

// Okhsla is Bevy's `Okhsla`: Okhsl (hue, saturation, lightness on Oklab) with alpha.
pub struct Okhsla {
pub mut:
	hue        f32 // [0.0, 360.0]
	saturation f32 // [0.0, 1.0]
	lightness  f32 // [0.0, 1.0]
	alpha      f32 // [0.0, 1.0]
}

// okhsla_black is Bevy's `Gray::BLACK` for Okhsla.
pub const okhsla_black = Okhsla{0.0, 0.0, 0.0, 1.0}
// okhsla_white is Bevy's `Gray::WHITE` for Okhsla.
pub const okhsla_white = Okhsla{0.0, 0.0, 1.0, 1.0}
// okhsla_zero has every component 0, alpha included (`VectorSpace::ZERO`).
pub const okhsla_zero = Okhsla{0.0, 0.0, 0.0, 0.0}

// okhsla_new creates a Okhsla from components (Bevy's `Okhsla::new`).
pub fn okhsla_new(hue f32, saturation f32, lightness f32, alpha f32) Okhsla {
	return Okhsla{hue, saturation, lightness, alpha}
}

// okhsla_hsl creates an opaque Okhsla (Bevy's `Okhsla::hsl`).
pub fn okhsla_hsl(hue f32, saturation f32, lightness f32) Okhsla {
	return Okhsla{hue, saturation, lightness, 1.0}
}

// okhsla_gray is the grey of the given lightness, 0 black to 1 white (Bevy's `Gray::gray`).
pub fn okhsla_gray(lightness f32) Okhsla {
	return okhsla_black.mix(okhsla_white, lightness)
}

// okhsla_sequential_dispersed returns a deterministic, quasi-randomly
// distributed colour for `index`, for debug colours: nearby indices get
// distant hues (Bevy's `Okhsla::sequential_dispersed`).
pub fn okhsla_sequential_dispersed(index u32) Okhsla {
	frac_u32max_golden_ratio := u32(2654435769) // (u32::MAX / Φ) rounded up
	ratio_360 := f32(360.0) / f32(u32(0xFFFF_FFFF))
	// https://extremelearning.com.au/unreasonable-effectiveness-of-quasirandom-sequences/
	hue := f32(index * frac_u32max_golden_ratio) * ratio_360
	return okhsla_hsl(hue, 1.0, 0.5)
}

// with_saturation returns the colour with saturation replaced.
pub fn (c Okhsla) with_saturation(saturation f32) Okhsla {
	return Okhsla{
		...c
		saturation: saturation
	}
}

// with_lightness returns the colour with lightness replaced.
pub fn (c Okhsla) with_lightness(lightness f32) Okhsla {
	return Okhsla{
		...c
		lightness: lightness
	}
}

// mix interpolates toward `other` by `factor`; hue takes the shortest way
// round the colour wheel.
pub fn (c Okhsla) mix(other Okhsla, factor f32) Okhsla {
	n_factor := 1.0 - factor
	return Okhsla{
		hue:        lerp_hue(c.hue, other.hue, factor)
		saturation: c.saturation * n_factor + other.saturation * factor
		lightness:  c.lightness * n_factor + other.lightness * factor
		alpha:      c.alpha * n_factor + other.alpha * factor
	}
}

// mix_assign replaces the colour with `c.mix(other, factor)`.
pub fn (mut c Okhsla) mix_assign(other Okhsla, factor f32) {
	c = c.mix(other, factor)
}

// with_alpha returns the colour with alpha replaced.
pub fn (c Okhsla) with_alpha(alpha f32) Okhsla {
	return Okhsla{
		...c
		alpha: alpha
	}
}

// alpha returns the alpha channel.
pub fn (c Okhsla) alpha() f32 {
	return c.alpha
}

// set_alpha sets the alpha channel.
pub fn (mut c Okhsla) set_alpha(alpha f32) {
	c.alpha = alpha
}

// is_fully_transparent reports whether alpha <= 0.
pub fn (c Okhsla) is_fully_transparent() bool {
	return c.alpha <= 0.0
}

// is_fully_opaque reports whether alpha >= 1.
pub fn (c Okhsla) is_fully_opaque() bool {
	return c.alpha >= 1.0
}

// with_hue returns the colour with hue replaced.
pub fn (c Okhsla) with_hue(hue f32) Okhsla {
	return Okhsla{
		...c
		hue: hue
	}
}

// hue returns the hue in degrees.
pub fn (c Okhsla) hue() f32 {
	return c.hue
}

// set_hue sets the hue in degrees.
pub fn (mut c Okhsla) set_hue(hue f32) {
	c.hue = hue
}

// rotate_hue returns the colour with its hue turned by `degrees`, wrapped
// to [0, 360).
pub fn (c Okhsla) rotate_hue(degrees f32) Okhsla {
	return c.with_hue(ops.rem_euclid(c.hue + degrees, 360.0))
}

// saturation returns the saturation.
pub fn (c Okhsla) saturation() f32 {
	return c.saturation
}

// set_saturation sets the saturation.
pub fn (mut c Okhsla) set_saturation(saturation f32) {
	c.saturation = saturation
}

// luminance returns the lightness (Bevy's `Luminance` for Okhsla).
pub fn (c Okhsla) luminance() f32 {
	return c.lightness
}

// with_luminance returns the colour with lightness replaced; not clamped.
pub fn (c Okhsla) with_luminance(lightness f32) Okhsla {
	return Okhsla{
		...c
		lightness: lightness
	}
}

// darker lowers the lightness by `amount`, clamped to [0, 1].
pub fn (c Okhsla) darker(amount f32) Okhsla {
	return Okhsla{
		...c
		lightness: fclamp(c.lightness - amount, 0.0, 1.0)
	}
}

// lighter raises the lightness by `amount`, at most 1.
pub fn (c Okhsla) lighter(amount f32) Okhsla {
	return Okhsla{
		...c
		lightness: fmin(c.lightness + amount, 1.0)
	}
}

// to_f32_array returns `[hue, saturation, lightness, alpha]`.
pub fn (c Okhsla) to_f32_array() [4]f32 {
	return [c.hue, c.saturation, c.lightness, c.alpha]!
}

// to_f32_array_no_alpha returns `[hue, saturation, lightness]`.
pub fn (c Okhsla) to_f32_array_no_alpha() [3]f32 {
	return [c.hue, c.saturation, c.lightness]!
}

// to_vec4 returns the components as a Vec4.
pub fn (c Okhsla) to_vec4() math.Vec4 {
	return math.vec4(c.hue, c.saturation, c.lightness, c.alpha)
}

// to_vec3 returns the three colour components as a Vec3.
pub fn (c Okhsla) to_vec3() math.Vec3 {
	return math.vec3(c.hue, c.saturation, c.lightness)
}

// okhsla_from_f32_array creates a Okhsla from `[hue, saturation, lightness, alpha]`.
pub fn okhsla_from_f32_array(a [4]f32) Okhsla {
	return Okhsla{a[0], a[1], a[2], a[3]}
}

// okhsla_from_f32_array_no_alpha creates an opaque Okhsla.
pub fn okhsla_from_f32_array_no_alpha(a [3]f32) Okhsla {
	return Okhsla{a[0], a[1], a[2], 1.0}
}

// okhsla_from_vec4 creates a Okhsla from a Vec4.
pub fn okhsla_from_vec4(v math.Vec4) Okhsla {
	return Okhsla{v.x, v.y, v.z, v.w}
}

// okhsla_from_vec3 creates an opaque Okhsla from a Vec3.
pub fn okhsla_from_vec3(v math.Vec3) Okhsla {
	return Okhsla{v.x, v.y, v.z, 1.0}
}

// + adds component-wise, alpha included (Bevy's `impl_componentwise_vector_space!`).
pub fn (a Okhsla) + (b Okhsla) Okhsla {
	return Okhsla{a.hue + b.hue, a.saturation + b.saturation, a.lightness + b.lightness, a.alpha + b.alpha}
}

// - subtracts component-wise, alpha included.
pub fn (a Okhsla) - (b Okhsla) Okhsla {
	return Okhsla{a.hue - b.hue, a.saturation - b.saturation, a.lightness - b.lightness, a.alpha - b.alpha}
}

// neg negates every component (Bevy's unary `-`).
pub fn (c Okhsla) neg() Okhsla {
	return Okhsla{-c.hue, -c.saturation, -c.lightness, -c.alpha}
}

// mul_scalar multiplies every component by `s`.
pub fn (c Okhsla) mul_scalar(s f32) Okhsla {
	return Okhsla{c.hue * s, c.saturation * s, c.lightness * s, c.alpha * s}
}

// div_scalar divides every component by `s`.
pub fn (c Okhsla) div_scalar(s f32) Okhsla {
	return Okhsla{c.hue / s, c.saturation / s, c.lightness / s, c.alpha / s}
}

// interpolate_stable is `self * (1 - t) + other * t` (Bevy's
// `StableInterpolate`, through `VectorSpace::lerp`).
pub fn (c Okhsla) interpolate_stable(other Okhsla, t f32) Okhsla {
	return c.mul_scalar(1.0 - t) + other.mul_scalar(t)
}

// to_okhsla returns the colour unchanged.
pub fn (c Okhsla) to_okhsla() Okhsla {
	return c
}

// ==== Okhsva ====================================================================

// Okhsva is Bevy's `Okhsva`: Okhsv (hue, saturation, value on Oklab) with alpha.
pub struct Okhsva {
pub mut:
	hue        f32 // [0.0, 360.0]
	saturation f32 // [0.0, 1.0]
	value      f32 // [0.0, 1.0]
	alpha      f32 // [0.0, 1.0]
}

// okhsva_black is Bevy's `Gray::BLACK` for Okhsva.
pub const okhsva_black = Okhsva{0.0, 0.0, 0.0, 1.0}
// okhsva_white is Bevy's `Gray::WHITE` for Okhsva.
pub const okhsva_white = Okhsva{0.0, 0.0, 1.0, 1.0}

// okhsva_new creates a Okhsva from components (Bevy's `Okhsva::new`).
pub fn okhsva_new(hue f32, saturation f32, value f32, alpha f32) Okhsva {
	return Okhsva{hue, saturation, value, alpha}
}

// okhsva_hsv creates an opaque Okhsva (Bevy's `Okhsva::hsv`).
pub fn okhsva_hsv(hue f32, saturation f32, value f32) Okhsva {
	return Okhsva{hue, saturation, value, 1.0}
}

// okhsva_gray is the grey of the given lightness, 0 black to 1 white (Bevy's `Gray::gray`).
pub fn okhsva_gray(lightness f32) Okhsva {
	return okhsva_black.mix(okhsva_white, lightness)
}

// with_saturation returns the colour with saturation replaced.
pub fn (c Okhsva) with_saturation(saturation f32) Okhsva {
	return Okhsva{
		...c
		saturation: saturation
	}
}

// with_value returns the colour with value replaced.
pub fn (c Okhsva) with_value(value f32) Okhsva {
	return Okhsva{
		...c
		value: value
	}
}

// mix interpolates toward `other` by `factor`; hue takes the shortest way
// round the colour wheel.
pub fn (c Okhsva) mix(other Okhsva, factor f32) Okhsva {
	n_factor := 1.0 - factor
	return Okhsva{
		hue:        lerp_hue(c.hue, other.hue, factor)
		saturation: c.saturation * n_factor + other.saturation * factor
		value:      c.value * n_factor + other.value * factor
		alpha:      c.alpha * n_factor + other.alpha * factor
	}
}

// mix_assign replaces the colour with `c.mix(other, factor)`.
pub fn (mut c Okhsva) mix_assign(other Okhsva, factor f32) {
	c = c.mix(other, factor)
}

// with_alpha returns the colour with alpha replaced.
pub fn (c Okhsva) with_alpha(alpha f32) Okhsva {
	return Okhsva{
		...c
		alpha: alpha
	}
}

// alpha returns the alpha channel.
pub fn (c Okhsva) alpha() f32 {
	return c.alpha
}

// set_alpha sets the alpha channel.
pub fn (mut c Okhsva) set_alpha(alpha f32) {
	c.alpha = alpha
}

// is_fully_transparent reports whether alpha <= 0.
pub fn (c Okhsva) is_fully_transparent() bool {
	return c.alpha <= 0.0
}

// is_fully_opaque reports whether alpha >= 1.
pub fn (c Okhsva) is_fully_opaque() bool {
	return c.alpha >= 1.0
}

// with_hue returns the colour with hue replaced.
pub fn (c Okhsva) with_hue(hue f32) Okhsva {
	return Okhsva{
		...c
		hue: hue
	}
}

// hue returns the hue in degrees.
pub fn (c Okhsva) hue() f32 {
	return c.hue
}

// set_hue sets the hue in degrees.
pub fn (mut c Okhsva) set_hue(hue f32) {
	c.hue = hue
}

// rotate_hue returns the colour with its hue turned by `degrees`, wrapped
// to [0, 360).
pub fn (c Okhsva) rotate_hue(degrees f32) Okhsva {
	return c.with_hue(ops.rem_euclid(c.hue + degrees, 360.0))
}

// saturation returns the saturation.
pub fn (c Okhsva) saturation() f32 {
	return c.saturation
}

// set_saturation sets the saturation.
pub fn (mut c Okhsva) set_saturation(saturation f32) {
	c.saturation = saturation
}

// to_f32_array returns `[hue, saturation, value, alpha]`.
pub fn (c Okhsva) to_f32_array() [4]f32 {
	return [c.hue, c.saturation, c.value, c.alpha]!
}

// to_f32_array_no_alpha returns `[hue, saturation, value]`.
pub fn (c Okhsva) to_f32_array_no_alpha() [3]f32 {
	return [c.hue, c.saturation, c.value]!
}

// to_vec4 returns the components as a Vec4.
pub fn (c Okhsva) to_vec4() math.Vec4 {
	return math.vec4(c.hue, c.saturation, c.value, c.alpha)
}

// to_vec3 returns the three colour components as a Vec3.
pub fn (c Okhsva) to_vec3() math.Vec3 {
	return math.vec3(c.hue, c.saturation, c.value)
}

// okhsva_from_f32_array creates a Okhsva from `[hue, saturation, value, alpha]`.
pub fn okhsva_from_f32_array(a [4]f32) Okhsva {
	return Okhsva{a[0], a[1], a[2], a[3]}
}

// okhsva_from_f32_array_no_alpha creates an opaque Okhsva.
pub fn okhsva_from_f32_array_no_alpha(a [3]f32) Okhsva {
	return Okhsva{a[0], a[1], a[2], 1.0}
}

// okhsva_from_vec4 creates a Okhsva from a Vec4.
pub fn okhsva_from_vec4(v math.Vec4) Okhsva {
	return Okhsva{v.x, v.y, v.z, v.w}
}

// okhsva_from_vec3 creates an opaque Okhsva from a Vec3.
pub fn okhsva_from_vec3(v math.Vec3) Okhsva {
	return Okhsva{v.x, v.y, v.z, 1.0}
}

// to_okhsva returns the colour unchanged.
pub fn (c Okhsva) to_okhsva() Okhsva {
	return c
}

// ==== Okhwba ====================================================================

// Okhwba is Bevy's `Okhwba`: Okhwb (hue, whiteness, blackness on Oklab) with alpha.
pub struct Okhwba {
pub mut:
	hue       f32 // [0.0, 360.0]
	whiteness f32 // [0.0, 1.0]
	blackness f32 // [0.0, 1.0]
	alpha     f32 // [0.0, 1.0]
}

// okhwba_black is Bevy's `Gray::BLACK` for Okhwba.
pub const okhwba_black = Okhwba{0.0, 0.0, 1.0, 1.0}
// okhwba_white is Bevy's `Gray::WHITE` for Okhwba.
pub const okhwba_white = Okhwba{0.0, 1.0, 0.0, 1.0}

// okhwba_new creates a Okhwba from components (Bevy's `Okhwba::new`).
pub fn okhwba_new(hue f32, whiteness f32, blackness f32, alpha f32) Okhwba {
	return Okhwba{hue, whiteness, blackness, alpha}
}

// okhwba_hwb creates an opaque Okhwba (Bevy's `Okhwba::hwb`).
pub fn okhwba_hwb(hue f32, whiteness f32, blackness f32) Okhwba {
	return Okhwba{hue, whiteness, blackness, 1.0}
}

// okhwba_gray is the grey of the given lightness, 0 black to 1 white (Bevy's `Gray::gray`).
pub fn okhwba_gray(lightness f32) Okhwba {
	return okhwba_black.mix(okhwba_white, lightness)
}

// with_whiteness returns the colour with whiteness replaced.
pub fn (c Okhwba) with_whiteness(whiteness f32) Okhwba {
	return Okhwba{
		...c
		whiteness: whiteness
	}
}

// with_blackness returns the colour with blackness replaced.
pub fn (c Okhwba) with_blackness(blackness f32) Okhwba {
	return Okhwba{
		...c
		blackness: blackness
	}
}

// mix interpolates toward `other` by `factor`; hue takes the shortest way
// round the colour wheel.
pub fn (c Okhwba) mix(other Okhwba, factor f32) Okhwba {
	n_factor := 1.0 - factor
	return Okhwba{
		hue:       lerp_hue(c.hue, other.hue, factor)
		whiteness: c.whiteness * n_factor + other.whiteness * factor
		blackness: c.blackness * n_factor + other.blackness * factor
		alpha:     c.alpha * n_factor + other.alpha * factor
	}
}

// mix_assign replaces the colour with `c.mix(other, factor)`.
pub fn (mut c Okhwba) mix_assign(other Okhwba, factor f32) {
	c = c.mix(other, factor)
}

// with_alpha returns the colour with alpha replaced.
pub fn (c Okhwba) with_alpha(alpha f32) Okhwba {
	return Okhwba{
		...c
		alpha: alpha
	}
}

// alpha returns the alpha channel.
pub fn (c Okhwba) alpha() f32 {
	return c.alpha
}

// set_alpha sets the alpha channel.
pub fn (mut c Okhwba) set_alpha(alpha f32) {
	c.alpha = alpha
}

// is_fully_transparent reports whether alpha <= 0.
pub fn (c Okhwba) is_fully_transparent() bool {
	return c.alpha <= 0.0
}

// is_fully_opaque reports whether alpha >= 1.
pub fn (c Okhwba) is_fully_opaque() bool {
	return c.alpha >= 1.0
}

// with_hue returns the colour with hue replaced.
pub fn (c Okhwba) with_hue(hue f32) Okhwba {
	return Okhwba{
		...c
		hue: hue
	}
}

// hue returns the hue in degrees.
pub fn (c Okhwba) hue() f32 {
	return c.hue
}

// set_hue sets the hue in degrees.
pub fn (mut c Okhwba) set_hue(hue f32) {
	c.hue = hue
}

// rotate_hue returns the colour with its hue turned by `degrees`, wrapped
// to [0, 360).
pub fn (c Okhwba) rotate_hue(degrees f32) Okhwba {
	return c.with_hue(ops.rem_euclid(c.hue + degrees, 360.0))
}

// to_f32_array returns `[hue, whiteness, blackness, alpha]`.
pub fn (c Okhwba) to_f32_array() [4]f32 {
	return [c.hue, c.whiteness, c.blackness, c.alpha]!
}

// to_f32_array_no_alpha returns `[hue, whiteness, blackness]`.
pub fn (c Okhwba) to_f32_array_no_alpha() [3]f32 {
	return [c.hue, c.whiteness, c.blackness]!
}

// to_vec4 returns the components as a Vec4.
pub fn (c Okhwba) to_vec4() math.Vec4 {
	return math.vec4(c.hue, c.whiteness, c.blackness, c.alpha)
}

// to_vec3 returns the three colour components as a Vec3.
pub fn (c Okhwba) to_vec3() math.Vec3 {
	return math.vec3(c.hue, c.whiteness, c.blackness)
}

// okhwba_from_f32_array creates a Okhwba from `[hue, whiteness, blackness, alpha]`.
pub fn okhwba_from_f32_array(a [4]f32) Okhwba {
	return Okhwba{a[0], a[1], a[2], a[3]}
}

// okhwba_from_f32_array_no_alpha creates an opaque Okhwba.
pub fn okhwba_from_f32_array_no_alpha(a [3]f32) Okhwba {
	return Okhwba{a[0], a[1], a[2], 1.0}
}

// okhwba_from_vec4 creates a Okhwba from a Vec4.
pub fn okhwba_from_vec4(v math.Vec4) Okhwba {
	return Okhwba{v.x, v.y, v.z, v.w}
}

// okhwba_from_vec3 creates an opaque Okhwba from a Vec3.
pub fn okhwba_from_vec3(v math.Vec3) Okhwba {
	return Okhwba{v.x, v.y, v.z, 1.0}
}

// to_okhwba returns the colour unchanged.
pub fn (c Okhwba) to_okhwba() Okhwba {
	return c
}

// --- Okhsla, Okhsva <-> Oklaba (okcolor_convert.v) ---------------------------------

// to_okhsla converts with Ottosson's Oklab to Okhsl, as patched by Bevy
// (Bevy's `From<Oklaba> for Okhsla`).
pub fn (c Oklaba) to_okhsla() Okhsla {
	return oklab_to_okhsl(c)
}

// to_oklaba converts with Ottosson's Okhsl to Oklab (Bevy's
// `From<Okhsla> for Oklaba`).
pub fn (c Okhsla) to_oklaba() Oklaba {
	return okhsl_to_oklab(c)
}

// to_okhsva converts with Ottosson's Oklab to Okhsv, as patched by Bevy
// (Bevy's `From<Oklaba> for Okhsva`).
pub fn (c Oklaba) to_okhsva() Okhsva {
	return oklab_to_okhsv(c)
}

// to_oklaba converts with Ottosson's Okhsv to Oklab (Bevy's
// `From<Okhsva> for Oklaba`).
pub fn (c Okhsva) to_oklaba() Oklaba {
	return okhsv_to_oklab(c)
}

// --- Okhwba <-> Okhsva --------------------------------------------------------------

// to_okhwba converts from Okhsv (Bevy's `From<Okhsva> for Okhwba`).
pub fn (c Okhsva) to_okhwba() Okhwba {
	// https://bottosson.github.io/posts/colorpicker/#okhwb
	whiteness := (1.0 - c.saturation) * c.value
	blackness := 1.0 - c.value
	return Okhwba{c.hue, whiteness, blackness, c.alpha}
}

// to_okhsva converts to Okhsv; zero value gives zero saturation (Bevy's
// `From<Okhwba> for Okhsva`).
pub fn (c Okhwba) to_okhsva() Okhsva {
	// https://bottosson.github.io/posts/colorpicker/#okhwb
	value := 1.0 - c.blackness
	saturation := if value != 0.0 { 1.0 - (c.whiteness / value) } else { f32(0.0) }
	return Okhsva{c.hue, saturation, value, c.alpha}
}
