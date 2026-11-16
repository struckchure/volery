// Bevy 0.20's Oklab spaces: `Oklaba` and `Oklcha` (bevy_color/src/oklaba.rs,
// oklcha.rs). Oklab converts directly with LinearRgba (Björn Ottosson's
// matrices) and Oklch with Oklab; every other space goes along Bevy's routes
// (routes.v). Conventions: color/README.md.
module color

import volery.pkg.math
import volery.pkg.math.ops

// ==== Oklaba ====================================================================

// Oklaba is Bevy's `Oklaba`: Oklab (perceptual lightness, a, b) with alpha.
pub struct Oklaba {
pub mut:
	lightness f32 // [0.0, 1.0]
	a         f32 // [-1.0, 1.0]
	b         f32 // [-1.0, 1.0]
	alpha     f32 // [0.0, 1.0]
}

// oklaba_black is Bevy's `Gray::BLACK` for Oklaba.
pub const oklaba_black = Oklaba{0.0, 0.0, 0.0, 1.0}
// oklaba_white is Bevy's `Gray::WHITE` for Oklaba.
pub const oklaba_white = Oklaba{1.0, 0.0, 0.000000059604645, 1.0}
// oklaba_zero has every component 0, alpha included (`VectorSpace::ZERO`).
pub const oklaba_zero = Oklaba{0.0, 0.0, 0.0, 0.0}

// oklaba_new creates a Oklaba from components (Bevy's `Oklaba::new`).
pub fn oklaba_new(lightness f32, a f32, b f32, alpha f32) Oklaba {
	return Oklaba{lightness, a, b, alpha}
}

// oklaba_lab creates an opaque Oklaba (Bevy's `Oklaba::lab`).
pub fn oklaba_lab(lightness f32, a f32, b f32) Oklaba {
	return Oklaba{lightness, a, b, 1.0}
}

// oklaba_gray is the grey of the given lightness, 0 black to 1 white (Bevy's `Gray::gray`).
pub fn oklaba_gray(lightness f32) Oklaba {
	return oklaba_black.mix(oklaba_white, lightness)
}

// with_lightness returns the colour with lightness replaced.
pub fn (c Oklaba) with_lightness(lightness f32) Oklaba {
	return Oklaba{
		...c
		lightness: lightness
	}
}

// with_a returns the colour with a replaced.
pub fn (c Oklaba) with_a(a f32) Oklaba {
	return Oklaba{
		...c
		a: a
	}
}

// with_b returns the colour with b replaced.
pub fn (c Oklaba) with_b(b f32) Oklaba {
	return Oklaba{
		...c
		b: b
	}
}

// mix interpolates toward `other` by `factor`.
pub fn (c Oklaba) mix(other Oklaba, factor f32) Oklaba {
	n_factor := 1.0 - factor
	return Oklaba{
		lightness: c.lightness * n_factor + other.lightness * factor
		a:         c.a * n_factor + other.a * factor
		b:         c.b * n_factor + other.b * factor
		alpha:     c.alpha * n_factor + other.alpha * factor
	}
}

// mix_assign replaces the colour with `c.mix(other, factor)`.
pub fn (mut c Oklaba) mix_assign(other Oklaba, factor f32) {
	c = c.mix(other, factor)
}

// with_alpha returns the colour with alpha replaced.
pub fn (c Oklaba) with_alpha(alpha f32) Oklaba {
	return Oklaba{
		...c
		alpha: alpha
	}
}

// alpha returns the alpha channel.
pub fn (c Oklaba) alpha() f32 {
	return c.alpha
}

// set_alpha sets the alpha channel.
pub fn (mut c Oklaba) set_alpha(alpha f32) {
	c.alpha = alpha
}

// is_fully_transparent reports whether alpha <= 0.
pub fn (c Oklaba) is_fully_transparent() bool {
	return c.alpha <= 0.0
}

// is_fully_opaque reports whether alpha >= 1.
pub fn (c Oklaba) is_fully_opaque() bool {
	return c.alpha >= 1.0
}

// luminance returns the lightness (Bevy's `Luminance` for Oklaba).
pub fn (c Oklaba) luminance() f32 {
	return c.lightness
}

// with_luminance returns the colour with lightness replaced; not clamped.
pub fn (c Oklaba) with_luminance(lightness f32) Oklaba {
	return Oklaba{
		...c
		lightness: lightness
	}
}

// darker lowers the lightness by `amount`, at least 0 (Rust's `f32::max`).
pub fn (c Oklaba) darker(amount f32) Oklaba {
	return Oklaba{
		...c
		lightness: fmax(c.lightness - amount, 0.0)
	}
}

// lighter raises the lightness by `amount`, at most 1.
pub fn (c Oklaba) lighter(amount f32) Oklaba {
	return Oklaba{
		...c
		lightness: fmin(c.lightness + amount, 1.0)
	}
}

// distance_squared is the squared Euclidean distance over the three
// colour components; alpha is ignored.
pub fn (c Oklaba) distance_squared(other Oklaba) f32 {
	return ops.squared(c.lightness - other.lightness) + ops.squared(c.a - other.a) +
		ops.squared(c.b - other.b)
}

// distance is the Euclidean distance over the three colour components.
pub fn (c Oklaba) distance(other Oklaba) f32 {
	return ops.sqrt(c.distance_squared(other))
}

// to_f32_array returns `[lightness, a, b, alpha]`.
pub fn (c Oklaba) to_f32_array() [4]f32 {
	return [c.lightness, c.a, c.b, c.alpha]!
}

// to_f32_array_no_alpha returns `[lightness, a, b]`.
pub fn (c Oklaba) to_f32_array_no_alpha() [3]f32 {
	return [c.lightness, c.a, c.b]!
}

// to_vec4 returns the components as a Vec4.
pub fn (c Oklaba) to_vec4() math.Vec4 {
	return math.vec4(c.lightness, c.a, c.b, c.alpha)
}

// to_vec3 returns the three colour components as a Vec3.
pub fn (c Oklaba) to_vec3() math.Vec3 {
	return math.vec3(c.lightness, c.a, c.b)
}

// oklaba_from_f32_array creates a Oklaba from `[lightness, a, b, alpha]`.
pub fn oklaba_from_f32_array(a [4]f32) Oklaba {
	return Oklaba{a[0], a[1], a[2], a[3]}
}

// oklaba_from_f32_array_no_alpha creates an opaque Oklaba.
pub fn oklaba_from_f32_array_no_alpha(a [3]f32) Oklaba {
	return Oklaba{a[0], a[1], a[2], 1.0}
}

// oklaba_from_vec4 creates a Oklaba from a Vec4.
pub fn oklaba_from_vec4(v math.Vec4) Oklaba {
	return Oklaba{v.x, v.y, v.z, v.w}
}

// oklaba_from_vec3 creates an opaque Oklaba from a Vec3.
pub fn oklaba_from_vec3(v math.Vec3) Oklaba {
	return Oklaba{v.x, v.y, v.z, 1.0}
}

// + adds component-wise, alpha included (Bevy's `impl_componentwise_vector_space!`).
pub fn (a Oklaba) + (b Oklaba) Oklaba {
	return Oklaba{a.lightness + b.lightness, a.a + b.a, a.b + b.b, a.alpha + b.alpha}
}

// - subtracts component-wise, alpha included.
pub fn (a Oklaba) - (b Oklaba) Oklaba {
	return Oklaba{a.lightness - b.lightness, a.a - b.a, a.b - b.b, a.alpha - b.alpha}
}

// neg negates every component (Bevy's unary `-`).
pub fn (c Oklaba) neg() Oklaba {
	return Oklaba{-c.lightness, -c.a, -c.b, -c.alpha}
}

// mul_scalar multiplies every component by `s`.
pub fn (c Oklaba) mul_scalar(s f32) Oklaba {
	return Oklaba{c.lightness * s, c.a * s, c.b * s, c.alpha * s}
}

// div_scalar divides every component by `s`.
pub fn (c Oklaba) div_scalar(s f32) Oklaba {
	return Oklaba{c.lightness / s, c.a / s, c.b / s, c.alpha / s}
}

// interpolate_stable is `self * (1 - t) + other * t` (Bevy's
// `StableInterpolate`, through `VectorSpace::lerp`).
pub fn (c Oklaba) interpolate_stable(other Oklaba, t f32) Oklaba {
	return c.mul_scalar(1.0 - t) + other.mul_scalar(t)
}

// to_oklaba returns the colour unchanged.
pub fn (c Oklaba) to_oklaba() Oklaba {
	return c
}

// ==== Oklcha ====================================================================

// Oklcha is Bevy's `Oklcha`: Oklch (perceptual lightness, chroma, hue) with alpha.
pub struct Oklcha {
pub mut:
	lightness f32 // [0.0, 1.0]
	chroma    f32 // [0.0, 1.0]
	hue       f32 // [0.0, 360.0]
	alpha     f32 // [0.0, 1.0]
}

// oklcha_black is Bevy's `Gray::BLACK` for Oklcha.
pub const oklcha_black = Oklcha{0.0, 0.0, 0.0, 1.0}
// oklcha_white is Bevy's `Gray::WHITE` for Oklcha.
pub const oklcha_white = Oklcha{1.0, 0.000000059604645, 90.0, 1.0}

// oklcha_new creates a Oklcha from components (Bevy's `Oklcha::new`).
pub fn oklcha_new(lightness f32, chroma f32, hue f32, alpha f32) Oklcha {
	return Oklcha{lightness, chroma, hue, alpha}
}

// oklcha_lch creates an opaque Oklcha (Bevy's `Oklcha::lch`).
pub fn oklcha_lch(lightness f32, chroma f32, hue f32) Oklcha {
	return Oklcha{lightness, chroma, hue, 1.0}
}

// oklcha_gray is the grey of the given lightness, 0 black to 1 white (Bevy's `Gray::gray`).
pub fn oklcha_gray(lightness f32) Oklcha {
	return oklcha_black.mix(oklcha_white, lightness)
}

// oklcha_sequential_dispersed returns a deterministic, quasi-randomly
// distributed colour for `index`, for debug colours: nearby indices get
// distant hues (Bevy's `Oklcha::sequential_dispersed`).
pub fn oklcha_sequential_dispersed(index u32) Oklcha {
	frac_u32max_golden_ratio := u32(2654435769) // (u32::MAX / Φ) rounded up
	ratio_360 := f32(360.0) / f32(u32(0xFFFF_FFFF))
	// https://extremelearning.com.au/unreasonable-effectiveness-of-quasirandom-sequences/
	hue := f32(index * frac_u32max_golden_ratio) * ratio_360
	return oklcha_lch(0.75, 0.1, hue)
}

// with_lightness returns the colour with lightness replaced.
pub fn (c Oklcha) with_lightness(lightness f32) Oklcha {
	return Oklcha{
		...c
		lightness: lightness
	}
}

// with_chroma returns the colour with chroma replaced.
pub fn (c Oklcha) with_chroma(chroma f32) Oklcha {
	return Oklcha{
		...c
		chroma: chroma
	}
}

// mix interpolates toward `other` by `factor`; hue takes the shortest way
// round the colour wheel.
pub fn (c Oklcha) mix(other Oklcha, factor f32) Oklcha {
	n_factor := 1.0 - factor
	return Oklcha{
		lightness: c.lightness * n_factor + other.lightness * factor
		chroma:    c.chroma * n_factor + other.chroma * factor
		hue:       lerp_hue(c.hue, other.hue, factor)
		alpha:     c.alpha * n_factor + other.alpha * factor
	}
}

// mix_assign replaces the colour with `c.mix(other, factor)`.
pub fn (mut c Oklcha) mix_assign(other Oklcha, factor f32) {
	c = c.mix(other, factor)
}

// with_alpha returns the colour with alpha replaced.
pub fn (c Oklcha) with_alpha(alpha f32) Oklcha {
	return Oklcha{
		...c
		alpha: alpha
	}
}

// alpha returns the alpha channel.
pub fn (c Oklcha) alpha() f32 {
	return c.alpha
}

// set_alpha sets the alpha channel.
pub fn (mut c Oklcha) set_alpha(alpha f32) {
	c.alpha = alpha
}

// is_fully_transparent reports whether alpha <= 0.
pub fn (c Oklcha) is_fully_transparent() bool {
	return c.alpha <= 0.0
}

// is_fully_opaque reports whether alpha >= 1.
pub fn (c Oklcha) is_fully_opaque() bool {
	return c.alpha >= 1.0
}

// with_hue returns the colour with hue replaced.
pub fn (c Oklcha) with_hue(hue f32) Oklcha {
	return Oklcha{
		...c
		hue: hue
	}
}

// hue returns the hue in degrees.
pub fn (c Oklcha) hue() f32 {
	return c.hue
}

// set_hue sets the hue in degrees.
pub fn (mut c Oklcha) set_hue(hue f32) {
	c.hue = hue
}

// rotate_hue returns the colour with its hue turned by `degrees`, wrapped
// to [0, 360).
pub fn (c Oklcha) rotate_hue(degrees f32) Oklcha {
	return c.with_hue(ops.rem_euclid(c.hue + degrees, 360.0))
}

// luminance returns the lightness (Bevy's `Luminance` for Oklcha).
pub fn (c Oklcha) luminance() f32 {
	return c.lightness
}

// with_luminance returns the colour with lightness replaced; not clamped.
pub fn (c Oklcha) with_luminance(lightness f32) Oklcha {
	return Oklcha{
		...c
		lightness: lightness
	}
}

// darker lowers the lightness by `amount`, at least 0 (Rust's `f32::max`).
pub fn (c Oklcha) darker(amount f32) Oklcha {
	return Oklcha{
		...c
		lightness: fmax(c.lightness - amount, 0.0)
	}
}

// lighter raises the lightness by `amount`, at most 1.
pub fn (c Oklcha) lighter(amount f32) Oklcha {
	return Oklcha{
		...c
		lightness: fmin(c.lightness + amount, 1.0)
	}
}

// distance_squared is the squared Euclidean distance over the three
// colour components; alpha is ignored.
pub fn (c Oklcha) distance_squared(other Oklcha) f32 {
	return ops.squared(c.lightness - other.lightness) + ops.squared(c.chroma - other.chroma) +
		ops.squared(c.hue - other.hue)
}

// distance is the Euclidean distance over the three colour components.
pub fn (c Oklcha) distance(other Oklcha) f32 {
	return ops.sqrt(c.distance_squared(other))
}

// to_f32_array returns `[lightness, chroma, hue, alpha]`.
pub fn (c Oklcha) to_f32_array() [4]f32 {
	return [c.lightness, c.chroma, c.hue, c.alpha]!
}

// to_f32_array_no_alpha returns `[lightness, chroma, hue]`.
pub fn (c Oklcha) to_f32_array_no_alpha() [3]f32 {
	return [c.lightness, c.chroma, c.hue]!
}

// to_vec4 returns the components as a Vec4.
pub fn (c Oklcha) to_vec4() math.Vec4 {
	return math.vec4(c.lightness, c.chroma, c.hue, c.alpha)
}

// to_vec3 returns the three colour components as a Vec3.
pub fn (c Oklcha) to_vec3() math.Vec3 {
	return math.vec3(c.lightness, c.chroma, c.hue)
}

// oklcha_from_f32_array creates a Oklcha from `[lightness, chroma, hue, alpha]`.
pub fn oklcha_from_f32_array(a [4]f32) Oklcha {
	return Oklcha{a[0], a[1], a[2], a[3]}
}

// oklcha_from_f32_array_no_alpha creates an opaque Oklcha.
pub fn oklcha_from_f32_array_no_alpha(a [3]f32) Oklcha {
	return Oklcha{a[0], a[1], a[2], 1.0}
}

// oklcha_from_vec4 creates a Oklcha from a Vec4.
pub fn oklcha_from_vec4(v math.Vec4) Oklcha {
	return Oklcha{v.x, v.y, v.z, v.w}
}

// oklcha_from_vec3 creates an opaque Oklcha from a Vec3.
pub fn oklcha_from_vec3(v math.Vec3) Oklcha {
	return Oklcha{v.x, v.y, v.z, 1.0}
}

// to_oklcha returns the colour unchanged.
pub fn (c Oklcha) to_oklcha() Oklcha {
	return c
}

// --- Oklaba <-> LinearRgba (Björn Ottosson's Oklab) ---------------------------------

// to_oklaba converts with Ottosson's matrices; the cube root is Bevy's own
// copy of musl's `cbrtf` (okcolor_convert.v), as Bevy's `From<LinearRgba>
// for Oklaba` uses.
pub fn (c LinearRgba) to_oklaba() Oklaba {
	// https://bottosson.github.io/posts/oklab/#converting-from-linear-srgb-to-oklab
	// Float literals are truncated to avoid excessive precision (Bevy).
	l := 0.41222146 * c.red + 0.53633255 * c.green + 0.051445995 * c.blue
	m := 0.2119035 * c.red + 0.6806995 * c.green + 0.10739696 * c.blue
	s := 0.08830246 * c.red + 0.28171885 * c.green + 0.6299787 * c.blue
	l_ := libm_cbrtf(l)
	m_ := libm_cbrtf(m)
	s_ := libm_cbrtf(s)
	lightness := 0.21045426 * l_ + 0.7936178 * m_ - 0.004072047 * s_
	a := 1.9779985 * l_ - 2.4285922 * m_ + 0.4505937 * s_
	b := 0.025904037 * l_ + 0.78277177 * m_ - 0.80867577 * s_
	return Oklaba{lightness, a, b, c.alpha}
}

// to_linear_rgba converts with Ottosson's inverse matrices (Bevy's
// `From<Oklaba> for LinearRgba`).
pub fn (c Oklaba) to_linear_rgba() LinearRgba {
	// https://bottosson.github.io/posts/oklab/#converting-from-linear-srgb-to-oklab
	l_ := c.lightness + 0.39633778 * c.a + 0.21580376 * c.b
	m_ := c.lightness - 0.105561346 * c.a - 0.06385417 * c.b
	s_ := c.lightness - 0.08948418 * c.a - 1.2914855 * c.b
	l := l_ * l_ * l_
	m := m_ * m_ * m_
	s := s_ * s_ * s_
	red := 4.0767417 * l - 3.3077116 * m + 0.23096994 * s
	green := -1.268438 * l + 2.6097574 * m - 0.34131938 * s
	blue := -0.0041960863 * l - 0.7034186 * m + 1.7076147 * s
	return LinearRgba{red, green, blue, c.alpha}
}

// --- Oklcha <-> Oklaba (polar form) ----------------------------------------------

// to_oklcha converts from rectangular to polar form; hue in [0, 360)
// (Bevy's `From<Oklaba> for Oklcha`).
pub fn (c Oklaba) to_oklcha() Oklcha {
	chroma := ops.hypot(c.a, c.b)
	h := to_degrees(ops.atan2(c.b, c.a))
	hue := if h < 0.0 { h + 360.0 } else { h }
	return Oklcha{c.lightness, chroma, hue, c.alpha}
}

// to_oklaba converts from polar to rectangular form (Bevy's
// `From<Oklcha> for Oklaba`).
pub fn (c Oklcha) to_oklaba() Oklaba {
	sin, cos := ops.sin_cos(to_radians(c.hue))
	a := c.chroma * cos
	b := c.chroma * sin
	return Oklaba{c.lightness, a, b, c.alpha}
}
