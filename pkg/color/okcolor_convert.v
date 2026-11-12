// Bevy 0.20's Okhsl / Okhsv <-> Oklab conversions (bevy_color/src/
// okcolor_convert.rs): Björn Ottosson's `ok_color.h`
// (https://github.com/bottosson/bottosson.github.io/blob/master/misc/ok_color.h)
// with Bevy's patches (two Halley steps instead of one; black and white
// handled without NaN), and Bevy's own copy of musl's `cbrtf`. Same
// arithmetic in the same order, so the results match Bevy's bits.
module color

import volery.pkg.math.ops

struct LC {
	l f32
	c f32
}

struct ST {
	s f32
	t f32
}

fn to_st(cusp LC) ST {
	return ST{
		s: cusp.c / cusp.l
		t: cusp.c / (1.0 - cusp.l)
	}
}

// compute_max_saturation finds the maximum saturation (S = C/L) for a hue
// that fits in sRGB; a and b must be normalised so a² + b² == 1.
fn compute_max_saturation(a f32, b f32) f32 {
	// Max saturation is where one of r, g or b goes below zero; pick the
	// coefficients for the component that goes below zero first.
	mut k0, mut k1, mut k2, mut k3, mut k4 := f32(0), f32(0), f32(0), f32(0), f32(0)
	mut wl, mut wm, mut ws := f32(0), f32(0), f32(0)
	if -1.881_703_3 * a - 0.809_364_9 * b > 1.0 {
		// Red component
		k0 = 1.190_862_8
		k1 = 1.765_767_3
		k2 = 0.596_626_4
		k3 = 0.755_152
		k4 = 0.567_712_4
		wl = 4.076_741_7
		wm = -3.307_711_6
		ws = 0.230_969_94
	} else if 1.814_441_1 * a - 1.194_452_8 * b > 1.0 {
		// Green component
		k0 = 0.73956515
		k1 = -0.45954404
		k2 = 0.08285427
		k3 = 0.125_410_7
		k4 = 0.14503204
		wl = -1.268_438
		wm = 2.609_757_4
		ws = -0.341_319_38
	} else {
		// Blue component
		k0 = 1.357_336_5
		k1 = -0.00915799
		k2 = -1.151_302_1
		k3 = -0.50559606
		k4 = 0.00692167
		wl = -0.0041960863
		wm = -0.703_418_6
		ws = 1.707_614_7
	}

	// Approximate max saturation using a polynomial:
	mut s := k0 + k1 * a + k2 * b + k3 * a * a + k4 * a * b

	// Halley's method to get closer. Bevy's patch: two steps, reducing the
	// error from 10e-4 to 10e-7 for some colours.
	k_l := 0.396_337_78 * a + 0.215_803_76 * b
	k_m := -0.105_561_346 * a - 0.063_854_17 * b
	k_s := -0.089_484_18 * a - 1.291_485_5 * b
	for _ in 0 .. 2 {
		l_ := 1.0 + s * k_l
		m_ := 1.0 + s * k_m
		s_ := 1.0 + s * k_s

		l := l_ * l_ * l_
		m := m_ * m_ * m_
		s3 := s_ * s_ * s_

		l_ds := 3.0 * k_l * l_ * l_
		m_ds := 3.0 * k_m * m_ * m_
		s_ds := 3.0 * k_s * s_ * s_

		l_ds2 := 6.0 * k_l * k_l * l_
		m_ds2 := 6.0 * k_m * k_m * m_
		s_ds2 := 6.0 * k_s * k_s * s_

		f := wl * l + wm * m + ws * s3
		f1 := wl * l_ds + wm * m_ds + ws * s_ds
		f2 := wl * l_ds2 + wm * m_ds2 + ws * s_ds2

		s -= f * f1 / (f1 * f1 - 0.5 * f * f2)
	}
	return s
}

// find_cusp finds L_cusp and C_cusp for a hue; a and b must be normalised
// so a² + b² == 1.
fn find_cusp(a f32, b f32) LC {
	// First, find the maximum saturation (S = C/L).
	s_cusp := compute_max_saturation(a, b)
	// Convert to linear sRGB to find the first point where at least one of
	// r, g or b >= 1.
	rgb_at_max := oklaba_lab(1.0, s_cusp * a, s_cusp * b).to_linear_rgba()
	l_cusp := libm_cbrtf(1.0 / fmax(fmax(rgb_at_max.red, rgb_at_max.green), rgb_at_max.blue))
	c_cusp := l_cusp * s_cusp
	return LC{l_cusp, c_cusp}
}

// find_gamut_intersection finds the intersection of the line
// L = L0 * (1 - t) + t * L1, C = t * C1 with the gamut; a and b must be
// normalised so a² + b² == 1.
fn find_gamut_intersection(a f32, b f32, l1 f32, c1 f32, l0 f32, cusp LC) f32 {
	// Find the intersection for the upper and lower half separately.
	mut t := f32(0)
	if ((l1 - l0) * cusp.c - (cusp.l - l0) * c1) <= 0.0 {
		// Lower half
		t = cusp.c * l0 / (c1 * cusp.l + cusp.c * (l0 - l1))
	} else {
		// Upper half: first intersect with the triangle,
		t = cusp.c * (l0 - 1.0) / (c1 * (cusp.l - 1.0) + cusp.c * (l0 - l1))

		// then Halley's method (Bevy's patch: two steps).
		dl := l1 - l0
		dc := c1

		k_l := 0.396_337_78 * a + 0.215_803_76 * b
		k_m := -0.105_561_346 * a - 0.063_854_17 * b
		k_s := -0.089_484_18 * a - 1.291_485_5 * b

		l_dt := dl + dc * k_l
		m_dt := dl + dc * k_m
		s_dt := dl + dc * k_s

		for _ in 0 .. 2 {
			ll := l0 * (1.0 - t) + t * l1
			cc := t * c1

			l_ := ll + cc * k_l
			m_ := ll + cc * k_m
			s_ := ll + cc * k_s

			l := l_ * l_ * l_
			m := m_ * m_ * m_
			s := s_ * s_ * s_

			ldt := 3.0 * l_dt * l_ * l_
			mdt := 3.0 * m_dt * m_ * m_
			sdt := 3.0 * s_dt * s_ * s_

			ldt2 := 6.0 * l_dt * l_dt * l_
			mdt2 := 6.0 * m_dt * m_dt * m_
			sdt2 := 6.0 * s_dt * s_dt * s_

			r := 4.076_741_7 * l - 3.307_711_6 * m + 0.230_969_94 * s - 1.0
			r1 := 4.076_741_7 * ldt - 3.307_711_6 * mdt + 0.230_969_94 * sdt
			r2 := 4.076_741_7 * ldt2 - 3.307_711_6 * mdt2 + 0.230_969_94 * sdt2

			u_r := r1 / (r1 * r1 - 0.5 * r * r2)
			mut t_r := -r * u_r

			g := -1.268_438 * l + 2.609_757_4 * m - 0.341_319_38 * s - 1.0
			g1 := -1.268_438 * ldt + 2.609_757_4 * mdt - 0.341_319_38 * sdt
			g2 := -1.268_438 * ldt2 + 2.609_757_4 * mdt2 - 0.341_319_38 * sdt2

			u_g := g1 / (g1 * g1 - 0.5 * g * g2)
			mut t_g := -g * u_g

			bb := -0.0041960863 * l - 0.703_418_6 * m + 1.707_614_7 * s - 1.0
			b1 := -0.0041960863 * ldt - 0.703_418_6 * mdt + 1.707_614_7 * sdt
			b2 := -0.0041960863 * ldt2 - 0.703_418_6 * mdt2 + 1.707_614_7 * sdt2

			u_b := b1 / (b1 * b1 - 0.5 * bb * b2)
			mut t_b := -bb * u_b

			t_r = if u_r >= 0.0 { t_r } else { f32_max }
			t_g = if u_g >= 0.0 { t_g } else { f32_max }
			t_b = if u_b >= 0.0 { t_b } else { f32_max }

			t += fmin(t_r, fmin(t_g, t_b))
		}
	}
	return t
}

struct Cs {
	c_0   f32
	c_mid f32
	c_max f32
}

fn get_cs(l f32, a_ f32, b_ f32) Cs {
	cusp := find_cusp(a_, b_)

	c_max := find_gamut_intersection(a_, b_, l, 1.0, l, cusp)
	st_max := to_st(cusp)

	// Scale factor to compensate for the curved part of the gamut shape:
	k := c_max / fmin(l * st_max.s, (1.0 - l) * st_max.t)

	// A soft minimum instead of a sharp triangle shape gives a smooth chroma.
	st_mid := get_st_mid(a_, b_)
	ca_mid := l * st_mid.s
	cb_mid := (1.0 - l) * st_mid.t
	c_mid := 0.9 * k * ops.sqrt(ops.sqrt(1.0 / (1.0 / (ca_mid * ca_mid * ca_mid * ca_mid) +
		1.0 / (cb_mid * cb_mid * cb_mid * cb_mid))))

	// For C_0 the shape is independent of hue, so ST are constant: values
	// picked to be roughly the average values of ST.
	ca_0 := l * 0.4
	cb_0 := (1.0 - l) * 0.8
	c_0 := ops.sqrt(1.0 / (1.0 / (ca_0 * ca_0) + 1.0 / (cb_0 * cb_0)))

	return Cs{c_0, c_mid, c_max}
}

// get_st_mid returns a smooth approximation of the cusp's location, a
// polynomial with S_mid < S_max and T_mid < T_max.
fn get_st_mid(a_ f32, b_ f32) ST {
	s := 0.11516993 + 1.0 / (7.447_789_7 + 4.159_012_3 * b_ +
		a_ * (-2.195_573_6 + 1.751_984 * b_ +
			a_ * (-2.137_049_4 - 10.023_01 * b_ + a_ * (-4.248_945_7 + 5.387_708 * b_ + 4.698_91 * a_))))
	t := 0.11239642 + 1.0 / (1.613_203_2 - 0.681_243_8 * b_ +
		a_ * (0.40370612 + 0.901_481_2 * b_ +
			a_ * (-0.27087943 + 0.612_239_9 * b_ + a_ * (0.00299215 - 0.45399568 * b_ - 0.14661872 * a_))))
	return ST{s, t}
}

const toe_k_1 = f32(0.206)
const toe_k_2 = f32(0.03)
const toe_k_3 = (f32(1.0) + toe_k_1) / (f32(1.0) + toe_k_2)

fn toe(x f32) f32 {
	return 0.5 * (toe_k_3 * x - toe_k_1 + ops.sqrt((toe_k_3 * x - toe_k_1) * (toe_k_3 * x - toe_k_1) +
		4.0 * toe_k_2 * toe_k_3 * x))
}

fn toe_inv(x f32) f32 {
	return (x * x + toe_k_1 * x) / (toe_k_3 * (x + toe_k_2))
}

// oklab_to_okhsl is Ottosson's `okhsl` from Oklab, patched by Bevy for
// pure black and white.
fn oklab_to_okhsl(value Oklaba) Okhsla {
	lab_l := value.lightness
	lab_a := value.a
	lab_b := value.b
	alpha := value.alpha

	// Bevy's patch: no NaN for pure black and white.
	if lab_l >= 1.0 {
		return Okhsla{0.0, 0.0, 1.0, alpha}
	}
	if lab_l <= 0.0 {
		return Okhsla{0.0, 0.0, 0.0, alpha}
	}

	cc := ops.sqrt(lab_a * lab_a + lab_b * lab_b)
	if cc == 0.0 {
		return Okhsla{0.0, 0.0, toe(lab_l), alpha}
	}

	a_ := lab_a / cc
	b_ := lab_b / cc

	ll := lab_l
	h := 0.5 + 0.5 * ops.atan2(-lab_b, -lab_a) / f32_pi

	cs := get_cs(ll, a_, b_)
	c_0 := cs.c_0
	c_mid := cs.c_mid
	c_max := cs.c_max

	// Inverse of the interpolation in okhsl_to_oklab:
	mid := f32(0.8)
	mid_inv := f32(1.25)

	s := if cc < c_mid {
		k_1 := mid * c_0
		k_2 := 1.0 - k_1 / c_mid

		t := cc / (k_1 + k_2 * cc)
		t * mid
	} else {
		k_0 := c_mid
		k_1 := (1.0 - mid) * c_mid * c_mid * mid_inv * mid_inv / c_0
		k_2 := 1.0 - k_1 / (c_max - c_mid)

		t := (cc - k_0) / (k_1 + k_2 * (cc - k_0))
		mid + (1.0 - mid) * t
	}

	return Okhsla{h * 360.0, s, toe(ll), alpha}
}

// okhsl_to_oklab is Ottosson's Oklab from `okhsl`.
fn okhsl_to_oklab(value Okhsla) Oklaba {
	h := value.hue / 360.0
	s := value.saturation
	l := value.lightness
	alpha := value.alpha

	if l >= 1.0 {
		return LinearRgba{1.0, 1.0, 1.0, alpha}.to_oklaba()
	} else if l <= 0.0 {
		return LinearRgba{0.0, 0.0, 0.0, alpha}.to_oklaba()
	}

	a_ := ops.cos(2.0 * f32_pi * h)
	b_ := ops.sin(2.0 * f32_pi * h)
	ll := toe_inv(l)

	cs := get_cs(ll, a_, b_)
	c_0 := cs.c_0
	c_mid := cs.c_mid
	c_max := cs.c_max

	mid := f32(0.8)
	mid_inv := f32(1.25)

	mut cc := f32(0)
	if s < mid {
		t := mid_inv * s

		k_1 := mid * c_0
		k_2 := 1.0 - k_1 / c_mid

		cc = t * k_1 / (1.0 - k_2 * t)
	} else {
		t := (s - mid) / (1.0 - mid)

		k_0 := c_mid
		k_1 := (1.0 - mid) * c_mid * c_mid * mid_inv * mid_inv / c_0
		k_2 := 1.0 - k_1 / (c_max - c_mid)

		cc = k_0 + t * k_1 / (1.0 - k_2 * t)
	}

	return Oklaba{ll, cc * a_, cc * b_, alpha}
}

// oklab_to_okhsv is Ottosson's `okhsv` from Oklab, patched by Bevy for
// pure black and white.
fn oklab_to_okhsv(value Oklaba) Okhsva {
	lab_l := value.lightness
	lab_a := value.a
	lab_b := value.b
	alpha := value.alpha

	// Bevy's patch: no NaN for pure black and white.
	if lab_l >= 1.0 {
		return Okhsva{0.0, 0.0, 1.0, alpha}
	}
	if lab_l <= 0.0 {
		return Okhsva{0.0, 0.0, 0.0, alpha}
	}

	cc := ops.sqrt(lab_a * lab_a + lab_b * lab_b)
	if cc == 0.0 {
		// Value equals lightness here.
		return Okhsva{0.0, 0.0, toe(lab_l), alpha}
	}

	a_ := lab_a / cc
	b_ := lab_b / cc

	mut ll := lab_l
	h := 0.5 + 0.5 * ops.atan2(-lab_b, -lab_a) / f32_pi

	cusp := find_cusp(a_, b_)
	st_max := to_st(cusp)
	s_max := st_max.s
	t_max := st_max.t
	s_0 := f32(0.5)
	k := 1.0 - s_0 / s_max

	// First find L_v, C_v, L_vt and C_vt,
	t := t_max / (cc + ll * t_max)
	l_v := t * ll
	c_v := t * cc

	l_vt := toe_inv(l_v)
	c_vt := c_v * l_vt / l_v

	// then invert the step that compensates for the toe and the curved top
	// of the triangle:
	rgb_scale := oklaba_lab(l_vt, a_ * c_vt, b_ * c_vt).to_linear_rgba()
	scale_l := libm_cbrtf(1.0 / fmax(fmax(rgb_scale.red, rgb_scale.green), fmax(rgb_scale.blue,
		0.0)))

	ll /= scale_l
	ll = toe(ll)

	// and compute v and s:
	v := ll / l_v
	s := (s_0 + t_max) * c_v / ((t_max * s_0) + t_max * k * c_v)

	return Okhsva{h * 360.0, s, v, alpha}
}

// okhsv_to_oklab is Ottosson's Oklab from `okhsv`.
fn okhsv_to_oklab(value Okhsva) Oklaba {
	h := value.hue / 360.0
	s := value.saturation
	v := value.value
	alpha := value.alpha

	if v <= 0.0 {
		return LinearRgba{0.0, 0.0, 0.0, alpha}.to_oklaba()
	}

	a_ := ops.cos(2.0 * f32_pi * h)
	b_ := ops.sin(2.0 * f32_pi * h)

	cusp := find_cusp(a_, b_)
	st_max := to_st(cusp)
	s_max := st_max.s
	t_max := st_max.t
	s_0 := f32(0.5)
	k := 1.0 - s_0 / s_max

	// Compute L and V as if the gamut were a perfect triangle (L, C at v = 1):
	l_v := 1.0 - s * s_0 / (s_0 + t_max - t_max * k * s)
	c_v := s * t_max * s_0 / (s_0 + t_max - t_max * k * s)

	mut ll := v * l_v
	mut cc := v * c_v

	// then compensate for the toe and the curved top of the triangle:
	l_vt := toe_inv(l_v)
	c_vt := c_v * l_vt / l_v

	l_new := toe_inv(ll)
	cc = cc * l_new / ll
	ll = l_new

	rgb_scale := oklaba_lab(l_vt, a_ * c_vt, b_ * c_vt).to_linear_rgba()
	scale_l := libm_cbrtf(1.0 / fmax(fmax(rgb_scale.red, rgb_scale.green), fmax(rgb_scale.blue,
		0.0)))

	ll *= scale_l
	cc *= scale_l

	return Oklaba{ll, cc * a_, cc * b_, alpha}
}

// f32_pi is Rust's `core::f32::consts::PI`.
const f32_pi = f32(3.14159265358979323846264338327950288)

// f32_max is Rust's `f32::MAX`.
const f32_max = f32(3.40282347e+38)

// cbrtf_b1 = (127 - 127.0/3 - 0.03306235651) * 2**23
const cbrtf_b1 = u32(709958130)
// cbrtf_b2 = (127 - 127.0/3 - 24/3 - 0.03306235651) * 2**23
const cbrtf_b2 = u32(642849266)

// libm_cbrtf is Bevy's copy of musl's `cbrtf` (from the `libm` crate,
// copied into Bevy "to fix precision issue on Windows CI testing"). Bevy's
// Oklab conversions use it instead of `ops::cbrt`, so ours does too.
fn libm_cbrtf(x f32) f32 {
	x1p24 := f32_from_bits(0x4b800000) // 0x1p24f === 2 ^ 24

	mut ui := f32_to_bits(x)
	mut hx := ui & 0x7fffffff

	if hx >= 0x7f800000 {
		// cbrt(NaN, INF) is itself
		return x + x
	}

	// rough cbrt to 5 bits
	if hx < 0x00800000 {
		// zero or subnormal?
		if hx == 0 {
			return x // cbrt(+-0) is itself
		}
		ui = f32_to_bits(x * x1p24)
		hx = ui & 0x7fffffff
		hx = hx / 3 + cbrtf_b2
	} else {
		hx = hx / 3 + cbrtf_b1
	}
	ui &= 0x80000000
	ui |= hx

	// First step Newton iteration (solving t*t-x/t == 0) to 16 bits, in
	// double precision so its terms can be arranged for efficiency without
	// overflow or underflow.
	mut t := f64(f32_from_bits(ui))
	mut r := t * t * t
	t = t * (f64(x) + f64(x) + r) / (f64(x) + r + r)

	// Second step Newton iteration to 47 bits, in double precision for
	// efficiency and accuracy.
	r = t * t * t
	t = t * (f64(x) + f64(x) + r) / (f64(x) + r + r)

	// rounding to 24 bits is perfect in round-to-nearest mode
	return f32(t)
}

fn f32_to_bits(x f32) u32 {
	return unsafe { *(&u32(&x)) }
}

fn f32_from_bits(b u32) f32 {
	return unsafe { *(&f32(&b)) }
}
