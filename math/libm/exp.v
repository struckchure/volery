// Exponentials: expf, exp2f, expm1f, exp, exp2, expm1 and the overflow
// helpers k_expo2f, k_expo2, expo2. Ported from the `libm` crate 0.2.16
// (expf.rs, exp2f.rs, expm1f.rs, k_expo2f.rs, exp.rs, exp2.rs, expm1.rs,
// k_expo2.rs, expo2.rs), itself from musl and FreeBSD's msun. Each function
// names its origin file. Notices carried by those files:
//
// e_expf.c, s_expm1f.c (conversion to float by Ian Lance Taylor, Cygnus
// Support, ian@cygnus.com) and s_expm1.c:
// ====================================================
// Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
//
// Developed at SunPro, a Sun Microsystems, Inc. business.
// Permission to use, copy, modify, and distribute this
// software is freely granted, provided that this notice
// is preserved.
// ====================================================
//
// e_exp.c:
// ====================================================
// Copyright (C) 2004 by Sun Microsystems, Inc. All rights reserved.
//
// Permission to use, copy, modify, and distribute this
// software is freely granted, provided that this notice
// is preserved.
// ====================================================
//
// s_exp2f.c and s_exp2.c:
// Copyright (c) 2005 David Schultz <das@FreeBSD.ORG>
// All rights reserved.
//
// Redistribution and use in source and binary forms, with or without
// modification, are permitted provided that the following conditions
// are met:
// 1. Redistributions of source code must retain the above copyright
//    notice, this list of conditions and the following disclaimer.
// 2. Redistributions in binary form must reproduce the above copyright
//    notice, this list of conditions and the following disclaimer in the
//    documentation and/or other materials provided with the distribution.
//
// THIS SOFTWARE IS PROVIDED BY THE AUTHOR AND CONTRIBUTORS ``AS IS'' AND
// ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
// IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
// ARE DISCLAIMED.  IN NO EVENT SHALL THE AUTHOR OR CONTRIBUTORS BE LIABLE
// FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL
// DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS
// OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION)
// HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT
// LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY
// OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF
// SUCH DAMAGE.
module libm

// expf constants.
const expf_half = [f32(0.5), -0.5]!
const expf_ln2_hi = f32(6.9314575195e-01) // 0x3f317200
const expf_ln2_lo = f32(1.4286067653e-06) // 0x35bfbe8e
const expf_inv_ln2 = f32(1.4426950216e+00) // 0x3fb8aa3b
// Domain [-0.34568, 0.34568], range ~[-4.278e-9, 4.447e-9]:
// |x*(exp(x)+1)/(exp(x)-1) - p(x)| < 2**-27.74
const expf_p1 = f32(1.6666625440e-1) // 0xaaaa8f.0p-26
const expf_p2 = f32(-2.7667332906e-3) // -0xb55215.0p-32

// expf returns e^x. Origin: FreeBSD /usr/src/lib/msun/src/e_expf.c.
pub fn expf(x_ f32) f32 {
	mut x := x_
	x1p127 := f32_from_bits(0x7f00_0000) // 0x1p127f === 2 ^ 127
	mut hx := f32_to_bits(x)
	sign := i32(hx >> 31) // sign bit of x
	signb := sign != 0
	hx &= 0x7fff_ffff // high word of |x|

	// special cases
	if hx >= 0x42ae_ac50 {
		// if |x| >= -87.33655f or NaN
		if hx > 0x7f80_0000 {
			// NaN
			return x
		}
		if hx >= 0x42b1_7218 && !signb {
			// x >= 88.722839f: overflow
			x *= x1p127
			return x
		}
		if signb {
			// underflow
			if hx >= 0x42cf_f1b5 {
				// x <= -103.972084f
				return 0
			}
		}
	}

	// argument reduction
	mut k := i32(0)
	mut hi := f32(0)
	mut lo := f32(0)
	if hx > 0x3eb1_7218 {
		// if |x| > 0.5 ln2
		if hx > 0x3f85_1592 {
			// if |x| > 1.5 ln2
			k = i32(expf_inv_ln2 * x + expf_half[sign])
		} else {
			k = 1 - sign - sign
		}
		kf := f32(k)
		hi = x - kf * expf_ln2_hi // k*ln2hi is exact here
		lo = kf * expf_ln2_lo
		x = hi - lo
	} else if hx > 0x3900_0000 {
		// |x| > 2**-14
		k = 0
		hi = x
		lo = 0
	} else {
		return 1 + x
	}

	// x is now in primary range
	xx := x * x
	c := x - xx * (expf_p1 + xx * expf_p2)
	y := 1 + (x * c / (2 - c) - lo + hi)
	return if k == 0 { y } else { scalbnf(y, int(k)) }
}

const exp2f_tblsize = 16

const exp2ft = [u64(0x3fe6_a09e_667f_3bcd), 0x3fe7_a114_73eb_0187, 0x3fe8_ace5_422a_a0db,
	0x3fe9_c491_82a3_f090, 0x3fea_e89f_995a_d3ad, 0x3fec_199b_dd85_529c, 0x3fed_5818_dcfb_a487,
	0x3fee_a4af_a2a4_90da, 0x3ff0_0000_0000_0000, 0x3ff0_b558_6cf9_890f, 0x3ff1_72b8_3c7d_517b,
	0x3ff2_387a_6e75_6238, 0x3ff3_06fe_0a31_b715, 0x3ff3_dea6_4c12_3422, 0x3ff4_bfda_d536_2a27,
	0x3ff5_ab07_dd48_5429]!

// exp2f returns 2^x. Origin: FreeBSD /usr/src/lib/msun/src/s_exp2f.c.
// Peak error < 0.501 ulp. Tang's method: x = k + i/16 + z, a 16-entry
// table of exp2(i/16) and a degree-4 polynomial for exp2(z), in f64.
pub fn exp2f(x_ f32) f32 {
	mut x := x_
	redux := f32_from_bits(0x4b40_0000) / f32(exp2f_tblsize)
	p1 := f32_from_bits(0x3f31_7218)
	p2 := f32_from_bits(0x3e75_fdf0)
	p3 := f32_from_bits(0x3d63_59a4)
	p4 := f32_from_bits(0x3c1d_964e)
	x1p127 := f32_from_bits(0x7f00_0000)

	// Filter out exceptional cases.
	ui := f32_to_bits(x)
	ix := ui & 0x7fff_ffff
	if ix > 0x42fc_0000 {
		// |x| > 126
		if ix > 0x7f80_0000 {
			// NaN
			return x
		}
		if ui >= 0x4300_0000 && ui < 0x8000_0000 {
			// x >= 128
			x *= x1p127
			return x
		}
		if ui >= 0x8000_0000 {
			// x < -126
			if ui >= 0xc316_0000 {
				// x <= -150
				return 0
			}
		}
	} else if ix <= 0x3300_0000 {
		// |x| <= 0x1p-25
		return 1 + x
	}

	// Reduce x, computing z, i0, and k.
	ur := f32_to_bits(x + redux)
	mut i0 := ur
	i0 += u32(exp2f_tblsize / 2)
	k := i0 / u32(exp2f_tblsize)
	ukf := f64_from_bits(u64(0x3ff + k) << 52)
	i0 &= u32(exp2f_tblsize - 1)
	mut uf := f32_from_bits(ur)
	uf -= redux
	z := f64(x - uf)
	// Compute r = exp2(y) = exp2ft[i0] * p(z).
	r0 := f64_from_bits(exp2ft[i0])
	t := r0 * z
	r := r0 + t * (f64(p1) + z * f64(p2)) + t * (z * z) * (f64(p3) + z * f64(p4))

	// Scale by 2**k
	return f32(r * ukf)
}

// expm1f constants.
const expm1f_ln2_hi = f32(6.9313812256e-01) // 0x3f317180
const expm1f_ln2_lo = f32(9.0580006145e-06) // 0x3717f7d1
const expm1f_inv_ln2 = f32(1.4426950216e+00) // 0x3fb8aa3b
// Domain [-0.34568, 0.34568], range ~[-6.694e-10, 6.696e-10]:
// |6 / x * (1 + 2 * (1 / (exp(x) - 1) - 1 / x)) - q(x)| < 2**-30.04
// Scaled coefficients: Qn_here = 2**n * Qn_for_q (see s_expm1.c):
const expm1f_q1 = f32(-3.3333212137e-2) // -0x888868.0p-28
const expm1f_q2 = f32(1.5807170421e-3) //  0xcf3010.0p-33

// expm1f returns e^x - 1, accurate for small x. Origin: FreeBSD
// /usr/src/lib/msun/src/s_expm1f.c.
pub fn expm1f(x_ f32) f32 {
	mut x := x_
	x1p127 := f32_from_bits(0x7f00_0000) // 0x1p127f === 2 ^ 127

	mut hx := f32_to_bits(x)
	sign := hx >> 31 != 0
	hx &= 0x7fff_ffff

	// filter out huge and non-finite argument
	if hx >= 0x4195_b844 {
		// if |x|>=27*ln2
		if hx > 0x7f80_0000 {
			// NaN
			return x
		}
		if sign {
			return -1
		}
		if hx > 0x42b1_7217 {
			// x > log(FLT_MAX)
			x *= x1p127
			return x
		}
	}

	mut k := i32(0)
	mut hi := f32(0)
	mut lo := f32(0)
	mut c := f32(0)
	// argument reduction
	if hx > 0x3eb1_7218 {
		// if  |x| > 0.5 ln2
		if hx < 0x3f85_1592 {
			// and |x| < 1.5 ln2
			if !sign {
				hi = x - expm1f_ln2_hi
				lo = expm1f_ln2_lo
				k = 1
			} else {
				hi = x + expm1f_ln2_hi
				lo = -expm1f_ln2_lo
				k = -1
			}
		} else {
			k = i32(expm1f_inv_ln2 * x + (if sign { f32(-0.5) } else { f32(0.5) }))
			t := f32(k)
			hi = x - t * expm1f_ln2_hi // t*ln2_hi is exact here
			lo = t * expm1f_ln2_lo
		}
		x = hi - lo
		c = (hi - x) - lo
	} else if hx < 0x3300_0000 {
		// when |x|<2**-25, return x
		return x
	} else {
		k = 0
	}

	// x is now in primary range
	hfx := f32(0.5) * x
	hxs := x * hfx
	r1 := 1 + hxs * (expm1f_q1 + hxs * expm1f_q2)
	t := 3 - r1 * hfx
	mut e := hxs * ((r1 - t) / (6 - x * t))
	if k == 0 {
		// c is 0
		return x - (x * e - hxs)
	}
	e = x * (e - c) - c
	e -= hxs
	// exp(x) ~ 2^k (x_reduced - e + 1)
	if k == -1 {
		return f32(0.5) * (x - e) - f32(0.5)
	}
	if k == 1 {
		if x < -0.25 {
			return -2 * (e - (x + f32(0.5)))
		}
		return 1 + 2 * (x - e)
	}
	twopk := f32_from_bits(u32((0x7f + k) << 23)) // 2^k
	if k < 0 || k > 56 {
		// suffice to return exp(x)-1
		mut y := x - e + 1
		if k == 128 {
			y = y * 2 * x1p127
		} else {
			y = y * twopk
		}
		return y - 1
	}
	uf := f32_from_bits(u32((0x7f - k) << 23)) // 2^-k
	if k < 23 {
		return (x - e + (1 - uf)) * twopk
	}
	return (x - (e + uf) + 1) * twopk
}

// k is such that k*ln2 has minimal relative error and x - kln2 > log(FLT_MIN)
const k_expo2f_k = 235

// k_expo2f returns expf(x)/2 for x >= log(FLT_MAX), slightly better than
// 0.5f*expf(x/2)*expf(x/2). Origin: musl src/math/__expo2f.c.
fn k_expo2f(x f32) f32 {
	k_ln2 := f32_from_bits(0x4322_e3bc)
	// note that k is odd and scale*scale overflows
	scale := f32_from_bits(u32(0x7f + k_expo2f_k / 2) << 23)
	// exp(x - k ln2) * 2**(k-1)
	return expf(x - k_ln2) * scale * scale
}

// exp constants.
const exp_half = [0.5, -0.5]!
const exp_ln2hi = 6.93147180369123816490e-01 // 0x3fe62e42, 0xfee00000
const exp_ln2lo = 1.90821492927058770002e-10 // 0x3dea39ef, 0x35793c76
const exp_invln2 = 1.44269504088896338700e+00 // 0x3ff71547, 0x652b82fe
const exp_p1 = 1.66666666666666019037e-01 // 0x3FC55555, 0x5555553E
const exp_p2 = -2.77777777770155933842e-03 // 0xBF66C16C, 0x16BEBD93
const exp_p3 = 6.61375632143793436117e-05 // 0x3F11566A, 0xAF25DE2C
const exp_p4 = -1.65339022054652515390e-06 // 0xBEBBBD41, 0xC5D26BF1
const exp_p5 = 4.13813679705723846039e-08 // 0x3E663769, 0x72BEA4D0

// exp returns e^x. Origin: FreeBSD /usr/src/lib/msun/src/e_exp.c.
//
// Method: reduce x = k*ln2 + r with |r| <= 0.5*ln2 (r = hi - lo); then
// exp(r) = 1 + r + r*c(r)/(2 - c(r)) with c(r) = r - (P1*r^2 + ... + P5*r^10),
// a degree-5 Remez fit with error below 2**-59; scale back by 2^k.
// The error is always less than 1 ulp. exp(x) overflows for
// x > 709.782712893383973096 and underflows for x < -745.133219101941108420.
pub fn exp(x_ f64) f64 {
	mut x := x_
	x1p1023 := f64_from_bits(0x7fe0_0000_0000_0000) // 0x1p1023 === 2 ^ 1023

	mut hx := u32(f64_to_bits(x) >> 32)
	sign := i32(hx >> 31)
	hx &= 0x7fff_ffff // high word of |x|

	// special cases
	if hx >= 0x4086_232b {
		// if |x| >= 708.39...
		if x != x {
			return x
		}
		if x > 709.782712893383973096 {
			// overflow if x!=inf
			x *= x1p1023
			return x
		}
		if x < -708.39641853226410622 {
			// underflow if x!=-inf
			if x < -745.13321910194110842 {
				return 0
			}
		}
	}

	// argument reduction
	mut k := i32(0)
	mut hi := 0.0
	mut lo := 0.0
	if hx > 0x3fd6_2e42 {
		// if |x| > 0.5 ln2
		if hx >= 0x3ff0_a2b2 {
			// if |x| >= 1.5 ln2
			k = i32(exp_invln2 * x + exp_half[sign])
		} else {
			k = 1 - sign - sign
		}
		hi = x - f64(k) * exp_ln2hi // k*ln2hi is exact here
		lo = f64(k) * exp_ln2lo
		x = hi - lo
	} else if hx > 0x3e30_0000 {
		// if |x| > 2**-28
		k = 0
		hi = x
		lo = 0
	} else {
		return 1 + x
	}

	// x is now in primary range
	xx := x * x
	c := x - xx * (exp_p1 + xx * (exp_p2 + xx * (exp_p3 + xx * (exp_p4 + xx * exp_p5))))
	y := 1 + (x * c / (2 - c) - lo + hi)
	return if k == 0 { y } else { scalbn(y, int(k)) }
}

const exp2_tblsize = 256

// exp2 returns 2^x. Origin: FreeBSD /usr/src/lib/msun/src/s_exp2.c.
// Peak error < 0.503 ulp for normalized results.
//
// Method (Gal and Bachelis): x = k + i/256 + z - eps[i] with integer k
// and |z - eps[i]| <= 2**-9 + 2**-39; exp2(x) = 2^k * exp2t[i] *
// exp2(z - eps[i]), with exp2t[i] = exp2(i/256 + eps[i]) accurate to
// 2**-64 (table `exp2_tbl`) and a degree-5 polynomial for the rest.
pub fn exp2(x_ f64) f64 {
	mut x := x_
	redux := f64_from_bits(0x4338_0000_0000_0000) / f64(exp2_tblsize)
	p1 := f64_from_bits(0x3fe6_2e42_fefa_39ef)
	p2 := f64_from_bits(0x3fce_bfbd_ff82_c575)
	p3 := f64_from_bits(0x3fac_6b08_d704_a0a6)
	p4 := f64_from_bits(0x3f83_b2ab_88f7_0400)
	p5 := f64_from_bits(0x3f55_d880_0387_5c74)
	x1p1023 := f64_from_bits(0x7fe0_0000_0000_0000)

	// Filter out exceptional cases.
	ui := f64_to_bits(x)
	ix := (ui >> 32) & 0x7fff_ffff
	if ix >= 0x408f_f000 {
		// |x| >= 1022 or nan
		if ix >= 0x4090_0000 && ui >> 63 == 0 {
			// x >= 1024 or nan: overflow
			x *= x1p1023
			return x
		}
		if ix >= 0x7ff0_0000 {
			// -inf or -nan
			return -1.0 / x
		}
		if ui >> 63 != 0 {
			// x <= -1022: underflow
			if x <= -1075.0 {
				return 0
			}
		}
	} else if ix < 0x3c90_0000 {
		// |x| < 0x1p-54
		return 1 + x
	}

	// Reduce x, computing z, i0, and k.
	ur := f64_to_bits(x + redux)
	mut i0 := u32(ur)
	i0 += u32(exp2_tblsize / 2) // wraps, as Rust's wrapping_add
	ku := i0 / u32(exp2_tblsize) * u32(exp2_tblsize)
	ki := i32(ku) / i32(exp2_tblsize)
	i0 %= u32(exp2_tblsize)
	uf := f64_from_bits(ur) - redux
	mut z := x - uf

	// Compute r = exp2(y) = exp2t[i0] * p(z - eps[i]).
	t := f64_from_bits(exp2_tbl[2 * i0]) // exp2t[i0]
	z -= f64_from_bits(exp2_tbl[2 * i0 + 1]) // eps[i0]
	r := t + t * z * (p1 + z * (p2 + z * (p3 + z * (p4 + z * p5))))

	return scalbn(r, int(ki))
}

// expm1 constants.
const expm1_o_threshold = 7.09782712893383973096e+02 // 0x40862E42, 0xFEFA39EF
const expm1_ln2_hi = 6.93147180369123816490e-01 // 0x3fe62e42, 0xfee00000
const expm1_ln2_lo = 1.90821492927058770002e-10 // 0x3dea39ef, 0x35793c76
const expm1_invln2 = 1.44269504088896338700e+00 // 0x3ff71547, 0x652b82fe
// Scaled Q's: Qn_here = 2**n * Qn_above, for R(2*z) where z = hxs = x*x/2:
const expm1_q1 = -3.33333333333331316428e-02 // BFA11111 111110F4
const expm1_q2 = 1.58730158725481460165e-03 // 3F5A01A0 19FE5585
const expm1_q3 = -7.93650757867487942473e-05 // BF14CE19 9EAADBB7
const expm1_q4 = 4.00821782732936239552e-06 // 3ED0CFCA 86E65239
const expm1_q5 = -2.01099218183624371326e-07 // BE8AFDB7 6E09C32D

// expm1 returns e^x - 1, accurate for small x. Origin: FreeBSD
// /usr/src/lib/msun/src/s_expm1.c.
pub fn expm1(x_ f64) f64 {
	mut x := x_
	mut ui := f64_to_bits(x)
	hx := u32((ui >> 32) & 0x7fff_ffff)
	sign := i32(ui >> 63)

	// filter out huge and non-finite argument
	if hx >= 0x4043_687a {
		// if |x|>=56*ln2
		if x != x {
			return x
		}
		if sign != 0 {
			return -1.0
		}
		if x > expm1_o_threshold {
			x *= f64_from_bits(0x7fe0_0000_0000_0000)
			return x
		}
	}

	mut hi := 0.0
	mut lo := 0.0
	mut k := i32(0)
	mut c := 0.0
	// argument reduction
	if hx > 0x3fd6_2e42 {
		// if  |x| > 0.5 ln2
		if hx < 0x3ff0_a2b2 {
			// and |x| < 1.5 ln2
			if sign == 0 {
				hi = x - expm1_ln2_hi
				lo = expm1_ln2_lo
				k = 1
			} else {
				hi = x + expm1_ln2_hi
				lo = -expm1_ln2_lo
				k = -1
			}
		} else {
			k = i32(expm1_invln2 * x + (if sign != 0 { -0.5 } else { 0.5 }))
			t := f64(k)
			hi = x - t * expm1_ln2_hi // t*ln2_hi is exact here
			lo = t * expm1_ln2_lo
		}
		x = hi - lo
		c = (hi - x) - lo
	} else if hx < 0x3c90_0000 {
		// |x| < 2**-54, return x
		return x
	} else {
		c = 0.0
		k = 0
	}

	// x is now in primary range
	hfx := 0.5 * x
	hxs := x * hfx
	r1 := 1.0 + hxs * (expm1_q1 + hxs * (expm1_q2 + hxs * (expm1_q3 + hxs * (expm1_q4 +
		hxs * expm1_q5))))
	t := 3.0 - r1 * hfx
	mut e := hxs * ((r1 - t) / (6.0 - x * t))
	if k == 0 {
		// c is 0
		return x - (x * e - hxs)
	}
	e = x * (e - c) - c
	e -= hxs
	// exp(x) ~ 2^k (x_reduced - e + 1)
	if k == -1 {
		return 0.5 * (x - e) - 0.5
	}
	if k == 1 {
		if x < -0.25 {
			return -2.0 * (e - (x + 0.5))
		}
		return 1.0 + 2.0 * (x - e)
	}
	ui = u64(0x3ff + k) << 52 // 2^k
	twopk := f64_from_bits(ui)
	mut y := 0.0
	if k < 0 || k > 56 {
		// suffice to return exp(x)-1
		y = x - e + 1.0
		if k == 1024 {
			y = y * 2.0 * f64_from_bits(0x7fe0_0000_0000_0000)
		} else {
			y = y * twopk
		}
		return y - 1.0
	}
	ui = u64(0x3ff - k) << 52 // 2^-k
	uf := f64_from_bits(ui)
	if k < 20 {
		y = (x - e + (1.0 - uf)) * twopk
	} else {
		y = (x - (e + uf) + 1.0) * twopk
	}
	return y
}

// k is such that k*ln2 has minimal relative error and x - kln2 > log(DBL_MIN)
const k_expo2_k = 2043

// k_expo2 returns exp(x)/2 for x >= log(DBL_MAX), slightly better than
// 0.5*exp(x/2)*exp(x/2). Origin: musl src/math/__expo2.c (k_expo2.rs).
fn k_expo2(x f64) f64 {
	k_ln2 := f64_from_bits(0x4096_2066_151a_dd8b)
	// note that k is odd and scale*scale overflows
	scale := f64_from_bits(u64(u32(0x3ff + k_expo2_k / 2) << 20) << 32)
	// exp(x - k ln2) * 2**(k-1)
	return exp(x - k_ln2) * scale * scale
}

// expo2 returns exp(x)/2 for x >= log(DBL_MAX), slightly better than
// 0.5*exp(x/2)*exp(x/2). Origin: musl src/math/__expo2.c (expo2.rs);
// the same computation as k_expo2, kept because the crate's sinh uses it.
fn expo2(x f64) f64 {
	// k is such that k*ln2 has minimal relative error and x - kln2 > log(DBL_MIN)
	kln2 := f64_from_bits(0x4096_2066_151a_dd8b)
	// note that k is odd and scale*scale overflows
	scale := combine_words(u32(0x3ff + k_expo2_k / 2) << 20, 0)
	// exp(x - k ln2) * 2**(k-1)
	return exp(x - kln2) * scale * scale
}
