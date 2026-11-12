// Bevy 0.20's `Xyza` (bevy_color/src/xyza.rs): CIE 1931 XYZ with alpha,
// D65 white point. Conventions: color/README.md.
module color

import volery.pkg.math

// Xyza is CIE 1931 XYZ with alpha. SDR colours lie within the D65 white
// point, (0.9505, 1.0, 1.0889).
pub struct Xyza {
pub mut:
	x     f32 // [0.0, 0.9505] for SDR colours
	y     f32 // luminance; [0.0, 1.0] for SDR colours
	z     f32 // [0.0, 1.0889] for SDR colours
	alpha f32 // [0.0, 1.0]
}

// xyza_d65_white is the D65 white point (Bevy's `D65_WHITE`).
pub const xyza_d65_white = Xyza{0.95047, 1.0, 1.08883, 1.0}
// xyza_black is Bevy's `Gray::BLACK` and `Default` for Xyza.
pub const xyza_black = Xyza{0.0, 0.0, 0.0, 1.0}
// xyza_white is Bevy's `Gray::WHITE` for Xyza (the D65 white point).
pub const xyza_white = Xyza{0.95047, 1.0, 1.08883, 1.0}
// xyza_zero has every component 0, alpha included (`VectorSpace::ZERO`).
pub const xyza_zero = Xyza{0.0, 0.0, 0.0, 0.0}

// xyza_new creates an Xyza from components (Bevy's `Xyza::new`).
pub fn xyza_new(x f32, y f32, z f32, alpha f32) Xyza {
	return Xyza{x, y, z, alpha}
}

// xyza_xyz creates an opaque Xyza (Bevy's `Xyza::xyz`).
pub fn xyza_xyz(x f32, y f32, z f32) Xyza {
	return Xyza{x, y, z, 1.0}
}

// xyza_gray is the grey of the given lightness, 0 black to 1 white.
pub fn xyza_gray(lightness f32) Xyza {
	return xyza_black.mix(xyza_white, lightness)
}

// with_x returns the colour with x replaced.
pub fn (c Xyza) with_x(x f32) Xyza {
	return Xyza{
		...c
		x: x
	}
}

// with_y returns the colour with y replaced.
pub fn (c Xyza) with_y(y f32) Xyza {
	return Xyza{
		...c
		y: y
	}
}

// with_z returns the colour with z replaced.
pub fn (c Xyza) with_z(z f32) Xyza {
	return Xyza{
		...c
		z: z
	}
}

// with_alpha returns the colour with alpha replaced.
pub fn (c Xyza) with_alpha(alpha f32) Xyza {
	return Xyza{
		...c
		alpha: alpha
	}
}

// alpha returns the alpha channel.
pub fn (c Xyza) alpha() f32 {
	return c.alpha
}

// set_alpha sets the alpha channel.
pub fn (mut c Xyza) set_alpha(alpha f32) {
	c.alpha = alpha
}

// is_fully_transparent reports whether alpha <= 0.
pub fn (c Xyza) is_fully_transparent() bool {
	return c.alpha <= 0.0
}

// is_fully_opaque reports whether alpha >= 1.
pub fn (c Xyza) is_fully_opaque() bool {
	return c.alpha >= 1.0
}

// luminance returns y.
pub fn (c Xyza) luminance() f32 {
	return c.y
}

// with_luminance returns the colour with y replaced.
pub fn (c Xyza) with_luminance(lightness f32) Xyza {
	return Xyza{
		...c
		y: lightness
	}
}

// darker lowers y by `amount`, clamped to [0, 1].
pub fn (c Xyza) darker(amount f32) Xyza {
	return Xyza{
		...c
		y: fclamp(c.y - amount, 0.0, 1.0)
	}
}

// lighter raises y by `amount`, at most 1.
pub fn (c Xyza) lighter(amount f32) Xyza {
	return Xyza{
		...c
		y: fmin(c.y + amount, 1.0)
	}
}

// mix interpolates linearly toward `other` by `factor`.
pub fn (c Xyza) mix(other Xyza, factor f32) Xyza {
	n_factor := 1.0 - factor
	return Xyza{
		x:     c.x * n_factor + other.x * factor
		y:     c.y * n_factor + other.y * factor
		z:     c.z * n_factor + other.z * factor
		alpha: c.alpha * n_factor + other.alpha * factor
	}
}

// mix_assign replaces the colour with `c.mix(other, factor)`.
pub fn (mut c Xyza) mix_assign(other Xyza, factor f32) {
	c = c.mix(other, factor)
}

// to_f32_array returns `[x, y, z, alpha]`.
pub fn (c Xyza) to_f32_array() [4]f32 {
	return [c.x, c.y, c.z, c.alpha]!
}

// to_f32_array_no_alpha returns `[x, y, z]`.
pub fn (c Xyza) to_f32_array_no_alpha() [3]f32 {
	return [c.x, c.y, c.z]!
}

// to_vec4 returns the components as a Vec4.
pub fn (c Xyza) to_vec4() math.Vec4 {
	return math.vec4(c.x, c.y, c.z, c.alpha)
}

// to_vec3 returns x, y and z as a Vec3.
pub fn (c Xyza) to_vec3() math.Vec3 {
	return math.vec3(c.x, c.y, c.z)
}

// xyza_from_f32_array creates an Xyza from `[x, y, z, alpha]`.
pub fn xyza_from_f32_array(a [4]f32) Xyza {
	return Xyza{a[0], a[1], a[2], a[3]}
}

// xyza_from_f32_array_no_alpha creates an opaque Xyza.
pub fn xyza_from_f32_array_no_alpha(a [3]f32) Xyza {
	return Xyza{a[0], a[1], a[2], 1.0}
}

// xyza_from_vec4 creates an Xyza from a Vec4.
pub fn xyza_from_vec4(v math.Vec4) Xyza {
	return Xyza{v.x, v.y, v.z, v.w}
}

// xyza_from_vec3 creates an opaque Xyza from a Vec3.
pub fn xyza_from_vec3(v math.Vec3) Xyza {
	return Xyza{v.x, v.y, v.z, 1.0}
}

// --- vector space (Bevy's `impl_componentwise_vector_space!`) ------------------

// + adds component-wise, alpha included.
pub fn (a Xyza) + (b Xyza) Xyza {
	return Xyza{a.x + b.x, a.y + b.y, a.z + b.z, a.alpha + b.alpha}
}

// - subtracts component-wise, alpha included.
pub fn (a Xyza) - (b Xyza) Xyza {
	return Xyza{a.x - b.x, a.y - b.y, a.z - b.z, a.alpha - b.alpha}
}

// neg negates every component (Bevy's unary `-`).
pub fn (c Xyza) neg() Xyza {
	return Xyza{-c.x, -c.y, -c.z, -c.alpha}
}

// mul_scalar multiplies every component by `s`.
pub fn (c Xyza) mul_scalar(s f32) Xyza {
	return Xyza{c.x * s, c.y * s, c.z * s, c.alpha * s}
}

// div_scalar divides every component by `s`.
pub fn (c Xyza) div_scalar(s f32) Xyza {
	return Xyza{c.x / s, c.y / s, c.z / s, c.alpha / s}
}

// interpolate_stable is `self * (1 - t) + other * t` (Bevy's
// `StableInterpolate`, through `VectorSpace::lerp`).
pub fn (c Xyza) interpolate_stable(other Xyza, t f32) Xyza {
	return c.mul_scalar(1.0 - t) + other.mul_scalar(t)
}

// --- conversions (Bevy's routes) ------------------------------------------------

// to_xyza returns the colour unchanged.
pub fn (c Xyza) to_xyza() Xyza {
	return c
}

// to_linear_rgba converts with the XYZ to sRGB matrix (D65; Bruce
// Lindbloom's values, as Bevy's `From<Xyza> for LinearRgba`).
pub fn (c Xyza) to_linear_rgba() LinearRgba {
	r := c.x * 3.2404542 + c.y * -1.5371385 + c.z * -0.4985314
	g := c.x * -0.969266 + c.y * 1.8760108 + c.z * 0.041556
	b := c.x * 0.0556434 + c.y * -0.2040259 + c.z * 1.0572252
	return LinearRgba{r, g, b, c.alpha}
}

// to_srgba converts through LinearRgba.
pub fn (c Xyza) to_srgba() Srgba {
	return c.to_linear_rgba().to_srgba()
}

// to_hwba converts through Srgba.
pub fn (c Xyza) to_hwba() Hwba {
	return c.to_srgba().to_hwba()
}

// to_hsva converts through Hwba.
pub fn (c Xyza) to_hsva() Hsva {
	return c.to_hwba().to_hsva()
}

// to_hsla converts through Hsva.
pub fn (c Xyza) to_hsla() Hsla {
	return c.to_hsva().to_hsla()
}
