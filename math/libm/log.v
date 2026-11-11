// Logarithms: logf, log2f, log10f, log1pf, log, log2, log10, log1p.
// Ported from the `libm` crate 0.2.16 (logf.rs, log2f.rs, log10f.rs,
// log1pf.rs, log.rs, log2.rs, log10.rs, log1p.rs), itself from musl and
// FreeBSD's msun. Each function names its origin file. Notice carried by
// e_logf.c (conversion to float by Ian Lance Taylor, Cygnus Support,
// ian@cygnus.com), e_log2f.c, e_log10f.c, s_log1pf.c and s_log1p.c
// (Developed at SunPro), and e_log.c, e_log2.c, e_log10.c (Developed at
// SunSoft):
// ====================================================
// Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
//
// Developed at SunPro, a Sun Microsystems, Inc. business.
// Permission to use, copy, modify, and distribute this
// software is freely granted, provided that this notice
// is preserved.
// ====================================================
module libm

// f32 log constants (logf, log2f, log10f, log1pf share them in musl).
const logf_ln2_hi = f32(6.9313812256e-01) // 0x3f317180
const logf_ln2_lo = f32(9.0580006145e-06) // 0x3717f7d1
// |(log(1+s)-log(1-s))/s - Lg(s)| < 2**-34.24 (~[-4.95e-11, 4.97e-11]).
const logf_lg1 = f32(0.66666662693) // 0xaaaaaa.0p-24
const logf_lg2 = f32(0.40000972152) // 0xccce13.0p-25
const logf_lg3 = f32(0.28498786688) // 0x91e9ee.0p-25
const logf_lg4 = f32(0.24279078841) // 0xf89e26.0p-26
const log2f_ivln2hi = f32(1.4428710938e+00) // 0x3fb8b000
const log2f_ivln2lo = f32(-1.7605285393e-04) // 0xb9389ad4
const log10f_ivln10hi = f32(4.3432617188e-01) // 0x3ede6000
const log10f_ivln10lo = f32(-3.1689971365e-05) // 0xb804ead9
const log10f_log10_2hi = f32(3.0102920532e-01) // 0x3e9a2080
const log10f_log10_2lo = f32(7.9034151668e-07) // 0x355427db

// logf returns the natural logarithm of x. Origin: FreeBSD
// /usr/src/lib/msun/src/e_logf.c.
pub fn logf(x_ f32) f32 {
	mut x := x_
	x1p25 := f32_from_bits(0x4c00_0000) // 0x1p25f === 2 ^ 25

	mut ix := f32_to_bits(x)
	mut k := i32(0)

	if ix < 0x0080_0000 || ix >> 31 != 0 {
		// x < 2**-126
		if ix << 1 == 0 {
			return -1 / (x * x) // log(+-0)=-inf
		}
		if ix >> 31 != 0 {
			return (x - x) / zero_f32 // log(-#) = NaN
		}
		// subnormal number, scale up x
		k -= 25
		x *= x1p25
		ix = f32_to_bits(x)
	} else if ix >= 0x7f80_0000 {
		return x
	} else if ix == 0x3f80_0000 {
		return 0
	}

	// reduce x into [sqrt(2)/2, sqrt(2)]
	ix += 0x3f80_0000 - 0x3f35_04f3
	k += i32(ix >> 23) - 0x7f
	ix = (ix & 0x007f_ffff) + 0x3f35_04f3
	x = f32_from_bits(ix)

	f := x - 1
	s := f / (2 + f)
	z := s * s
	w := z * z
	t1 := w * (logf_lg2 + w * logf_lg4)
	t2 := z * (logf_lg1 + w * logf_lg3)
	r := t2 + t1
	hfsq := f32(0.5) * f * f
	dk := f32(k)
	return s * (hfsq + r) + dk * logf_ln2_lo - hfsq + f + dk * logf_ln2_hi
}

// log2f returns the base 2 logarithm of x. Origin: FreeBSD
// /usr/src/lib/msun/src/e_log2f.c (see log2 for the method).
pub fn log2f(x_ f32) f32 {
	mut x := x_
	x1p25f := f32_from_bits(0x4c00_0000) // 0x1p25f === 2 ^ 25

	mut ui := f32_to_bits(x)
	mut ix := ui
	mut k := i32(0)
	if ix < 0x0080_0000 || ix >> 31 > 0 {
		// x < 2**-126
		if ix << 1 == 0 {
			return -1 / (x * x) // log(+-0)=-inf
		}
		if ix >> 31 > 0 {
			return (x - x) / zero_f32 // log(-#) = NaN
		}
		// subnormal number, scale up x
		k -= 25
		x *= x1p25f
		ui = f32_to_bits(x)
		ix = ui
	} else if ix >= 0x7f80_0000 {
		return x
	} else if ix == 0x3f80_0000 {
		return 0
	}

	// reduce x into [sqrt(2)/2, sqrt(2)]
	ix += 0x3f80_0000 - 0x3f35_04f3
	k += i32(ix >> 23) - 0x7f
	ix = (ix & 0x007f_ffff) + 0x3f35_04f3
	ui = ix
	x = f32_from_bits(ui)

	f := x - 1.0
	s := f / (2.0 + f)
	z := s * s
	w := z * z
	t1 := w * (logf_lg2 + w * logf_lg4)
	t2 := z * (logf_lg1 + w * logf_lg3)
	r := t2 + t1
	hfsq := f32(0.5) * f * f

	mut hi := f - hfsq
	ui = f32_to_bits(hi)
	ui &= 0xffff_f000
	hi = f32_from_bits(ui)
	lo := f - hi - hfsq + s * (hfsq + r)
	return (lo + hi) * log2f_ivln2lo + lo * log2f_ivln2hi + hi * log2f_ivln2hi + f32(k)
}

// log10f returns the base 10 logarithm of x. Origin: FreeBSD
// /usr/src/lib/msun/src/e_log10f.c (see log10 for the method).
pub fn log10f(x_ f32) f32 {
	mut x := x_
	x1p25f := f32_from_bits(0x4c00_0000) // 0x1p25f === 2 ^ 25

	mut ui := f32_to_bits(x)
	mut ix := ui
	mut k := i32(0)
	if ix < 0x0080_0000 || ix >> 31 > 0 {
		// x < 2**-126
		if ix << 1 == 0 {
			return -1 / (x * x) // log(+-0)=-inf
		}
		if ix >> 31 > 0 {
			return (x - x) / zero_f32 // log(-#) = NaN
		}
		// subnormal number, scale up x
		k -= 25
		x *= x1p25f
		ui = f32_to_bits(x)
		ix = ui
	} else if ix >= 0x7f80_0000 {
		return x
	} else if ix == 0x3f80_0000 {
		return 0
	}

	// reduce x into [sqrt(2)/2, sqrt(2)]
	ix += 0x3f80_0000 - 0x3f35_04f3
	k += i32(ix >> 23) - 0x7f
	ix = (ix & 0x007f_ffff) + 0x3f35_04f3
	ui = ix
	x = f32_from_bits(ui)

	f := x - 1.0
	s := f / (2.0 + f)
	z := s * s
	w := z * z
	t1 := w * (logf_lg2 + w * logf_lg4)
	t2 := z * (logf_lg1 + w * logf_lg3)
	r := t2 + t1
	hfsq := f32(0.5) * f * f

	mut hi := f - hfsq
	ui = f32_to_bits(hi)
	ui &= 0xffff_f000
	hi = f32_from_bits(ui)
	lo := f - hi - hfsq + s * (hfsq + r)
	dk := f32(k)
	return dk * log10f_log10_2lo + (lo + hi) * log10f_ivln10lo + lo * log10f_ivln10hi +
		hi * log10f_ivln10hi + dk * log10f_log10_2hi
}

// log1pf returns the natural logarithm of 1 + x, accurate for small x.
// Origin: FreeBSD /usr/src/lib/msun/src/s_log1pf.c.
pub fn log1pf(x f32) f32 {
	mut ui := f32_to_bits(x)
	mut f := f32(0)
	mut c := f32(0)
	ix := ui
	mut k := i32(1)
	if ix < 0x3ed4_13d0 || ix >> 31 > 0 {
		// 1+x < sqrt(2)+
		if ix >= 0xbf80_0000 {
			// x <= -1.0
			if x == -1 {
				return x / zero_f32 // log1p(-1)=+inf
			}
			return (x - x) / zero_f32 // log1p(x<-1)=NaN
		}
		if ix << 1 < u32(0x3380_0000) << 1 {
			// |x| < 2**-24
			return x
		}
		if ix <= 0xbe95_f619 {
			// sqrt(2)/2- <= 1+x < sqrt(2)+
			k = 0
			c = 0
			f = x
		}
	} else if ix >= 0x7f80_0000 {
		return x
	}
	if k > 0 {
		ui = f32_to_bits(1 + x)
		mut iu := ui
		iu += 0x3f80_0000 - 0x3f35_04f3
		k = i32(iu >> 23) - 0x7f
		// correction term ~ log(1+x)-log(u), avoid underflow in c/u
		if k < 25 {
			c = if k >= 2 {
				1 - (f32_from_bits(ui) - x)
			} else {
				x - (f32_from_bits(ui) - 1)
			}
			c /= f32_from_bits(ui)
		} else {
			c = 0
		}
		// reduce u into [sqrt(2)/2, sqrt(2)]
		iu = (iu & 0x007f_ffff) + 0x3f35_04f3
		ui = iu
		f = f32_from_bits(ui) - 1
	}
	s := f / (2.0 + f)
	z := s * s
	w := z * z
	t1 := w * (logf_lg2 + w * logf_lg4)
	t2 := z * (logf_lg1 + w * logf_lg3)
	r := t2 + t1
	hfsq := f32(0.5) * f * f
	dk := f32(k)
	return s * (hfsq + r) + (dk * logf_ln2_lo + c) - hfsq + f + dk * logf_ln2_hi
}

// f64 log constants (log, log2, log10, log1p share them in musl).
const log_ln2_hi = 6.93147180369123816490e-01 // 3fe62e42 fee00000
const log_ln2_lo = 1.90821492927058770002e-10 // 3dea39ef 35793c76
const log_lg1 = 6.666666666666735130e-01 // 3FE55555 55555593
const log_lg2 = 3.999999999940941908e-01 // 3FD99999 9997FA04
const log_lg3 = 2.857142874366239149e-01 // 3FD24924 94229359
const log_lg4 = 2.222219843214978396e-01 // 3FCC71C5 1D8E78AF
const log_lg5 = 1.818357216161805012e-01 // 3FC74664 96CB03DE
const log_lg6 = 1.531383769920937332e-01 // 3FC39A09 D078C69F
const log_lg7 = 1.479819860511658591e-01 // 3FC2F112 DF3E5244
const log2_ivln2hi = 1.44269504072144627571e+00 // 0x3ff71547, 0x65200000
const log2_ivln2lo = 1.67517131648865118353e-10 // 0x3de705fc, 0x2eefa200
const log10_ivln10hi = 4.34294481878168880939e-01 // 0x3fdbcb7b, 0x15200000
const log10_ivln10lo = 2.50829467116452752298e-11 // 0x3dbb9438, 0xca9aadd5
const log10_log10_2hi = 3.01029995663611771306e-01 // 0x3FD34413, 0x509F6000
const log10_log10_2lo = 3.69423907715893078616e-13 // 0x3D59FEF3, 0x11F12B36

// log returns the natural logarithm of x. Origin: FreeBSD
// /usr/src/lib/msun/src/e_log.c.
//
// Method: x = 2^k * (1+f) with sqrt(2)/2 < 1+f < sqrt(2); s = f/(2+f);
// log(1+f) = 2s + s*R(s*s), R a degree-14 Remez fit (error 2**-58.45),
// computed as f - (hfsq - s*(hfsq+R)) with hfsq = f*f/2; then add
// k*ln2 = k*ln2_hi + k*ln2_lo. The error is always less than 1 ulp.
pub fn log(x_ f64) f64 {
	mut x := x_
	x1p54 := f64_from_bits(0x4350_0000_0000_0000) // 0x1p54 === 2 ^ 54

	mut ui := f64_to_bits(x)
	mut hx := u32(ui >> 32)
	mut k := i32(0)

	if hx < 0x0010_0000 || hx >> 31 != 0 {
		// x < 2**-126
		if ui << 1 == 0 {
			return -1 / (x * x) // log(+-0)=-inf
		}
		if hx >> 31 != 0 {
			return (x - x) / zero_f64 // log(-#) = NaN
		}
		// subnormal number, scale x up
		k -= 54
		x *= x1p54
		ui = f64_to_bits(x)
		hx = u32(ui >> 32)
	} else if hx >= 0x7ff0_0000 {
		return x
	} else if hx == 0x3ff0_0000 && ui << 32 == 0 {
		return 0
	}

	// reduce x into [sqrt(2)/2, sqrt(2)]
	hx += 0x3ff0_0000 - 0x3fe6_a09e
	k += i32(hx >> 20) - 0x3ff
	hx = (hx & 0x000f_ffff) + 0x3fe6_a09e
	ui = (u64(hx) << 32) | (ui & 0xffff_ffff)
	x = f64_from_bits(ui)

	f := x - 1.0
	hfsq := 0.5 * f * f
	s := f / (2.0 + f)
	z := s * s
	w := z * z
	t1 := w * (log_lg2 + w * (log_lg4 + w * log_lg6))
	t2 := z * (log_lg1 + w * (log_lg3 + w * (log_lg5 + w * log_lg7)))
	r := t2 + t1
	dk := f64(k)
	return s * (hfsq + r) + dk * log_ln2_lo - hfsq + f + dk * log_ln2_hi
}

// log2 returns the base 2 logarithm of x. Origin: FreeBSD
// /usr/src/lib/msun/src/e_log2.c.
//
// Reduce x to 2^k (1+f) and calculate r = log(1+f) - f + f*f/2 as in log,
// then combine and scale in extra precision:
// log2(x) = (f - f*f/2 + r)/log(2) + k
pub fn log2(x_ f64) f64 {
	mut x := x_
	x1p54 := f64_from_bits(0x4350_0000_0000_0000) // 0x1p54 === 2 ^ 54

	mut ui := f64_to_bits(x)
	mut hx := u32(ui >> 32)
	mut k := i32(0)
	if hx < 0x0010_0000 || hx >> 31 > 0 {
		if ui << 1 == 0 {
			return -1 / (x * x) // log(+-0)=-inf
		}
		if hx >> 31 > 0 {
			return (x - x) / zero_f64 // log(-#) = NaN
		}
		// subnormal number, scale x up
		k -= 54
		x *= x1p54
		ui = f64_to_bits(x)
		hx = u32(ui >> 32)
	} else if hx >= 0x7ff0_0000 {
		return x
	} else if hx == 0x3ff0_0000 && ui << 32 == 0 {
		return 0
	}

	// reduce x into [sqrt(2)/2, sqrt(2)]
	hx += 0x3ff0_0000 - 0x3fe6_a09e
	k += i32(hx >> 20) - 0x3ff
	hx = (hx & 0x000f_ffff) + 0x3fe6_a09e
	ui = (u64(hx) << 32) | (ui & 0xffff_ffff)
	x = f64_from_bits(ui)

	f := x - 1.0
	hfsq := 0.5 * f * f
	s := f / (2.0 + f)
	z := s * s
	mut w := z * z
	t1 := w * (log_lg2 + w * (log_lg4 + w * log_lg6))
	t2 := z * (log_lg1 + w * (log_lg3 + w * (log_lg5 + w * log_lg7)))
	r := t2 + t1

	// hi+lo = f - hfsq + s*(hfsq+R) ~ log(1+f)
	mut hi := f - hfsq
	ui = f64_to_bits(hi)
	ui &= 0xffff_ffff_0000_0000
	hi = f64_from_bits(ui)
	lo := f - hi - hfsq + s * (hfsq + r)

	mut val_hi := hi * log2_ivln2hi
	mut val_lo := (lo + hi) * log2_ivln2lo + lo * log2_ivln2hi

	// spadd(val_hi, val_lo, y), except for not using double_t:
	y := f64(k)
	w = y + val_hi
	val_lo += (y - w) + val_hi
	val_hi = w

	return val_lo + val_hi
}

// log10 returns the base 10 logarithm of x. Origin: FreeBSD
// /usr/src/lib/msun/src/e_log10.c (see log2 for the method).
pub fn log10(x_ f64) f64 {
	mut x := x_
	x1p54 := f64_from_bits(0x4350_0000_0000_0000) // 0x1p54 === 2 ^ 54

	mut ui := f64_to_bits(x)
	mut hx := u32(ui >> 32)
	mut k := i32(0)
	if hx < 0x0010_0000 || hx >> 31 > 0 {
		if ui << 1 == 0 {
			return -1 / (x * x) // log(+-0)=-inf
		}
		if hx >> 31 > 0 {
			return (x - x) / zero_f64 // log(-#) = NaN
		}
		// subnormal number, scale x up
		k -= 54
		x *= x1p54
		ui = f64_to_bits(x)
		hx = u32(ui >> 32)
	} else if hx >= 0x7ff0_0000 {
		return x
	} else if hx == 0x3ff0_0000 && ui << 32 == 0 {
		return 0
	}

	// reduce x into [sqrt(2)/2, sqrt(2)]
	hx += 0x3ff0_0000 - 0x3fe6_a09e
	k += i32(hx >> 20) - 0x3ff
	hx = (hx & 0x000f_ffff) + 0x3fe6_a09e
	ui = (u64(hx) << 32) | (ui & 0xffff_ffff)
	x = f64_from_bits(ui)

	f := x - 1.0
	hfsq := 0.5 * f * f
	s := f / (2.0 + f)
	z := s * s
	mut w := z * z
	t1 := w * (log_lg2 + w * (log_lg4 + w * log_lg6))
	t2 := z * (log_lg1 + w * (log_lg3 + w * (log_lg5 + w * log_lg7)))
	r := t2 + t1

	// hi+lo = f - hfsq + s*(hfsq+R) ~ log(1+f)
	mut hi := f - hfsq
	ui = f64_to_bits(hi)
	ui &= 0xffff_ffff_0000_0000
	hi = f64_from_bits(ui)
	lo := f - hi - hfsq + s * (hfsq + r)

	// val_hi+val_lo ~ log10(1+f) + k*log10(2)
	mut val_hi := hi * log10_ivln10hi
	dk := f64(k)
	y := dk * log10_log10_2hi
	mut val_lo := dk * log10_log10_2lo + (lo + hi) * log10_ivln10lo + lo * log10_ivln10hi

	// Extra precision in for adding y is not strictly needed since there is
	// no very large cancellation near x = sqrt(2) or x = 1/sqrt(2), but we
	// do it anyway since it costs little on CPUs with some parallelism and
	// it reduces the error for many args.
	w = y + val_hi
	val_lo += (y - w) + val_hi
	val_hi = w

	return val_lo + val_hi
}

// log1p returns the natural logarithm of 1 + x, accurate for small x.
// Origin: FreeBSD /usr/src/lib/msun/src/s_log1p.c.
//
// Method: 1+x = 2^k * (1+f) with sqrt(2)/2 < 1+f < sqrt(2). If k != 0, f
// may not be exact: with u = 1+x rounded, c = (1+x)-u, log(1+x) - log(u)
// ~ c/u is added back. log(1+f) as in log. The error is always less than
// 1 ulp.
pub fn log1p(x f64) f64 {
	mut ui := f64_to_bits(x)
	mut f := 0.0
	mut c := 0.0
	hx := u32(ui >> 32)
	mut k := i32(1)
	if hx < 0x3fda_827a || hx >> 31 > 0 {
		// 1+x < sqrt(2)+
		if hx >= 0xbff0_0000 {
			// x <= -1.0
			if x == -1.0 {
				return x / zero_f64 // log1p(-1) = -inf
			}
			return (x - x) / zero_f64 // log1p(x<-1) = NaN
		}
		if hx << 1 < u32(0x3ca0_0000) << 1 {
			// |x| < 2**-53
			return x
		}
		if hx <= 0xbfd2_bec4 {
			// sqrt(2)/2- <= 1+x < sqrt(2)+
			k = 0
			c = 0.0
			f = x
		}
	} else if hx >= 0x7ff0_0000 {
		return x
	}
	if k > 0 {
		ui = f64_to_bits(1.0 + x)
		mut hu := u32(ui >> 32)
		hu += 0x3ff0_0000 - 0x3fe6_a09e
		k = i32(hu >> 20) - 0x3ff
		// correction term ~ log(1+x)-log(u), avoid underflow in c/u
		if k < 54 {
			c = if k >= 2 {
				1.0 - (f64_from_bits(ui) - x)
			} else {
				x - (f64_from_bits(ui) - 1.0)
			}
			c /= f64_from_bits(ui)
		} else {
			c = 0.0
		}
		// reduce u into [sqrt(2)/2, sqrt(2)]
		hu = (hu & 0x000f_ffff) + 0x3fe6_a09e
		ui = (u64(hu) << 32) | (ui & 0xffff_ffff)
		f = f64_from_bits(ui) - 1.0
	}
	hfsq := 0.5 * f * f
	s := f / (2.0 + f)
	z := s * s
	w := z * z
	t1 := w * (log_lg2 + w * (log_lg4 + w * log_lg6))
	t2 := z * (log_lg1 + w * (log_lg3 + w * (log_lg5 + w * log_lg7)))
	r := t2 + t1
	dk := f64(k)
	return s * (hfsq + r) + (dk * log_ln2_lo + c) - hfsq + f + dk * log_ln2_hi
}
