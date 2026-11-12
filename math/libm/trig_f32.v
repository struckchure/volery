// Single-precision sine, cosine and tangent, evaluated in double precision.
// Origins (through the `libm` crate's ports):
// - sinf, sincosf: FreeBSD /usr/src/lib/msun/src/s_sinf.c
// - cosf:          FreeBSD /usr/src/lib/msun/src/s_cosf.c
// - tanf:          FreeBSD /usr/src/lib/msun/src/s_tanf.c
// - k_sinf:        FreeBSD /usr/src/lib/msun/src/k_sinf.c
// - k_cosf:        FreeBSD /usr/src/lib/msun/src/k_cosf.c
// - k_tanf:        FreeBSD /usr/src/lib/msun/src/k_tan.c (notice below)
// Conversion to float by Ian Lance Taylor, Cygnus Support, ian@cygnus.com.
// Optimized (k_cosf: debugged and optimized) by Bruce D. Evans.
//
// ====================================================
// Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
//
// Developed at SunPro, a Sun Microsystems, Inc. business.
// Permission to use, copy, modify, and distribute this
// software is freely granted, provided that this notice
// is preserved.
// ====================================================
module libm

// |sin(x)/x - s(x)| < 2**-37.5 (~[-4.89e-12, 4.824e-12]).
const k_sinf_s1 = f64_from_bits(0xbfc5555554cbac77) // -0.166666666416265235595, -0x15555554cbac77.0p-55
const k_sinf_s2 = f64_from_bits(0x3f811110896efbb2) // 0.0083333293858894631756, 0x111110896efbb2.0p-59
const k_sinf_s3 = f64_from_bits(0xbf2a00f9e2cae774) // -0.000198393348360966317347, -0x1a00f9e2cae774.0p-65
const k_sinf_s4 = f64_from_bits(0x3ec6cd878c3b46a7) // 0.0000027183114939898219064, 0x16cd878c3b46a7.0p-71

// k_sinf is the sine kernel on ~[-pi/4, pi/4].
fn k_sinf(x f64) f32 {
	z := x * x
	w := z * z
	r := k_sinf_s3 + z * k_sinf_s4
	s := z * x
	return f32((x + s * (k_sinf_s1 + z * k_sinf_s2)) + s * w * r)
}

// |cos(x) - c(x)| < 2**-34.1 (~[-5.37e-11, 5.295e-11]).
const k_cosf_c0 = f64_from_bits(0xbfdffffffd0c5e81) // -0.499999997251031003120, -0x1ffffffd0c5e81.0p-54
const k_cosf_c1 = f64_from_bits(0x3fa55553e1053a42) // 0.0416666233237390631894, 0x155553e1053a42.0p-57
const k_cosf_c2 = f64_from_bits(0xbf56c087e80f1e27) // -0.00138867637746099294692, -0x16c087e80f1e27.0p-62
const k_cosf_c3 = f64_from_bits(0x3ef99342e0ee5069) // 0.0000243904487962774090654, 0x199342e0ee5069.0p-68

// k_cosf is the cosine kernel on ~[-pi/4, pi/4].
fn k_cosf(x f64) f32 {
	z := x * x
	w := z * z
	r := k_cosf_c2 + z * k_cosf_c3
	return f32(((1.0 + z * k_cosf_c0) + w * k_cosf_c1) + (w * z) * r)
}

// k_tanf origin: FreeBSD /usr/src/lib/msun/src/k_tan.c
//
// ====================================================
// Copyright 2004 Sun Microsystems, Inc.  All Rights Reserved.
//
// Permission to use, copy, modify, and distribute this
// software is freely granted, provided that this notice
// is preserved.
// ====================================================

// |tan(x)/x - t(x)| < 2**-25.5 (~[-2e-08, 2e-08]).
const k_tanf_t = [
	f64_from_bits(0x3fd5554d3418c99f), // 0.333331395030791399758, 0x15554d3418c99f.0p-54
	f64_from_bits(0x3fc112fd38999f72), // 0.133392002712976742718, 0x1112fd38999f72.0p-55
	f64_from_bits(0x3fab54c91d865afe), // 0.0533812378445670393523, 0x1b54c91d865afe.0p-57
	f64_from_bits(0x3f991df3908c33ce), // 0.0245283181166547278873, 0x191df3908c33ce.0p-58
	f64_from_bits(0x3f685dadfcecf44e), // 0.00297435743359967304927, 0x185dadfcecf44e.0p-61
	f64_from_bits(0x3f8362b9bf971bcd), // 0.00946564784943673166728, 0x1362b9bf971bcd.0p-59
]!

// k_tanf is the tangent kernel on ~[-pi/4, pi/4]; with odd it returns
// -1/tan(x).
fn k_tanf(x f64, odd bool) f32 {
	z := x * x
	// Split up the polynomial into small independent terms to give
	// opportunities for parallel evaluation. The chosen splitting is
	// micro-optimized for Athlons (XP, X64). It costs 2 multiplications
	// relative to Horner's method on sequential machines.
	//
	// We add the small terms from lowest degree up for efficiency on
	// non-sequential machines (the lowest degree terms tend to be ready
	// earlier). Apart from this, we don't care about order of
	// operations, and don't need to to care since we have precision to
	// spare. However, the chosen splitting is good for accuracy too,
	// and would give results as accurate as Horner's method if the
	// small terms were added from highest degree down.
	mut r := k_tanf_t[4] + z * k_tanf_t[5]
	t := k_tanf_t[2] + z * k_tanf_t[3]
	w := z * z
	s := z * x
	u := k_tanf_t[0] + z * k_tanf_t[1]
	r = (x + s * u) + (s * w) * (t + w * r)
	return f32(if odd { -1.0 / r } else { r })
}

// Small multiples of pi/2 rounded to double precision (k * FRAC_PI_2).
const trigf_pio2_1 = f64_from_bits(0x3ff921fb54442d18)
const trigf_pio2_2 = f64_from_bits(0x400921fb54442d18)
const trigf_pio2_3 = f64_from_bits(0x4012d97c7f3321d2)
const trigf_pio2_4 = f64_from_bits(0x401921fb54442d18)

// sinf returns the sine of x (radians).
pub fn sinf(x f32) f32 {
	x64 := f64(x)

	mut ix := f32_to_bits(x)
	sign := (ix >> 31) != 0
	ix &= 0x7fffffff

	if ix <= 0x3f490fda {
		// |x| ~<= pi/4
		if ix < 0x39800000 {
			// |x| < 2**-12
			return x
		}
		return k_sinf(x64)
	}
	if ix <= 0x407b53d1 {
		// |x| ~<= 5*pi/4
		if ix <= 0x4016cbe3 {
			// |x| ~<= 3pi/4
			if sign {
				return -k_cosf(x64 + trigf_pio2_1)
			} else {
				return k_cosf(x64 - trigf_pio2_1)
			}
		}
		return k_sinf(if sign { -(x64 + trigf_pio2_2) } else { -(x64 - trigf_pio2_2) })
	}
	if ix <= 0x40e231d5 {
		// |x| ~<= 9*pi/4
		if ix <= 0x40afeddf {
			// |x| ~<= 7*pi/4
			if sign {
				return k_cosf(x64 + trigf_pio2_3)
			} else {
				return -k_cosf(x64 - trigf_pio2_3)
			}
		}
		return k_sinf(if sign { x64 + trigf_pio2_4 } else { x64 - trigf_pio2_4 })
	}

	// sin(Inf or NaN) is NaN
	if ix >= 0x7f800000 {
		return x - x
	}

	// general argument reduction needed
	n, y := rem_pio2f(x)
	return match n & 3 {
		0 { k_sinf(y) }
		1 { k_cosf(y) }
		2 { k_sinf(-y) }
		else { -k_cosf(y) }
	}
}

// cosf returns the cosine of x (radians).
pub fn cosf(x f32) f32 {
	x64 := f64(x)

	mut ix := f32_to_bits(x)
	sign := (ix >> 31) != 0
	ix &= 0x7fffffff

	if ix <= 0x3f490fda {
		// |x| ~<= pi/4
		if ix < 0x39800000 {
			// |x| < 2**-12
			return 1.0
		}
		return k_cosf(x64)
	}
	if ix <= 0x407b53d1 {
		// |x| ~<= 5*pi/4
		if ix > 0x4016cbe3 {
			// |x| ~> 3*pi/4
			return -k_cosf(if sign { x64 + trigf_pio2_2 } else { x64 - trigf_pio2_2 })
		} else if sign {
			return k_sinf(x64 + trigf_pio2_1)
		} else {
			return k_sinf(trigf_pio2_1 - x64)
		}
	}
	if ix <= 0x40e231d5 {
		// |x| ~<= 9*pi/4
		if ix > 0x40afeddf {
			// |x| ~> 7*pi/4
			return k_cosf(if sign { x64 + trigf_pio2_4 } else { x64 - trigf_pio2_4 })
		} else if sign {
			return k_sinf(-x64 - trigf_pio2_3)
		} else {
			return k_sinf(x64 - trigf_pio2_3)
		}
	}

	// cos(Inf or NaN) is NaN
	if ix >= 0x7f800000 {
		return x - x
	}

	// general argument reduction needed
	n, y := rem_pio2f(x)
	return match n & 3 {
		0 { k_cosf(y) }
		1 { k_sinf(-y) }
		2 { -k_cosf(y) }
		else { k_sinf(y) }
	}
}

// tanf returns the tangent of x (radians).
pub fn tanf(x f32) f32 {
	x64 := f64(x)

	mut ix := f32_to_bits(x)
	sign := (ix >> 31) != 0
	ix &= 0x7fffffff

	if ix <= 0x3f490fda {
		// |x| ~<= pi/4
		if ix < 0x39800000 {
			// |x| < 2**-12
			return x
		}
		return k_tanf(x64, false)
	}
	if ix <= 0x407b53d1 {
		// |x| ~<= 5*pi/4
		if ix <= 0x4016cbe3 {
			// |x| ~<= 3pi/4
			return k_tanf(if sign { x64 + trigf_pio2_1 } else { x64 - trigf_pio2_1 },
				true)
		} else {
			return k_tanf(if sign { x64 + trigf_pio2_2 } else { x64 - trigf_pio2_2 },
				false)
		}
	}
	if ix <= 0x40e231d5 {
		// |x| ~<= 9*pi/4
		if ix <= 0x40afeddf {
			// |x| ~<= 7*pi/4
			return k_tanf(if sign { x64 + trigf_pio2_3 } else { x64 - trigf_pio2_3 },
				true)
		} else {
			return k_tanf(if sign { x64 + trigf_pio2_4 } else { x64 - trigf_pio2_4 },
				false)
		}
	}

	// tan(Inf or NaN) is NaN
	if ix >= 0x7f800000 {
		return x - x
	}

	// argument reduction
	n, y := rem_pio2f(x)
	return k_tanf(y, n & 1 != 0)
}

// sincosf returns the sine and the cosine of x (radians), as (sin, cos).
pub fn sincosf(x f32) (f32, f32) {
	mut s := f32(0)
	mut c := f32(0)

	mut ix := f32_to_bits(x)
	sign := (ix >> 31) != 0
	ix &= 0x7fffffff

	// |x| ~<= pi/4
	if ix <= 0x3f490fda {
		// |x| < 2**-12
		if ix < 0x39800000 {
			return x, 1.0
		}
		return k_sinf(f64(x)), k_cosf(f64(x))
	}

	// |x| ~<= 5*pi/4
	if ix <= 0x407b53d1 {
		if ix <= 0x4016cbe3 {
			// |x| ~<= 3pi/4
			if sign {
				s = -k_cosf(f64(x) + trigf_pio2_1)
				c = k_sinf(f64(x) + trigf_pio2_1)
			} else {
				s = k_cosf(trigf_pio2_1 - f64(x))
				c = k_sinf(trigf_pio2_1 - f64(x))
			}
		}
		// -sin(x+c) is not correct if x+c could be 0: -0 vs +0
		else if sign {
			s = -k_sinf(f64(x) + trigf_pio2_2)
			c = -k_cosf(f64(x) + trigf_pio2_2)
		} else {
			s = -k_sinf(f64(x) - trigf_pio2_2)
			c = -k_cosf(f64(x) - trigf_pio2_2)
		}

		return s, c
	}

	// |x| ~<= 9*pi/4
	if ix <= 0x40e231d5 {
		if ix <= 0x40afeddf {
			// |x| ~<= 7*pi/4
			if sign {
				s = k_cosf(f64(x) + trigf_pio2_3)
				c = -k_sinf(f64(x) + trigf_pio2_3)
			} else {
				s = -k_cosf(f64(x) - trigf_pio2_3)
				c = k_sinf(f64(x) - trigf_pio2_3)
			}
		} else if sign {
			s = k_sinf(f64(x) + trigf_pio2_4)
			c = k_cosf(f64(x) + trigf_pio2_4)
		} else {
			s = k_sinf(f64(x) - trigf_pio2_4)
			c = k_cosf(f64(x) - trigf_pio2_4)
		}

		return s, c
	}

	// sin(Inf or NaN) is NaN
	if ix >= 0x7f800000 {
		rv := x - x
		return rv, rv
	}

	// general argument reduction needed
	n, y := rem_pio2f(x)
	s = k_sinf(y)
	c = k_cosf(y)
	match n & 3 {
		0 { return s, c }
		1 { return c, -s }
		2 { return -s, -c }
		else { return -c, s }
	}
}
