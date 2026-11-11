// Inverse trigonometric functions: asin, acos, atan, atan2 (f32 and f64).
// Origins (through the `libm` crate 0.2.16, which ports musl):
//   asinf.rs   FreeBSD /usr/src/lib/msun/src/e_asinf.c
//   acosf.rs   FreeBSD /usr/src/lib/msun/src/e_acosf.c
//   atanf.rs   FreeBSD /usr/src/lib/msun/src/s_atanf.c
//   atan2f.rs  FreeBSD /usr/src/lib/msun/src/e_atan2f.c
//   asin.rs    FreeBSD /usr/src/lib/msun/src/e_asin.c
//   acos.rs    FreeBSD /usr/src/lib/msun/src/e_acos.c
//   atan.rs    FreeBSD /usr/src/lib/msun/src/s_atan.c
//   atan2.rs   FreeBSD /usr/src/lib/msun/src/e_atan2.c
// The f32 versions: conversion to float by Ian Lance Taylor, Cygnus Support,
// ian@cygnus.com.
//
// ====================================================
// Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
//
// Developed at SunPro, a Sun Microsystems, Inc. business.
// Permission to use, copy, modify, and distribute this
// software is freely granted, provided that this notice
// is preserved.
// ====================================================
// (e_asin.c, e_acos.c and e_atan2.c carry the same notice with "Developed
// at SunSoft, a Sun Microsystems, Inc. business.")
//
// Constants are written as bit patterns (decimal value in the comment) so
// that no decimal-to-float conversion, and no double rounding through f64
// for the f32 constants, can change them.
module libm

// asinf, acosf: coefficients for R(x^2).
const asinf_ps0 = f32_from_bits(0x3e2a_aa75) // 1.6666586697e-01
const asinf_ps1 = f32_from_bits(0xbd2f_13ba) // -4.2743422091e-02
const asinf_ps2 = f32_from_bits(0xbc0d_d36b) // -8.6563630030e-03
const asinf_qs1 = f32_from_bits(0xbf34_e5ae) // -7.0662963390e-01
const asinf_pio2 = f64_from_bits(0x3ff9_21fb_5444_2d18) // 1.570796326794896558e+00
const acosf_pio2_hi = f32_from_bits(0x3fc9_0fda) // 1.5707962513e+00
const acosf_pio2_lo = f32_from_bits(0x33a2_2168) // 7.5497894159e-08

// r_asinf is R(z) for asinf and acosf (the two Rust copies are identical).
fn r_asinf(z f32) f32 {
	p := z * (asinf_ps0 + z * (asinf_ps1 + z * asinf_ps2))
	q := f32(1.0) + z * asinf_qs1
	return p / q
}

// asinf returns the arcsine of x in radians, in [-pi/2, pi/2]; NaN outside [-1, 1].
pub fn asinf(x_ f32) f32 {
	mut x := x_
	x1p_120 := f64_from_bits(0x3870_0000_0000_0000) // 0x1p-120
	hx := f32_to_bits(x)
	ix := hx & 0x7fff_ffff
	if ix >= 0x3f80_0000 {
		// |x| >= 1
		if ix == 0x3f80_0000 {
			// |x| == 1: asin(+-1) = +-pi/2 with inexact
			return f32(f64(x) * asinf_pio2 + x1p_120)
		}
		return f32(0.0) / (x - x) // asin(|x|>1) is NaN
	}
	if ix < 0x3f00_0000 {
		// |x| < 0.5
		// if 0x1p-126 <= |x| < 0x1p-12, avoid raising underflow
		if ix >= 0x0080_0000 && ix < 0x3980_0000 {
			return x
		}
		return x + x * r_asinf(x * x)
	}
	// 1 > |x| >= 0.5
	z := (f32(1.0) - fabsf(x)) * f32(0.5)
	s := sqrt(f64(z))
	x = f32(asinf_pio2 - 2.0 * (s + s * f64(r_asinf(z))))
	return if hx >> 31 != 0 { -x } else { x }
}

// acosf returns the arccosine of x in radians, in [0, pi]; NaN outside [-1, 1].
pub fn acosf(x f32) f32 {
	x1p_120 := f32_from_bits(0x0380_0000) // 0x1p-120
	mut hx := f32_to_bits(x)
	ix := hx & 0x7fff_ffff
	// |x| >= 1 or nan
	if ix >= 0x3f80_0000 {
		if ix == 0x3f80_0000 {
			if hx >> 31 != 0 {
				return f32(2.0) * acosf_pio2_hi + x1p_120
			}
			return 0
		}
		return f32(0.0) / (x - x)
	}
	// |x| < 0.5
	if ix < 0x3f00_0000 {
		if ix <= 0x3280_0000 {
			// |x| < 2**-26
			return acosf_pio2_hi + x1p_120
		}
		return acosf_pio2_hi - (x - (acosf_pio2_lo - x * r_asinf(x * x)))
	}
	// x < -0.5
	if hx >> 31 != 0 {
		z := (f32(1.0) + x) * f32(0.5)
		s := sqrtf(z)
		w := r_asinf(z) * s - acosf_pio2_lo
		return f32(2.0) * (acosf_pio2_hi - (s + w))
	}
	// x > 0.5
	z := (f32(1.0) - x) * f32(0.5)
	s := sqrtf(z)
	hx = f32_to_bits(s)
	df := f32_from_bits(hx & 0xffff_f000)
	c := (z - df * df) / (s + df)
	w := r_asinf(z) * s + c
	return f32(2.0) * (df + w)
}

// atanf constants.
const atanf_hi = [
	f32_from_bits(0x3eed_6338), // atan(0.5)hi 4.6364760399e-01
	f32_from_bits(0x3f49_0fda), // atan(1.0)hi 7.8539812565e-01
	f32_from_bits(0x3f7b_985e), // atan(1.5)hi 9.8279368877e-01
	f32_from_bits(0x3fc9_0fda), // atan(inf)hi 1.5707962513e+00
]!
const atanf_lo = [
	f32_from_bits(0x31ac_3769), // atan(0.5)lo 5.0121582440e-09
	f32_from_bits(0x3322_2168), // atan(1.0)lo 3.7748947079e-08
	f32_from_bits(0x3314_0fb4), // atan(1.5)lo 3.4473217170e-08
	f32_from_bits(0x33a2_2168), // atan(inf)lo 7.5497894159e-08
]!
const atanf_at = [
	f32_from_bits(0x3eaa_aaa9), // 3.3333328366e-01
	f32_from_bits(0xbe4c_ca98), // -1.9999158382e-01
	f32_from_bits(0x3e11_f50d), // 1.4253635705e-01
	f32_from_bits(0xbdda_1247), // -1.0648017377e-01
	f32_from_bits(0x3d7c_ac25), // 6.1687607318e-02
]!

// atanf returns the arctangent of x in radians, in [-pi/2, pi/2].
pub fn atanf(x_ f32) f32 {
	mut x := x_
	x1p_120 := f32_from_bits(0x0380_0000) // 0x1p-120
	mut ix := f32_to_bits(x)
	sign := ix >> 31 != 0
	ix &= 0x7fff_ffff
	if ix >= 0x4c80_0000 {
		// if |x| >= 2**26
		if x != x {
			return x
		}
		z := atanf_hi[3] + x1p_120
		return if sign { -z } else { z }
	}
	mut id := -1
	if ix < 0x3ee0_0000 {
		// |x| < 0.4375
		if ix < 0x3980_0000 {
			// |x| < 2**-12
			return x
		}
	} else {
		x = fabsf(x)
		if ix < 0x3f98_0000 {
			// |x| < 1.1875
			if ix < 0x3f30_0000 {
				// 7/16 <= |x| < 11/16
				x = (f32(2.0) * x - f32(1.0)) / (f32(2.0) + x)
				id = 0
			} else {
				// 11/16 <= |x| < 19/16
				x = (x - f32(1.0)) / (x + f32(1.0))
				id = 1
			}
		} else if ix < 0x401c_0000 {
			// |x| < 2.4375
			x = (x - f32(1.5)) / (f32(1.0) + f32(1.5) * x)
			id = 2
		} else {
			// 2.4375 <= |x| < 2**26
			x = f32(-1.0) / x
			id = 3
		}
	}
	// end of argument reduction
	z := x * x
	w := z * z
	// break sum from i=0 to 10 aT[i]z**(i+1) into odd and even poly
	s1 := z * (atanf_at[0] + w * (atanf_at[2] + w * atanf_at[4]))
	s2 := w * (atanf_at[1] + w * atanf_at[3])
	if id < 0 {
		return x - x * (s1 + s2)
	}
	r := atanf_hi[id] - ((x * (s1 + s2) - atanf_lo[id]) - x)
	return if sign { -r } else { r }
}

const atan2f_pi = f32_from_bits(0x4049_0fdb) // 3.1415927410e+00
const atan2f_pi_lo = f32_from_bits(0xb3bb_bd2e) // -8.7422776573e-08

// atan2f returns the arctangent of y/x in radians, in [-pi, pi], using the
// signs of both arguments to pick the quadrant.
pub fn atan2f(y f32, x f32) f32 {
	if x != x || y != y {
		return x + y
	}
	mut ix := f32_to_bits(x)
	mut iy := f32_to_bits(y)
	if ix == 0x3f80_0000 {
		// x=1.0
		return atanf(y)
	}
	m := ((iy >> 31) & 1) | ((ix >> 30) & 2) // 2*sign(x)+sign(y)
	ix &= 0x7fff_ffff
	iy &= 0x7fff_ffff
	// when y = 0
	if iy == 0 {
		return match m {
			0, 1 { y } // atan(+-0,+anything)=+-0
			2 { atan2f_pi } // atan(+0,-anything) = pi
			else { -atan2f_pi } // atan(-0,-anything) =-pi
		}
	}
	// when x = 0
	if ix == 0 {
		return if m & 1 != 0 { -atan2f_pi / f32(2.0) } else { atan2f_pi / f32(2.0) }
	}
	// when x is INF
	if ix == 0x7f80_0000 {
		return if iy == 0x7f80_0000 {
			match m {
				0 { atan2f_pi / f32(4.0) } // atan(+INF,+INF)
				1 { -atan2f_pi / f32(4.0) } // atan(-INF,+INF)
				2 { f32(3.0) * atan2f_pi / f32(4.0) } // atan(+INF,-INF)
				else { f32(-3.0) * atan2f_pi / f32(4.0) } // atan(-INF,-INF)
			}
		} else {
			match m {
				0 { f32(0.0) } // atan(+...,+INF)
				1 { f32_from_bits(f32_sign_mask) } // atan(-...,+INF)
				2 { atan2f_pi } // atan(+...,-INF)
				else { -atan2f_pi } // atan(-...,-INF)
			}
		}
	}
	// |y/x| > 0x1p26
	if ix + (26 << 23) < iy || iy == 0x7f80_0000 {
		return if m & 1 != 0 { -atan2f_pi / f32(2.0) } else { atan2f_pi / f32(2.0) }
	}
	// z = atan(|y/x|) with correct underflow
	z := if m & 2 != 0 && iy + (26 << 23) < ix {
		// |y/x| < 0x1p-26, x < 0
		f32(0.0)
	} else {
		atanf(fabsf(y / x))
	}
	return match m {
		0 { z } // atan(+,+)
		1 { -z } // atan(-,+)
		2 { atan2f_pi - (z - atan2f_pi_lo) } // atan(+,-)
		else { (z - atan2f_pi_lo) - atan2f_pi } // atan(-,-)
	}
}

// asin(x)
// Method :
//      Since  asin(x) = x + x^3/6 + x^5*3/40 + x^7*15/336 + ...
//      we approximate asin(x) on [0,0.5] by
//              asin(x) = x + x*x^2*R(x^2)
//      where
//              R(x^2) is a rational approximation of (asin(x)-x)/x^3
//      and its remez error is bounded by
//              |(asin(x)-x)/x^3 - R(x^2)| < 2^(-58.75)
//
//      For x in [0.5,1]
//              asin(x) = pi/2-2*asin(sqrt((1-x)/2))
//      Let y = (1-x), z = y/2, s := sqrt(z), and pio2_hi+pio2_lo=pi/2;
//      then for x>0.98
//              asin(x) = pi/2 - 2*(s+s*z*R(z))
//                      = pio2_hi - (2*(s+s*z*R(z)) - pio2_lo)
//      For x<=0.98, let pio4_hi = pio2_hi/2, then
//              f = hi part of s;
//              c = sqrt(z) - f = (z-f*f)/(s+f)         ...f+c=sqrt(z)
//      and
//              asin(x) = pi/2 - 2*(s+s*z*R(z))
//                      = pio4_hi+(pio4-2s)-(2s*z*R(z)-pio2_lo)
//                      = pio4_hi+(pio4-2f)-(2s*z*R(z)-(pio2_lo+2c))
//
// Special cases:
//      if x is NaN, return x itself;
//      if |x|>1, return NaN with invalid signal.

const asin_pio2_hi = f64_from_bits(0x3ff9_21fb_5444_2d18) // 1.57079632679489655800e+00
const asin_pio2_lo = f64_from_bits(0x3c91_a626_3314_5c07) // 6.12323399573676603587e-17
// coefficients for R(x^2)
const asin_ps0 = f64_from_bits(0x3fc5_5555_5555_5555) // 1.66666666666666657415e-01
const asin_ps1 = f64_from_bits(0xbfd4_d612_03eb_6f7d) // -3.25565818622400915405e-01
const asin_ps2 = f64_from_bits(0x3fc9_c155_0e88_4455) // 2.01212532134862925881e-01
const asin_ps3 = f64_from_bits(0xbfa4_8228_b568_8f3b) // -4.00555345006794114027e-02
const asin_ps4 = f64_from_bits(0x3f49_efe0_7501_b288) // 7.91534994289814532176e-04
const asin_ps5 = f64_from_bits(0x3f02_3de1_0dfd_f709) // 3.47933107596021167570e-05
const asin_qs1 = f64_from_bits(0xc003_3a27_1c8a_2d4b) // -2.40339491173441421878e+00
const asin_qs2 = f64_from_bits(0x4000_2ae5_9c59_8ac8) // 2.02094576023350569471e+00
const asin_qs3 = f64_from_bits(0xbfe6_066c_1b8d_0159) // -6.88283971605453293030e-01
const asin_qs4 = f64_from_bits(0x3fb3_b8c5_b12e_9282) // 7.70381505559019352791e-02

// r_asin is R(z) for asin and acos (the two Rust copies are identical).
fn r_asin(z f64) f64 {
	p := z * (asin_ps0 + z * (asin_ps1 + z * (asin_ps2 + z * (asin_ps3 + z * (asin_ps4 +
		z * asin_ps5)))))
	q := 1.0 + z * (asin_qs1 + z * (asin_qs2 + z * (asin_qs3 + z * asin_qs4)))
	return p / q
}

// asin returns the arcsine of x in radians, in [-pi/2, pi/2]; NaN outside [-1, 1].
pub fn asin(x_ f64) f64 {
	mut x := x_
	hx := u32(f64_to_bits(x) >> 32)
	ix := hx & 0x7fff_ffff
	// |x| >= 1 or nan
	if ix >= 0x3ff0_0000 {
		lx := u32(f64_to_bits(x))
		if ((ix - 0x3ff0_0000) | lx) == 0 {
			// asin(1) = +-pi/2 with inexact
			return x * asin_pio2_hi + f64_from_bits(0x3870_0000_0000_0000)
		}
		return 0.0 / (x - x)
	}
	// |x| < 0.5
	if ix < 0x3fe0_0000 {
		// if 0x1p-1022 <= |x| < 0x1p-26, avoid raising underflow
		if ix >= 0x0010_0000 && ix < 0x3e50_0000 {
			return x
		}
		return x + x * r_asin(x * x)
	}
	// 1 > |x| >= 0.5
	z := (1.0 - fabs(x)) * 0.5
	s := sqrt(z)
	r := r_asin(z)
	if ix >= 0x3fef_3333 {
		// if |x| > 0.975
		x = asin_pio2_hi - (2.0 * (s + s * r) - asin_pio2_lo)
	} else {
		// f+c = sqrt(z)
		f := f64_from_bits(f64_to_bits(s) & 0xffff_ffff_0000_0000)
		c := (z - f * f) / (s + f)
		x = 0.5 * asin_pio2_hi - (2.0 * s * r - (asin_pio2_lo - 2.0 * c) - (0.5 * asin_pio2_hi - 2.0 * f))
	}
	return if hx >> 31 != 0 { -x } else { x }
}

// acos(x)
// Method :
//      acos(x)  = pi/2 - asin(x)
//      acos(-x) = pi/2 + asin(x)
// For |x|<=0.5
//      acos(x) = pi/2 - (x + x*x^2*R(x^2))     (see asin.c)
// For x>0.5
//      acos(x) = pi/2 - (pi/2 - 2asin(sqrt((1-x)/2)))
//              = 2asin(sqrt((1-x)/2))
//              = 2s + 2s*z*R(z)        ...z=(1-x)/2, s=sqrt(z)
//              = 2f + (2c + 2s*z*R(z))
//     where f=hi part of s, and c = (z-f*f)/(s+f) is the correction term
//     for f so that f+c ~ sqrt(z).
// For x<-0.5
//      acos(x) = pi - 2asin(sqrt((1-|x|)/2))
//              = pi - 0.5*(s+s*z*R(z)), where z=(1-|x|)/2,s=sqrt(z)
//
// Special cases:
//      if x is NaN, return x itself;
//      if |x|>1, return NaN with invalid signal.

// acos returns the arccosine of x in radians, in [0, pi]; NaN outside [-1, 1].
pub fn acos(x f64) f64 {
	x1p_120f := f64_from_bits(0x3870_0000_0000_0000) // 0x1p-120
	hx := u32(f64_to_bits(x) >> 32)
	ix := hx & 0x7fff_ffff
	// |x| >= 1 or nan
	if ix >= 0x3ff0_0000 {
		lx := u32(f64_to_bits(x))
		if ((ix - 0x3ff0_0000) | lx) == 0 {
			// acos(1)=0, acos(-1)=pi
			if hx >> 31 != 0 {
				return 2.0 * asin_pio2_hi + x1p_120f
			}
			return 0.0
		}
		return 0.0 / (x - x)
	}
	// |x| < 0.5
	if ix < 0x3fe0_0000 {
		if ix <= 0x3c60_0000 {
			// |x| < 2**-57
			return asin_pio2_hi + x1p_120f
		}
		return asin_pio2_hi - (x - (asin_pio2_lo - x * r_asin(x * x)))
	}
	// x < -0.5
	if hx >> 31 != 0 {
		z := (1.0 + x) * 0.5
		s := sqrt(z)
		w := r_asin(z) * s - asin_pio2_lo
		return 2.0 * (asin_pio2_hi - (s + w))
	}
	// x > 0.5
	z := (1.0 - x) * 0.5
	s := sqrt(z)
	// Set the low 4 bytes to zero
	df := f64_from_bits(f64_to_bits(s) & 0xffff_ffff_0000_0000)
	c := (z - df * df) / (s + df)
	w := r_asin(z) * s + c
	return 2.0 * (df + w)
}

// atan(x)
// Method
//   1. Reduce x to positive by atan(x) = -atan(-x).
//   2. According to the integer k=4t+0.25 chopped, t=x, the argument
//      is further reduced to one of the following intervals and the
//      arctangent of t is evaluated by the corresponding formula:
//
//      [0,7/16]      atan(x) = t-t^3*(a1+t^2*(a2+...(a10+t^2*a11)...)
//      [7/16,11/16]  atan(x) = atan(1/2) + atan( (t-0.5)/(1+t/2) )
//      [11/16.19/16] atan(x) = atan( 1 ) + atan( (t-1)/(1+t) )
//      [19/16,39/16] atan(x) = atan(3/2) + atan( (t-1.5)/(1+1.5t) )
//      [39/16,INF]   atan(x) = atan(INF) + atan( -1/t )

const atan_hi = [
	f64_from_bits(0x3fdd_ac67_0561_bb4f), // atan(0.5)hi 4.63647609000806093515e-01
	f64_from_bits(0x3fe9_21fb_5444_2d18), // atan(1.0)hi 7.85398163397448278999e-01
	f64_from_bits(0x3fef_730b_d281_f69b), // atan(1.5)hi 9.82793723247329054082e-01
	f64_from_bits(0x3ff9_21fb_5444_2d18), // atan(inf)hi 1.57079632679489655800e+00
]!
const atan_lo = [
	f64_from_bits(0x3c7a_2b7f_222f_65e2), // atan(0.5)lo 2.26987774529616870924e-17
	f64_from_bits(0x3c81_a626_3314_5c07), // atan(1.0)lo 3.06161699786838301793e-17
	f64_from_bits(0x3c70_0788_7af0_cbbd), // atan(1.5)lo 1.39033110312309984516e-17
	f64_from_bits(0x3c91_a626_3314_5c07), // atan(inf)lo 6.12323399573676603587e-17
]!
const atan_at = [
	f64_from_bits(0x3fd5_5555_5555_550d), // 3.33333333333329318027e-01
	f64_from_bits(0xbfc9_9999_9998_ebc4), // -1.99999999998764832476e-01
	f64_from_bits(0x3fc2_4924_9200_83ff), // 1.42857142725034663711e-01
	f64_from_bits(0xbfbc_71c6_fe23_1671), // -1.11111104054623557880e-01
	f64_from_bits(0x3fb7_45cd_c54c_206e), // 9.09088713343650656196e-02
	f64_from_bits(0xbfb3_b0f2_af74_9a6d), // -7.69187620504482999495e-02
	f64_from_bits(0x3fb1_0d66_a0d0_3d51), // 6.66107313738753120669e-02
	f64_from_bits(0xbfad_de2d_52de_fd9a), // -5.83357013379057348645e-02
	f64_from_bits(0x3fa9_7b4b_2476_0deb), // 4.97687799461593236017e-02
	f64_from_bits(0xbfa2_b444_2c6a_6c2f), // -3.65315727442169155270e-02
	f64_from_bits(0x3f90_ad3a_e322_da11), // 1.62858201153657823623e-02
]!

// atan returns the arctangent of x in radians, in [-pi/2, pi/2].
pub fn atan(x_ f64) f64 {
	mut x := x_
	mut ix := u32(f64_to_bits(x) >> 32)
	sign := ix >> 31
	ix &= 0x7fff_ffff
	if ix >= 0x4410_0000 {
		if x != x {
			return x
		}
		// The crate adds f64::from_bits(0x0380_0000) here (commented as
		// 0x1p-120f, but a subnormal as an f64); kept as written.
		z := atan_hi[3] + f64_from_bits(0x0380_0000)
		return if sign != 0 { -z } else { z }
	}
	mut id := -1
	if ix < 0x3fdc_0000 {
		// |x| < 0.4375
		if ix < 0x3e40_0000 {
			// |x| < 2^-27
			return x
		}
	} else {
		x = fabs(x)
		if ix < 0x3ff3_0000 {
			// |x| < 1.1875
			if ix < 0x3fe6_0000 {
				// 7/16 <= |x| < 11/16
				x = (2.0 * x - 1.0) / (2.0 + x)
				id = 0
			} else {
				// 11/16 <= |x| < 19/16
				x = (x - 1.0) / (x + 1.0)
				id = 1
			}
		} else if ix < 0x4003_8000 {
			// |x| < 2.4375
			x = (x - 1.5) / (1.0 + 1.5 * x)
			id = 2
		} else {
			// 2.4375 <= |x| < 2^66
			x = -1.0 / x
			id = 3
		}
	}
	z := x * x
	w := z * z
	// break sum from i=0 to 10 AT[i]z**(i+1) into odd and even poly
	s1 := z * (atan_at[0] + w * (atan_at[2] + w * (atan_at[4] + w * (atan_at[6] + w * (atan_at[8] +
		w * atan_at[10])))))
	s2 := w * (atan_at[1] + w * (atan_at[3] + w * (atan_at[5] + w * (atan_at[7] + w * atan_at[9]))))
	if id < 0 {
		return x - x * (s1 + s2)
	}
	r := atan_hi[id] - (x * (s1 + s2) - atan_lo[id] - x)
	return if sign != 0 { -r } else { r }
}

// atan2(y,x)
// Method :
//      1. Reduce y to positive by atan2(y,x)=-atan2(-y,x).
//      2. Reduce x to positive by (if x and y are unexceptional):
//              ARG (x+iy) = arctan(y/x)           ... if x > 0,
//              ARG (x+iy) = pi - arctan[y/(-x)]   ... if x < 0,
//
// Special cases:
//
//      ATAN2((anything), NaN ) is NaN;
//      ATAN2(NAN , (anything) ) is NaN;
//      ATAN2(+-0, +(anything but NaN)) is +-0  ;
//      ATAN2(+-0, -(anything but NaN)) is +-pi ;
//      ATAN2(+-(anything but 0 and NaN), 0) is +-pi/2;
//      ATAN2(+-(anything but INF and NaN), +INF) is +-0 ;
//      ATAN2(+-(anything but INF and NaN), -INF) is +-pi;
//      ATAN2(+-INF,+INF ) is +-pi/4 ;
//      ATAN2(+-INF,-INF ) is +-3pi/4;
//      ATAN2(+-INF, (anything but,0,NaN, and INF)) is +-pi/2;

const atan2_pi = f64_from_bits(0x4009_21fb_5444_2d18) // 3.1415926535897931160E+00
const atan2_pi_lo = f64_from_bits(0x3ca1_a626_3314_5c07) // 1.2246467991473531772E-16

// atan2 returns the arctangent of y/x in radians, in [-pi, pi], using the
// signs of both arguments to pick the quadrant.
pub fn atan2(y f64, x f64) f64 {
	if x != x || y != y {
		return x + y
	}
	mut ix := u32(f64_to_bits(x) >> 32)
	lx := u32(f64_to_bits(x))
	mut iy := u32(f64_to_bits(y) >> 32)
	ly := u32(f64_to_bits(y))
	if ((ix - 0x3ff0_0000) | lx) == 0 {
		// x = 1.0
		return atan(y)
	}
	m := ((iy >> 31) & 1) | ((ix >> 30) & 2) // 2*sign(x)+sign(y)
	ix &= 0x7fff_ffff
	iy &= 0x7fff_ffff
	// when y = 0
	if (iy | ly) == 0 {
		return match m {
			0, 1 { y } // atan(+-0,+anything)=+-0
			2 { atan2_pi } // atan(+0,-anything) = PI
			else { -atan2_pi } // atan(-0,-anything) =-PI
		}
	}
	// when x = 0
	if (ix | lx) == 0 {
		return if m & 1 != 0 { -atan2_pi / 2.0 } else { atan2_pi / 2.0 }
	}
	// when x is INF
	if ix == 0x7ff0_0000 {
		if iy == 0x7ff0_0000 {
			return match m {
				0 { atan2_pi / 4.0 } // atan(+INF,+INF)
				1 { -atan2_pi / 4.0 } // atan(-INF,+INF)
				2 { 3.0 * atan2_pi / 4.0 } // atan(+INF,-INF)
				else { -3.0 * atan2_pi / 4.0 } // atan(-INF,-INF)
			}
		} else {
			return match m {
				0 { 0.0 } // atan(+...,+INF)
				1 { f64_from_bits(f64_sign_mask) } // atan(-...,+INF)
				2 { atan2_pi } // atan(+...,-INF)
				else { -atan2_pi } // atan(-...,-INF)
			}
		}
	}
	// |y/x| > 0x1p64
	if ix + (64 << 20) < iy || iy == 0x7ff0_0000 {
		return if m & 1 != 0 { -atan2_pi / 2.0 } else { atan2_pi / 2.0 }
	}
	// z = atan(|y/x|) without spurious underflow
	z := if m & 2 != 0 && iy + (64 << 20) < ix {
		// |y/x| < 0x1p-64, x<0
		0.0
	} else {
		atan(fabs(y / x))
	}
	return match m {
		0 { z } // atan(+,+)
		1 { -z } // atan(-,+)
		2 { atan2_pi - (z - atan2_pi_lo) } // atan(+,-)
		else { (z - atan2_pi_lo) - atan2_pi } // atan(-,-)
	}
}
