// Double-precision sine, cosine and tangent.
// Origins (through the `libm` crate's ports):
// - sin, sincos: FreeBSD /usr/src/lib/msun/src/s_sin.c
// - cos:         FreeBSD /usr/src/lib/msun/src/s_cos.c
// - tan:         FreeBSD /usr/src/lib/msun/src/s_tan.c
// - k_sin:       FreeBSD /usr/src/lib/msun/src/k_sin.c
// - k_cos:       FreeBSD /usr/src/lib/msun/src/k_cos.c
// - k_tan:       FreeBSD /usr/src/lib/msun/src/k_tan.c (notice below)
//
// ====================================================
// Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
//
// Developed at SunPro, a Sun Microsystems, Inc. business.
// Permission to use, copy, modify, and distribute this
// software is freely granted, provided that this notice
// is preserved.
// ====================================================
//
// (k_sin.c and k_cos.c carry the same notice with "Developed at SunSoft".)
//
// Method (sin, cos, tan): let S, C and T denote sin, cos and tan on
// [-pi/4, +pi/4]. Reduce the argument x to y1+y2 = x-k*pi/2 in
// [-pi/4, +pi/4], and let n = k mod 4. Then:
//
//     n        sin(x)      cos(x)        tan(x)
//     ----------------------------------------------------------
//     0          S           C             T
//     1          C          -S            -1/T
//     2         -S          -C             T
//     3         -C           S            -1/T
//     ----------------------------------------------------------
//
// Special cases: trig(+-INF) is NaN; trig(NaN) is that NaN.
// Accuracy: trig(x) returns trig(x) nearly rounded.
module libm

const k_sin_s1 = f64_from_bits(0xbfc5555555555549) // -1.66666666666666324348e-01
const k_sin_s2 = f64_from_bits(0x3f8111111110f8a6) // 8.33333333332248946124e-03
const k_sin_s3 = f64_from_bits(0xbf2a01a019c161d5) // -1.98412698298579493134e-04
const k_sin_s4 = f64_from_bits(0x3ec71de357b1fe7d) // 2.75573137070700676789e-06
const k_sin_s5 = f64_from_bits(0xbe5ae5e68a2b9ceb) // -2.50507602534068634195e-08
const k_sin_s6 = f64_from_bits(0x3de5d93a5acfd57c) // 1.58969099521155010221e-10

// k_sin is the sine kernel on ~[-pi/4, pi/4] (except on -0), pi/4 ~ 0.7854.
// y is the tail of x; iy == 0 means y is taken as 0.
//
// Algorithm
//      1. Since sin(-x) = -sin(x), we need only to consider positive x.
//      2. Callers must return sin(-0) = -0 without calling here since our
//         odd polynomial is not evaluated in a way that preserves -0.
//         Callers may do the optimization sin(x) ~ x for tiny x.
//      3. sin(x) is approximated by a polynomial of degree 13 on
//         [0,pi/4]
//                               3            13
//              sin(x) ~ x + S1*x + ... + S6*x
//         where
//
//      |sin(x)         2     4     6     8     10     12  |     -58
//      |----- - (1+S1*x +S2*x +S3*x +S4*x +S5*x  +S6*x   )| <= 2
//      |  x                                               |
//
//      4. sin(x+y) = sin(x) + sin'(x')*y
//                  ~ sin(x) + (1-x*x/2)*y
//         For better accuracy, let
//                   3      2      2      2      2
//              r = x *(S2+x *(S3+x *(S4+x *(S5+x *S6))))
//         then                   3    2
//              sin(x) = x + (S1*x + (x *(r-y/2)+y))
fn k_sin(x f64, y f64, iy i32) f64 {
	z := x * x
	w := z * z
	r := k_sin_s2 + z * (k_sin_s3 + z * k_sin_s4) + z * w * (k_sin_s5 + z * k_sin_s6)
	v := z * x
	if iy == 0 {
		return x + v * (k_sin_s1 + z * r)
	} else {
		return x - ((z * (0.5 * y - v * r) - y) - v * k_sin_s1)
	}
}

const k_cos_c1 = f64_from_bits(0x3fa555555555554c) // 4.16666666666666019037e-02
const k_cos_c2 = f64_from_bits(0xbf56c16c16c15177) // -1.38888888888741095749e-03
const k_cos_c3 = f64_from_bits(0x3efa01a019cb1590) // 2.48015872894767294178e-05
const k_cos_c4 = f64_from_bits(0xbe927e4f809c52ad) // -2.75573143513906633035e-07
const k_cos_c5 = f64_from_bits(0x3e21ee9ebdb4b1c4) // 2.08757232129817482790e-09
const k_cos_c6 = f64_from_bits(0xbda8fae9be8838d4) // -1.13596475577881948265e-11

// k_cos is the cosine kernel on [-pi/4, pi/4], pi/4 ~ 0.785398164. y is
// the tail of x.
//
// Algorithm
//      1. Since cos(-x) = cos(x), we need only to consider positive x.
//      2. if x < 2^-27 (hx<0x3e400000 0), return 1 with inexact if x!=0.
//      3. cos(x) is approximated by a polynomial of degree 14 on
//         [0,pi/4]
//                                       4            14
//              cos(x) ~ 1 - x*x/2 + C1*x + ... + C6*x
//         where the remez error is
//
//      |              2     4     6     8     10    12     14 |     -58
//      |cos(x)-(1-.5*x +C1*x +C2*x +C3*x +C4*x +C5*x  +C6*x  )| <= 2
//      |                                                      |
//
//                     4     6     8     10    12     14
//      4. let r = C1*x +C2*x +C3*x +C4*x +C5*x  +C6*x  , then
//             cos(x) ~ 1 - x*x/2 + r
//         since cos(x+y) ~ cos(x) - sin(x)*y
//                        ~ cos(x) - x*y,
//         a correction term is necessary in cos(x) and hence
//              cos(x+y) = 1 - (x*x/2 - (r - x*y))
//         For better accuracy, rearrange to
//              cos(x+y) ~ w + (tmp + (r-x*y))
//         where w = 1 - x*x/2 and tmp is a tiny correction term
//         (1 - x*x/2 == w + tmp exactly in infinite precision).
//         The exactness of w + tmp in infinite precision depends on w
//         and tmp having the same precision as x.  If they have extra
//         precision due to compiler bugs, then the extra precision is
//         only good provided it is retained in all terms of the final
//         expression for cos().  Retention happens in all cases tested
//         under FreeBSD, so don't pessimize things by forcibly clipping
//         any extra precision in w.
fn k_cos(x f64, y f64) f64 {
	z := x * x
	w := z * z
	r := z * (k_cos_c1 + z * (k_cos_c2 + z * k_cos_c3)) + w * w * (k_cos_c4 + z * (k_cos_c5 +
		z * k_cos_c6))
	hz := 0.5 * z
	w1 := 1.0 - hz
	return w1 + (((1.0 - w1) - hz) + (z * r - x * y))
}

// k_tan origin: FreeBSD /usr/src/lib/msun/src/k_tan.c
//
// ====================================================
// Copyright 2004 Sun Microsystems, Inc.  All Rights Reserved.
//
// Permission to use, copy, modify, and distribute this
// software is freely granted, provided that this notice
// is preserved.
// ====================================================

const k_tan_t = [
	f64_from_bits(0x3fd5555555555563), // 3.33333333333334091986e-01
	f64_from_bits(0x3fc111111110fe7a), // 1.33333333333201242699e-01
	f64_from_bits(0x3faba1ba1bb341fe), // 5.39682539762260521377e-02
	f64_from_bits(0x3f9664f48406d637), // 2.18694882948595424599e-02
	f64_from_bits(0x3f8226e3e96e8493), // 8.86323982359930005737e-03
	f64_from_bits(0x3f6d6d22c9560328), // 3.59207910759131235356e-03
	f64_from_bits(0x3f57dbc8fee08315), // 1.45620945432529025516e-03
	f64_from_bits(0x3f4344d8f2f26501), // 5.88041240820264096874e-04
	f64_from_bits(0x3f3026f71a8d1068), // 2.46463134818469906812e-04
	f64_from_bits(0x3f147e88a03792a6), // 7.81794442939557092300e-05
	f64_from_bits(0x3f12b80f32f0a7e9), // 7.14072491382608190305e-05
	f64_from_bits(0xbef375cbdb605373), // -1.85586374855275456654e-05
	f64_from_bits(0x3efb2a7074bf7ad4), // 2.59073051863633712884e-05
]!
const k_tan_pio4 = f64_from_bits(0x3fe921fb54442d18) // 7.85398163397448278999e-01
const k_tan_pio4_lo = f64_from_bits(0x3c81a62633145c07) // 3.06161699786838301793e-17

// k_tan is the tangent kernel on ~[-pi/4, pi/4] (except on -0), pi/4 ~
// 0.7854. y is the tail of x; odd == 0 returns tan, odd == 1 returns -1/tan.
//
// Algorithm
//      1. Since tan(-x) = -tan(x), we need only to consider positive x.
//      2. Callers must return tan(-0) = -0 without calling here since our
//         odd polynomial is not evaluated in a way that preserves -0.
//         Callers may do the optimization tan(x) ~ x for tiny x.
//      3. tan(x) is approximated by a odd polynomial of degree 27 on
//         [0,0.67434]
//                               3             27
//              tan(x) ~ x + T1*x + ... + T13*x
//         where
//
//              |tan(x)         2     4            26   |     -59.2
//              |----- - (1+T1*x +T2*x +.... +T13*x    )| <= 2
//              |  x                                    |
//
//         Note: tan(x+y) = tan(x) + tan'(x)*y
//                        ~ tan(x) + (1+x*x)*y
//         Therefore, for better accuracy in computing tan(x+y), let
//                   3      2      2       2       2
//              r = x *(T2+x *(T3+x *(...+x *(T12+x *T13))))
//         then
//                                  3    2
//              tan(x+y) = x + (T1*x + (x *(r+y)+y))
//
//      4. For x in [0.67434,pi/4],  let y = pi/4 - x, then
//              tan(x) = tan(pi/4-y) = (1-tan(y))/(1+tan(y))
//                     = 1 - 2*(tan(y) - (tan(y)^2)/(1+tan(y)))
fn k_tan(x_ f64, y_ f64, odd i32) f64 {
	mut x := x_
	mut y := y_
	hx := u32(f64_to_bits(x) >> 32)
	big := (hx & 0x7fffffff) >= 0x3fe59428 // |x| >= 0.6744
	if big {
		sign := hx >> 31
		if sign != 0 {
			x = -x
			y = -y
		}
		x = (k_tan_pio4 - x) + (k_tan_pio4_lo - y)
		y = 0.0
	}
	z := x * x
	w := z * z
	// Break x^5*(T[1]+x^2*T[2]+...) into
	// x^5(T[1]+x^4*T[3]+...+x^20*T[11]) +
	// x^5(x^2*(T[2]+x^4*T[4]+...+x^22*[T12]))
	r := k_tan_t[1] + w * (k_tan_t[3] + w * (k_tan_t[5] + w * (k_tan_t[7] + w * (k_tan_t[9] +
		w * k_tan_t[11]))))
	v := z * (k_tan_t[2] + w * (k_tan_t[4] + w * (k_tan_t[6] + w * (k_tan_t[8] + w * (k_tan_t[10] +
		w * k_tan_t[12])))))
	s := z * x
	r1 := y + z * (s * (r + v) + y) + s * k_tan_t[0]
	w1 := x + r1
	if big {
		sign := hx >> 31
		s1 := 1.0 - 2.0 * f64(odd)
		v1 := s1 - 2.0 * (x + (r1 - w1 * w1 / (w1 + s1)))
		return if sign != 0 { -v1 } else { v1 }
	}
	if odd == 0 {
		return w1
	}
	// -1.0/(x+r) has up to 2ulp error, so compute it accurately
	w0 := zero_low_word(w1)
	v2 := r1 - (w0 - x) // w0+v2 = r1+x
	a := -1.0 / w1
	a0 := zero_low_word(a)
	return a0 + a * (1.0 + a0 * w0 + a0 * v2)
}

// zero_low_word clears the low 32 bits of x.
fn zero_low_word(x f64) f64 {
	return f64_from_bits(f64_to_bits(x) & 0xffff_ffff_0000_0000)
}

// sin returns the sine of x (radians).
pub fn sin(x f64) f64 {
	// High word of x.
	ix := u32(f64_to_bits(x) >> 32) & 0x7fffffff

	// |x| ~< pi/4
	if ix <= 0x3fe921fb {
		if ix < 0x3e500000 {
			// |x| < 2**-26
			return x
		}
		return k_sin(x, 0.0, 0)
	}

	// sin(Inf or NaN) is NaN
	if ix >= 0x7ff00000 {
		return x - x
	}

	// argument reduction needed
	n, y0, y1 := rem_pio2(x)
	return match n & 3 {
		0 { k_sin(y0, y1, 1) }
		1 { k_cos(y0, y1) }
		2 { -k_sin(y0, y1, 1) }
		else { -k_cos(y0, y1) }
	}
}

// cos returns the cosine of x (radians).
pub fn cos(x f64) f64 {
	ix := u32(f64_to_bits(x) >> 32) & 0x7fffffff

	// |x| ~< pi/4
	if ix <= 0x3fe921fb {
		if ix < 0x3e46a09e {
			// if x < 2**-27 * sqrt(2)
			if i32(x) == 0 {
				return 1.0
			}
		}
		return k_cos(x, 0.0)
	}

	// cos(Inf or NaN) is NaN
	if ix >= 0x7ff00000 {
		return x - x
	}

	// argument reduction needed
	n, y0, y1 := rem_pio2(x)
	return match n & 3 {
		0 { k_cos(y0, y1) }
		1 { -k_sin(y0, y1, 1) }
		2 { -k_cos(y0, y1) }
		else { k_sin(y0, y1, 1) }
	}
}

// tan returns the tangent of x (radians).
pub fn tan(x f64) f64 {
	ix := u32(f64_to_bits(x) >> 32) & 0x7fffffff
	// |x| ~< pi/4
	if ix <= 0x3fe921fb {
		if ix < 0x3e400000 {
			// |x| < 2**-27
			return x
		}
		return k_tan(x, 0.0, 0)
	}

	// tan(Inf or NaN) is NaN
	if ix >= 0x7ff00000 {
		return x - x
	}

	// argument reduction
	n, y0, y1 := rem_pio2(x)
	return k_tan(y0, y1, n & 1)
}

// sincos returns the sine and the cosine of x (radians), as (sin, cos).
pub fn sincos(x f64) (f64, f64) {
	ix := u32(f64_to_bits(x) >> 32) & 0x7fffffff

	// |x| ~< pi/4
	if ix <= 0x3fe921fb {
		// if |x| < 2**-27 * sqrt(2)
		if ix < 0x3e46a09e {
			return x, 1.0
		}
		return k_sin(x, 0.0, 0), k_cos(x, 0.0)
	}

	// sincos(Inf or NaN) is NaN
	if ix >= 0x7ff00000 {
		rv := x - x
		return rv, rv
	}

	// argument reduction needed
	n, y0, y1 := rem_pio2(x)
	s := k_sin(y0, y1, 1)
	c := k_cos(y0, y1)
	match n & 3 {
		0 { return s, c }
		1 { return c, -s }
		2 { return -s, -c }
		else { return -c, s }
	}
}
