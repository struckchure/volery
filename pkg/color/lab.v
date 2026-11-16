// Bevy 0.20's CIE Lab spaces: `Laba` and `Lcha` (bevy_color/src/laba.rs,
// lcha.rs). Lab converts directly with Xyza (D65) and Lch with Lab; every
// other space goes along Bevy's routes (routes.v). Conventions:
// color/README.md.
module color

import volery.pkg.math
import volery.pkg.math.ops

// ==== Laba ======================================================================

// Laba is Bevy's `Laba`: CIE L*a*b* with alpha.
pub struct Laba {
pub mut:
	lightness f32 // [0.0, 1.5]
	a         f32 // [-1.5, 1.5]
	b         f32 // [-1.5, 1.5]
	alpha     f32 // [0.0, 1.0]
}

// laba_black is Bevy's `Gray::BLACK` for Laba.
pub const laba_black = Laba{0.0, 0.0, 0.0, 1.0}
// laba_white is Bevy's `Gray::WHITE` for Laba.
pub const laba_white = Laba{1.0, 0.0, 0.0, 1.0}
// laba_zero has every component 0, alpha included (`VectorSpace::ZERO`).
pub const laba_zero = Laba{0.0, 0.0, 0.0, 0.0}

// laba_new creates a Laba from components (Bevy's `Laba::new`).
pub fn laba_new(lightness f32, a f32, b f32, alpha f32) Laba {
	return Laba{lightness, a, b, alpha}
}

// laba_lab creates an opaque Laba (Bevy's `Laba::lab`).
pub fn laba_lab(lightness f32, a f32, b f32) Laba {
	return Laba{lightness, a, b, 1.0}
}

// laba_gray is the grey of the given lightness, 0 black to 1 white (Bevy's `Gray::gray`).
pub fn laba_gray(lightness f32) Laba {
	return laba_black.mix(laba_white, lightness)
}

// with_lightness returns the colour with lightness replaced.
pub fn (c Laba) with_lightness(lightness f32) Laba {
	return Laba{
		...c
		lightness: lightness
	}
}

// mix interpolates toward `other` by `factor`.
pub fn (c Laba) mix(other Laba, factor f32) Laba {
	n_factor := 1.0 - factor
	return Laba{
		lightness: c.lightness * n_factor + other.lightness * factor
		a:         c.a * n_factor + other.a * factor
		b:         c.b * n_factor + other.b * factor
		alpha:     c.alpha * n_factor + other.alpha * factor
	}
}

// mix_assign replaces the colour with `c.mix(other, factor)`.
pub fn (mut c Laba) mix_assign(other Laba, factor f32) {
	c = c.mix(other, factor)
}

// with_alpha returns the colour with alpha replaced.
pub fn (c Laba) with_alpha(alpha f32) Laba {
	return Laba{
		...c
		alpha: alpha
	}
}

// alpha returns the alpha channel.
pub fn (c Laba) alpha() f32 {
	return c.alpha
}

// set_alpha sets the alpha channel.
pub fn (mut c Laba) set_alpha(alpha f32) {
	c.alpha = alpha
}

// is_fully_transparent reports whether alpha <= 0.
pub fn (c Laba) is_fully_transparent() bool {
	return c.alpha <= 0.0
}

// is_fully_opaque reports whether alpha >= 1.
pub fn (c Laba) is_fully_opaque() bool {
	return c.alpha >= 1.0
}

// luminance returns the lightness (Bevy's `Luminance` for Laba).
pub fn (c Laba) luminance() f32 {
	return c.lightness
}

// with_luminance returns the colour with lightness replaced; not clamped.
pub fn (c Laba) with_luminance(lightness f32) Laba {
	return Laba{
		...c
		lightness: lightness
	}
}

// darker lowers the lightness by `amount`, at least 0 (Rust's `f32::max`).
pub fn (c Laba) darker(amount f32) Laba {
	return Laba{
		...c
		lightness: fmax(c.lightness - amount, 0.0)
	}
}

// lighter raises the lightness by `amount`, at most 1.
pub fn (c Laba) lighter(amount f32) Laba {
	return Laba{
		...c
		lightness: fmin(c.lightness + amount, 1.0)
	}
}

// to_f32_array returns `[lightness, a, b, alpha]`.
pub fn (c Laba) to_f32_array() [4]f32 {
	return [c.lightness, c.a, c.b, c.alpha]!
}

// to_f32_array_no_alpha returns `[lightness, a, b]`.
pub fn (c Laba) to_f32_array_no_alpha() [3]f32 {
	return [c.lightness, c.a, c.b]!
}

// to_vec4 returns the components as a Vec4.
pub fn (c Laba) to_vec4() math.Vec4 {
	return math.vec4(c.lightness, c.a, c.b, c.alpha)
}

// to_vec3 returns the three colour components as a Vec3.
pub fn (c Laba) to_vec3() math.Vec3 {
	return math.vec3(c.lightness, c.a, c.b)
}

// laba_from_f32_array creates a Laba from `[lightness, a, b, alpha]`.
pub fn laba_from_f32_array(a [4]f32) Laba {
	return Laba{a[0], a[1], a[2], a[3]}
}

// laba_from_f32_array_no_alpha creates an opaque Laba.
pub fn laba_from_f32_array_no_alpha(a [3]f32) Laba {
	return Laba{a[0], a[1], a[2], 1.0}
}

// laba_from_vec4 creates a Laba from a Vec4.
pub fn laba_from_vec4(v math.Vec4) Laba {
	return Laba{v.x, v.y, v.z, v.w}
}

// laba_from_vec3 creates an opaque Laba from a Vec3.
pub fn laba_from_vec3(v math.Vec3) Laba {
	return Laba{v.x, v.y, v.z, 1.0}
}

// + adds component-wise, alpha included (Bevy's `impl_componentwise_vector_space!`).
pub fn (a Laba) + (b Laba) Laba {
	return Laba{a.lightness + b.lightness, a.a + b.a, a.b + b.b, a.alpha + b.alpha}
}

// - subtracts component-wise, alpha included.
pub fn (a Laba) - (b Laba) Laba {
	return Laba{a.lightness - b.lightness, a.a - b.a, a.b - b.b, a.alpha - b.alpha}
}

// neg negates every component (Bevy's unary `-`).
pub fn (c Laba) neg() Laba {
	return Laba{-c.lightness, -c.a, -c.b, -c.alpha}
}

// mul_scalar multiplies every component by `s`.
pub fn (c Laba) mul_scalar(s f32) Laba {
	return Laba{c.lightness * s, c.a * s, c.b * s, c.alpha * s}
}

// div_scalar divides every component by `s`.
pub fn (c Laba) div_scalar(s f32) Laba {
	return Laba{c.lightness / s, c.a / s, c.b / s, c.alpha / s}
}

// interpolate_stable is `self * (1 - t) + other * t` (Bevy's
// `StableInterpolate`, through `VectorSpace::lerp`).
pub fn (c Laba) interpolate_stable(other Laba, t f32) Laba {
	return c.mul_scalar(1.0 - t) + other.mul_scalar(t)
}

// to_laba returns the colour unchanged.
pub fn (c Laba) to_laba() Laba {
	return c
}

// ==== Lcha ======================================================================

// Lcha is Bevy's `Lcha`: CIE LCh (lightness, chroma, hue) with alpha.
pub struct Lcha {
pub mut:
	lightness f32 // [0.0, 1.5]
	chroma    f32 // [0.0, 1.5]
	hue       f32 // [0.0, 360.0]
	alpha     f32 // [0.0, 1.0]
}

// lcha_black is Bevy's `Gray::BLACK` for Lcha.
pub const lcha_black = Lcha{0.0, 0.0, 0.0000136603785, 1.0}
// lcha_white is Bevy's `Gray::WHITE` for Lcha.
pub const lcha_white = Lcha{1.0, 0.0, 0.0000136603785, 1.0}

// lcha_new creates a Lcha from components (Bevy's `Lcha::new`).
pub fn lcha_new(lightness f32, chroma f32, hue f32, alpha f32) Lcha {
	return Lcha{lightness, chroma, hue, alpha}
}

// lcha_lch creates an opaque Lcha (Bevy's `Lcha::lch`).
pub fn lcha_lch(lightness f32, chroma f32, hue f32) Lcha {
	return Lcha{lightness, chroma, hue, 1.0}
}

// lcha_gray is the grey of the given lightness, 0 black to 1 white (Bevy's `Gray::gray`).
pub fn lcha_gray(lightness f32) Lcha {
	return lcha_black.mix(lcha_white, lightness)
}

// lcha_sequential_dispersed returns a deterministic, quasi-randomly
// distributed colour for `index`, for debug colours: nearby indices get
// distant hues (Bevy's `Lcha::sequential_dispersed`).
pub fn lcha_sequential_dispersed(index u32) Lcha {
	frac_u32max_golden_ratio := u32(2654435769) // (u32::MAX / Φ) rounded up
	ratio_360 := f32(360.0) / f32(u32(0xFFFF_FFFF))
	// https://extremelearning.com.au/unreasonable-effectiveness-of-quasirandom-sequences/
	hue := f32(index * frac_u32max_golden_ratio) * ratio_360
	return lcha_lch(0.75, 0.35, hue)
}

// with_chroma returns the colour with chroma replaced.
pub fn (c Lcha) with_chroma(chroma f32) Lcha {
	return Lcha{
		...c
		chroma: chroma
	}
}

// with_lightness returns the colour with lightness replaced.
pub fn (c Lcha) with_lightness(lightness f32) Lcha {
	return Lcha{
		...c
		lightness: lightness
	}
}

// mix interpolates toward `other` by `factor`; hue takes the shortest way
// round the colour wheel.
pub fn (c Lcha) mix(other Lcha, factor f32) Lcha {
	n_factor := 1.0 - factor
	return Lcha{
		lightness: c.lightness * n_factor + other.lightness * factor
		chroma:    c.chroma * n_factor + other.chroma * factor
		hue:       lerp_hue(c.hue, other.hue, factor)
		alpha:     c.alpha * n_factor + other.alpha * factor
	}
}

// mix_assign replaces the colour with `c.mix(other, factor)`.
pub fn (mut c Lcha) mix_assign(other Lcha, factor f32) {
	c = c.mix(other, factor)
}

// with_alpha returns the colour with alpha replaced.
pub fn (c Lcha) with_alpha(alpha f32) Lcha {
	return Lcha{
		...c
		alpha: alpha
	}
}

// alpha returns the alpha channel.
pub fn (c Lcha) alpha() f32 {
	return c.alpha
}

// set_alpha sets the alpha channel.
pub fn (mut c Lcha) set_alpha(alpha f32) {
	c.alpha = alpha
}

// is_fully_transparent reports whether alpha <= 0.
pub fn (c Lcha) is_fully_transparent() bool {
	return c.alpha <= 0.0
}

// is_fully_opaque reports whether alpha >= 1.
pub fn (c Lcha) is_fully_opaque() bool {
	return c.alpha >= 1.0
}

// with_hue returns the colour with hue replaced.
pub fn (c Lcha) with_hue(hue f32) Lcha {
	return Lcha{
		...c
		hue: hue
	}
}

// hue returns the hue in degrees.
pub fn (c Lcha) hue() f32 {
	return c.hue
}

// set_hue sets the hue in degrees.
pub fn (mut c Lcha) set_hue(hue f32) {
	c.hue = hue
}

// rotate_hue returns the colour with its hue turned by `degrees`, wrapped
// to [0, 360).
pub fn (c Lcha) rotate_hue(degrees f32) Lcha {
	return c.with_hue(ops.rem_euclid(c.hue + degrees, 360.0))
}

// luminance returns the lightness (Bevy's `Luminance` for Lcha).
pub fn (c Lcha) luminance() f32 {
	return c.lightness
}

// with_luminance returns the colour with lightness replaced; not clamped.
pub fn (c Lcha) with_luminance(lightness f32) Lcha {
	return Lcha{
		...c
		lightness: lightness
	}
}

// darker lowers the lightness by `amount`, at least 0 (Rust's `f32::max`).
pub fn (c Lcha) darker(amount f32) Lcha {
	return Lcha{
		...c
		lightness: fmax(c.lightness - amount, 0.0)
	}
}

// lighter raises the lightness by `amount`, at most 1.
pub fn (c Lcha) lighter(amount f32) Lcha {
	return Lcha{
		...c
		lightness: fmin(c.lightness + amount, 1.0)
	}
}

// to_f32_array returns `[lightness, chroma, hue, alpha]`.
pub fn (c Lcha) to_f32_array() [4]f32 {
	return [c.lightness, c.chroma, c.hue, c.alpha]!
}

// to_f32_array_no_alpha returns `[lightness, chroma, hue]`.
pub fn (c Lcha) to_f32_array_no_alpha() [3]f32 {
	return [c.lightness, c.chroma, c.hue]!
}

// to_vec4 returns the components as a Vec4.
pub fn (c Lcha) to_vec4() math.Vec4 {
	return math.vec4(c.lightness, c.chroma, c.hue, c.alpha)
}

// to_vec3 returns the three colour components as a Vec3.
pub fn (c Lcha) to_vec3() math.Vec3 {
	return math.vec3(c.lightness, c.chroma, c.hue)
}

// lcha_from_f32_array creates a Lcha from `[lightness, chroma, hue, alpha]`.
pub fn lcha_from_f32_array(a [4]f32) Lcha {
	return Lcha{a[0], a[1], a[2], a[3]}
}

// lcha_from_f32_array_no_alpha creates an opaque Lcha.
pub fn lcha_from_f32_array_no_alpha(a [3]f32) Lcha {
	return Lcha{a[0], a[1], a[2], 1.0}
}

// lcha_from_vec4 creates a Lcha from a Vec4.
pub fn lcha_from_vec4(v math.Vec4) Lcha {
	return Lcha{v.x, v.y, v.z, v.w}
}

// lcha_from_vec3 creates an opaque Lcha from a Vec3.
pub fn lcha_from_vec3(v math.Vec3) Lcha {
	return Lcha{v.x, v.y, v.z, 1.0}
}

// to_lcha returns the colour unchanged.
pub fn (c Lcha) to_lcha() Lcha {
	return c
}

// --- Laba <-> Xyza (Bruce Lindbloom's equations, D65) ----------------------------

// laba_cie_epsilon is the CIE epsilon, `216 / 24389` in f32 (Bevy's
// `Laba::CIE_EPSILON`).
pub const laba_cie_epsilon = f32(216.0) / f32(24389.0)

// laba_cie_kappa is the CIE kappa, `24389 / 27` in f32 (Bevy's
// `Laba::CIE_KAPPA`).
pub const laba_cie_kappa = f32(24389.0) / f32(27.0)

// to_xyza converts with Lindbloom's Lab to XYZ equations, D65 white
// (Bevy's `From<Laba> for Xyza`).
pub fn (c Laba) to_xyza() Xyza {
	// http://www.brucelindbloom.com/index.html?Eqn_Lab_to_XYZ.html
	l := 100.0 * c.lightness
	a := 100.0 * c.a
	b := 100.0 * c.b

	fy := (l + 16.0) / 116.0
	fx := a / 500.0 + fy
	fz := fy - b / 200.0
	fx3 := ops.powf(fx, 3.0)
	xr := if fx3 > laba_cie_epsilon {
		fx3
	} else {
		(116.0 * fx - 16.0) / laba_cie_kappa
	}
	yr := if l > laba_cie_epsilon * laba_cie_kappa {
		ops.powf((l + 16.0) / 116.0, 3.0)
	} else {
		l / laba_cie_kappa
	}
	fz3 := ops.powf(fz, 3.0)
	zr := if fz3 > laba_cie_epsilon {
		fz3
	} else {
		(116.0 * fz - 16.0) / laba_cie_kappa
	}
	x := xr * xyza_d65_white.x
	y := yr * xyza_d65_white.y
	z := zr * xyza_d65_white.z

	return Xyza{x, y, z, c.alpha}
}

// to_laba converts with Lindbloom's XYZ to Lab equations, D65 white
// (Bevy's `From<Xyza> for Laba`).
pub fn (c Xyza) to_laba() Laba {
	// http://www.brucelindbloom.com/index.html?Eqn_XYZ_to_Lab.html
	xr := c.x / xyza_d65_white.x
	yr := c.y / xyza_d65_white.y
	zr := c.z / xyza_d65_white.z
	fx := if xr > laba_cie_epsilon {
		ops.cbrt(xr)
	} else {
		(laba_cie_kappa * xr + 16.0) / 116.0
	}
	fy := if yr > laba_cie_epsilon {
		ops.cbrt(yr)
	} else {
		(laba_cie_kappa * yr + 16.0) / 116.0
	}
	fz := if zr > laba_cie_epsilon {
		ops.cbrt(zr)
	} else {
		(laba_cie_kappa * zr + 16.0) / 116.0
	}
	l := 1.16 * fy - 0.16
	a := 5.00 * (fx - fy)
	b := 2.00 * (fy - fz)

	return Laba{l, a, b, c.alpha}
}

// --- Lcha <-> Laba (polar form) --------------------------------------------------

// to_laba converts from polar to rectangular form (Bevy's
// `From<Lcha> for Laba`; Lindbloom's LCH to Lab).
pub fn (c Lcha) to_laba() Laba {
	sin, cos := ops.sin_cos(to_radians(c.hue))
	a := c.chroma * cos
	b := c.chroma * sin
	return Laba{c.lightness, a, b, c.alpha}
}

// to_lcha converts from rectangular to polar form; hue in [0, 360)
// (Bevy's `From<Laba> for Lcha`; Lindbloom's Lab to LCH). Chroma is not
// clamped, so wide-gamut colours round-trip.
pub fn (c Laba) to_lcha() Lcha {
	chroma := ops.hypot(c.a, c.b)
	h := to_degrees(ops.atan2(c.b, c.a))
	hue := if h < 0.0 { h + 360.0 } else { h }
	return Lcha{c.lightness, chroma, hue, c.alpha}
}
