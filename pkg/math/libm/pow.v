// Power: powf and pow. Ported from the `libm` crate 0.2.16 (powf.rs,
// pow.rs), itself from musl and FreeBSD's msun.
//
// powf.rs, origin FreeBSD /usr/src/lib/msun/src/e_powf.c (conversion to
// float by Ian Lance Taylor, Cygnus Support, ian@cygnus.com):
// ====================================================
// Copyright (C) 1993 by Sun Microsystems, Inc. All rights reserved.
//
// Developed at SunPro, a Sun Microsystems, Inc. business.
// Permission to use, copy, modify, and distribute this
// software is freely granted, provided that this notice
// is preserved.
// ====================================================
//
// pow.rs, origin FreeBSD /usr/src/lib/msun/src/e_pow.c:
// ====================================================
// Copyright (C) 2004 by Sun Microsystems, Inc. All rights reserved.
//
// Permission to use, copy, modify, and distribute this
// software is freely granted, provided that this notice
// is preserved.
// ====================================================
module libm

// powf constants.
const powf_bp = [f32(1.0), 1.5]!
const powf_dp_h = [f32(0.0), 5.84960938e-01]! // 0x3f15c000
const powf_dp_l = [f32(0.0), 1.56322085e-06]! // 0x35d1cfdc
const powf_two24 = f32(16777216.0) // 0x4b800000
const powf_huge = f32(1.0e30)
const powf_tiny = f32(1.0e-30)
const powf_l1 = f32(6.0000002384e-01) // 0x3f19999a
const powf_l2 = f32(4.2857143283e-01) // 0x3edb6db7
const powf_l3 = f32(3.3333334327e-01) // 0x3eaaaaab
const powf_l4 = f32(2.7272811532e-01) // 0x3e8ba305
const powf_l5 = f32(2.3066075146e-01) // 0x3e6c3255
const powf_l6 = f32(2.0697501302e-01) // 0x3e53f142
const powf_p1 = f32(1.6666667163e-01) // 0x3e2aaaab
const powf_p2 = f32(-2.7777778450e-03) // 0xbb360b61
const powf_p3 = f32(6.6137559770e-05) // 0x388ab355
const powf_p4 = f32(-1.6533901999e-06) // 0xb5ddea0e
const powf_p5 = f32(4.1381369442e-08) // 0x3331bb4c
const powf_lg2 = f32(6.9314718246e-01) // 0x3f317218
const powf_lg2_h = f32(6.93145752e-01) // 0x3f317200
const powf_lg2_l = f32(1.42860654e-06) // 0x35bfbe8c
const powf_ovt = f32(4.2995665694e-08) // -(128-log2(ovfl+.5ulp))
const powf_cp = f32(9.6179670095e-01) // 0x3f76384f =2/(3ln2)
const powf_cp_h = f32(9.6191406250e-01) // 0x3f764000 =12b cp
const powf_cp_l = f32(-1.1736857402e-04) // 0xb8f623c6 =tail of cp_h
const powf_ivln2 = f32(1.4426950216e+00)
const powf_ivln2_h = f32(1.4426879883e+00)
const powf_ivln2_l = f32(7.0526075433e-06)

// powf returns x raised to the power y. Origin: FreeBSD
// /usr/src/lib/msun/src/e_powf.c (see pow for the method and special cases).
pub fn powf(x f32, y f32) f32 {
	mut z := f32(0)
	mut p_h := f32(0)
	mut p_l := f32(0)
	mut t1 := f32(0)
	mut t2 := f32(0)
	mut r := f32(0)
	mut sn := f32(0)
	mut t := f32(0)
	mut u := f32(0)
	mut v := f32(0)
	mut w := f32(0)
	mut j := i32(0)
	mut k := i32(0)
	mut yisint := i32(0)
	mut n := i32(0)
	mut is_ := i32(0)

	hx := i32(f32_to_bits(x))
	hy := i32(f32_to_bits(y))

	mut ix := hx & 0x7fff_ffff
	iy := hy & 0x7fff_ffff

	// x**0 = 1, even if x is NaN
	if iy == 0 {
		return 1.0
	}

	// 1**y = 1, even if y is NaN
	if hx == 0x3f80_0000 {
		return 1.0
	}

	// NaN if either arg is NaN
	if ix > 0x7f80_0000 || iy > 0x7f80_0000 {
		return x + y
	}

	// determine if y is an odd int when x < 0
	// yisint = 0       ... y is not an integer
	// yisint = 1       ... y is an odd int
	// yisint = 2       ... y is an even int
	yisint = 0
	if hx < 0 {
		if iy >= 0x4b80_0000 {
			yisint = 2 // even integer y
		} else if iy >= 0x3f80_0000 {
			k = (iy >> 23) - 0x7f // exponent
			j = iy >> (23 - k)
			if i32(u32(j) << u32(23 - k)) == iy {
				yisint = 2 - (j & 1)
			}
		}
	}

	// special value of y
	if iy == 0x7f80_0000 {
		// y is +-inf
		if ix == 0x3f80_0000 {
			// (-1)**+-inf is 1
			return 1.0
		} else if ix > 0x3f80_0000 {
			// (|x|>1)**+-inf = inf,0
			return if hy >= 0 { y } else { f32(0.0) }
		} else {
			// (|x|<1)**+-inf = 0,inf
			return if hy >= 0 { f32(0.0) } else { -y }
		}
	}
	if iy == 0x3f80_0000 {
		// y is +-1
		return if hy >= 0 { x } else { 1.0 / x }
	}

	if hy == 0x4000_0000 {
		// y is 2
		return x * x
	}

	if hy == 0x3f00_0000 && hx >= 0 {
		// y is 0.5 and x >= +0
		return sqrtf(x)
	}

	mut ax := fabsf(x)
	// special value of x
	if ix == 0x7f80_0000 || ix == 0 || ix == 0x3f80_0000 {
		// x is +-0,+-inf,+-1
		z = ax
		if hy < 0 {
			// z = (1/|x|)
			z = 1.0 / z
		}

		if hx < 0 {
			if ((ix - 0x3f80_0000) | yisint) == 0 {
				z = (z - z) / (z - z) // (-1)**non-int is NaN
			} else if yisint == 1 {
				z = -z // (x<0)**odd = -(|x|**odd)
			}
		}
		return z
	}

	sn = 1.0 // sign of result
	if hx < 0 {
		if yisint == 0 {
			// (x<0)**(non-int) is NaN
			return (x - x) / (x - x)
		}

		if yisint == 1 {
			// (x<0)**(odd int)
			sn = -1.0
		}
	}

	// |y| is HUGE
	if iy > 0x4d00_0000 {
		// if |y| > 2**27
		// over/underflow if x is not close to one
		if ix < 0x3f7f_fff8 {
			return if hy < 0 { sn * powf_huge * powf_huge } else { sn * powf_tiny * powf_tiny }
		}

		if ix > 0x3f80_0007 {
			return if hy > 0 { sn * powf_huge * powf_huge } else { sn * powf_tiny * powf_tiny }
		}

		// now |1-x| is TINY <= 2**-20, suffice to compute
		// log(x) by x-x^2/2+x^3/3-x^4/4
		t = ax - 1 // t has 20 trailing zeros
		w = (t * t) * (f32(0.5) - t * (f32(0.333333333333) - t * f32(0.25)))
		u = powf_ivln2_h * t // IVLN2_H has 16 sig. bits
		v = t * powf_ivln2_l - w * powf_ivln2
		t1 = u + v
		is_ = i32(f32_to_bits(t1))
		t1 = f32_from_bits(u32(is_) & 0xffff_f000)
		t2 = v - (t1 - u)
	} else {
		n = 0
		// take care subnormal number
		if ix < 0x0080_0000 {
			ax *= powf_two24
			n -= 24
			ix = i32(f32_to_bits(ax))
		}
		n += (ix >> 23) - 0x7f
		j = ix & 0x007f_ffff
		// determine interval
		ix = j | 0x3f80_0000 // normalize ix
		if j <= 0x1c_c471 {
			// |x|<sqrt(3/2)
			k = 0
		} else if j < 0x5d_b3d7 {
			// |x|<sqrt(3)
			k = 1
		} else {
			k = 0
			n += 1
			ix -= 0x0080_0000
		}
		ax = f32_from_bits(u32(ix))

		// compute s = s_h+s_l = (x-1)/(x+1) or (x-1.5)/(x+1.5)
		u = ax - powf_bp[k] // bp[0]=1.0, bp[1]=1.5
		v = 1.0 / (ax + powf_bp[k])
		s := u * v
		mut s_h := s
		is_ = i32(f32_to_bits(s_h))
		s_h = f32_from_bits(u32(is_) & 0xffff_f000)
		// t_h=ax+bp[k] High
		is_ = i32(((u32(ix) >> 1) & 0xffff_f000) | 0x2000_0000)
		mut t_h := f32_from_bits(u32(is_) + 0x0040_0000 + (u32(k) << 21))
		mut t_l := ax - (t_h - powf_bp[k])
		s_l := v * ((u - s_h * t_h) - s_h * t_l)
		// compute log(ax)
		mut s2 := s * s
		r = s2 * s2 * (powf_l1 + s2 * (powf_l2 + s2 * (powf_l3 + s2 * (powf_l4 + s2 * (powf_l5 +
			s2 * powf_l6)))))
		r += s_l * (s_h + s)
		s2 = s_h * s_h
		t_h = 3.0 + s2 + r
		is_ = i32(f32_to_bits(t_h))
		t_h = f32_from_bits(u32(is_) & 0xffff_f000)
		t_l = r - ((t_h - 3.0) - s2)
		// u+v = s*(1+...)
		u = s_h * t_h
		v = s_l * t_h + t_l * s
		// 2/(3log2)*(s+...)
		p_h = u + v
		is_ = i32(f32_to_bits(p_h))
		p_h = f32_from_bits(u32(is_) & 0xffff_f000)
		p_l = v - (p_h - u)
		z_h := powf_cp_h * p_h // cp_h+cp_l = 2/(3*log2)
		z_l := powf_cp_l * p_h + p_l * powf_cp + powf_dp_l[k]
		// log2(ax) = (s+..)*2/(3*log2) = n + dp_h + z_h + z_l
		t = f32(n)
		t1 = ((z_h + z_l) + powf_dp_h[k]) + t
		is_ = i32(f32_to_bits(t1))
		t1 = f32_from_bits(u32(is_) & 0xffff_f000)
		t2 = z_l - (((t1 - t) - powf_dp_h[k]) - z_h)
	}

	// split up y into y1+y2 and compute (y1+y2)*(t1+t2)
	is_ = i32(f32_to_bits(y))
	y1 := f32_from_bits(u32(is_) & 0xffff_f000)
	p_l = (y - y1) * t1 + y * t2
	p_h = y1 * t1
	z = p_l + p_h
	j = i32(f32_to_bits(z))
	if j > 0x4300_0000 {
		// if z > 128
		return sn * powf_huge * powf_huge // overflow
	} else if j == 0x4300_0000 {
		// if z == 128
		if p_l + powf_ovt > z - p_h {
			return sn * powf_huge * powf_huge // overflow
		}
	} else if (j & 0x7fff_ffff) > 0x4316_0000 {
		// z < -150
		// FIXME: check should be  (uint32_t)j > 0xc3160000
		return sn * powf_tiny * powf_tiny // underflow
	} else if u32(j) == 0xc316_0000 && p_l <= z - p_h {
		// z == -150
		return sn * powf_tiny * powf_tiny // underflow
	}

	// compute 2**(p_h+p_l)
	i := j & 0x7fff_ffff
	k = (i >> 23) - 0x7f
	n = 0
	if i > 0x3f00_0000 {
		// if |z| > 0.5, set n = [z+0.5]
		n = j + (i32(0x0080_0000) >> (k + 1))
		k = ((n & 0x7fff_ffff) >> 23) - 0x7f // new k for n
		t = f32_from_bits(u32(n) & ~(u32(0x007f_ffff) >> u32(k)))
		n = ((n & 0x007f_ffff) | 0x0080_0000) >> (23 - k)
		if j < 0 {
			n = -n
		}
		p_h -= t
	}
	t = p_l + p_h
	is_ = i32(f32_to_bits(t))
	t = f32_from_bits(u32(is_) & 0xffff_8000)
	u = t * powf_lg2_h
	v = (p_l - (t - p_h)) * powf_lg2 + t * powf_lg2_l
	z = u + v
	w = v - (z - u)
	t = z * z
	t1 = z - t * (powf_p1 + t * (powf_p2 + t * (powf_p3 + t * (powf_p4 + t * powf_p5))))
	r = (z * t1) / (t1 - 2.0) - (w + z * w)
	z = 1.0 - (r - z)
	j = i32(f32_to_bits(z))
	j += i32(u32(n) << 23) // n << 23 without C's signed-shift UB
	if (j >> 23) <= 0 {
		// subnormal output
		z = scalbnf(z, int(n))
	} else {
		z = f32_from_bits(u32(j))
	}
	return sn * z
}

// pow constants.
const pow_bp = [1.0, 1.5]!
const pow_dp_h = [0.0, 5.84962487220764160156e-01]! // 0x3fe2b803_40000000
const pow_dp_l = [0.0, 1.35003920212974897128e-08]! // 0x3E4CFDEB, 0x43CFD006
const pow_two53 = 9007199254740992.0 // 0x43400000_00000000
const pow_huge = 1.0e300
const pow_tiny = 1.0e-300

// poly coefs for (3/2)*(log(x)-2s-2/3*s**3:
const pow_l1 = 5.99999999999994648725e-01 // 0x3fe33333_33333303
const pow_l2 = 4.28571428578550184252e-01 // 0x3fdb6db6_db6fabff
const pow_l3 = 3.33333329818377432918e-01 // 0x3fd55555_518f264d
const pow_l4 = 2.72728123808534006489e-01 // 0x3fd17460_a91d4101
const pow_l5 = 2.30660745775561754067e-01 // 0x3fcd864a_93c9db65
const pow_l6 = 2.06975017800338417784e-01 // 0x3fca7e28_4a454eef
const pow_p1 = 1.66666666666666019037e-01 // 0x3fc55555_5555553e
const pow_p2 = -2.77777777770155933842e-03 // 0xbf66c16c_16bebd93
const pow_p3 = 6.61375632143793436117e-05 // 0x3f11566a_af25de2c
const pow_p4 = -1.65339022054652515390e-06 // 0xbebbbd41_c5d26bf1
const pow_p5 = 4.13813679705723846039e-08 // 0x3e663769_72bea4d0
const pow_lg2 = 6.93147180559945286227e-01 // 0x3fe62e42_fefa39ef
const pow_lg2_h = 6.93147182464599609375e-01 // 0x3fe62e43_00000000
const pow_lg2_l = -1.90465429995776804525e-09 // 0xbe205c61_0ca86c39
const pow_ovt = 8.0085662595372944372e-017 // -(1024-log2(ovfl+.5ulp))
const pow_cp = 9.61796693925975554329e-01 // 0x3feec709_dc3a03fd =2/(3ln2)
const pow_cp_h = 9.61796700954437255859e-01 // 0x3feec709_e0000000 =(float)cp
const pow_cp_l = -7.02846165095275826516e-09 // 0xbe3e2fe0_145b01f5 =tail of cp_h
const pow_ivln2 = 1.44269504088896338700e+00 // 0x3ff71547_652b82fe =1/ln2
const pow_ivln2_h = 1.44269502162933349609e+00 // 0x3ff71547_60000000 =24b 1/ln2
const pow_ivln2_l = 1.92596299112661746887e-08 // 0x3e54ae0b_f85ddf44 =1/ln2 tail

// pow returns x raised to the power y. Origin: FreeBSD
// /usr/src/lib/msun/src/e_pow.c.
//
// Method: let x = 2^n * (1+f).
// 1. Compute log2(x) in two pieces, log2(x) = w1 + w2, where w1 has
//    53-24 = 29 bit trailing zeros.
// 2. Compute y*log2(x) = n+y' by simulating multi-precision arithmetic,
//    where |y'|<=0.5.
// 3. Return x**y = 2**n*exp(y'*log2).
//
// Special cases:
// 1.  (anything) ** 0  is 1
// 2.  1 ** (anything)  is 1
// 3.  (anything except 1) ** NAN is NAN
// 4.  NAN ** (anything except 0) is NAN
// 5.  +-(|x| > 1) **  +INF is +INF
// 6.  +-(|x| > 1) **  -INF is +0
// 7.  +-(|x| < 1) **  +INF is +0
// 8.  +-(|x| < 1) **  -INF is +INF
// 9.  -1          ** +-INF is 1
// 10. +0 ** (+anything except 0, NAN)               is +0
// 11. -0 ** (+anything except 0, NAN, odd integer)  is +0
// 12. +0 ** (-anything except 0, NAN)               is +INF, raise divbyzero
// 13. -0 ** (-anything except 0, NAN, odd integer)  is +INF, raise divbyzero
// 14. -0 ** (+odd integer) is -0
// 15. -0 ** (-odd integer) is -INF, raise divbyzero
// 16. +INF ** (+anything except 0,NAN) is +INF
// 17. +INF ** (-anything except 0,NAN) is +0
// 18. -INF ** (+odd integer) is -INF
// 19. -INF ** (anything) = -0 ** (-anything), (anything except odd integer)
// 20. (anything) ** 1 is (anything)
// 21. (anything) ** -1 is 1/(anything)
// 22. (-anything) ** (integer) is (-1)**(integer)*(+anything**integer)
// 23. (-anything except 0 and inf) ** (non-integer) is NAN
//
// Accuracy: pow(x,y) returns x**y nearly rounded. In particular
// pow(integer,integer) always returns the correct integer provided it is
// representable.
pub fn pow(x f64, y f64) f64 {
	mut t1 := 0.0
	mut t2 := 0.0

	hx := i32(f64_to_bits(x) >> 32)
	lx := u32(f64_to_bits(x))
	hy := i32(f64_to_bits(y) >> 32)
	ly := u32(f64_to_bits(y))

	mut ix := hx & 0x7fff_ffff
	iy := hy & 0x7fff_ffff

	// x**0 = 1, even if x is NaN
	if (u32(iy) | ly) == 0 {
		return 1.0
	}

	// 1**y = 1, even if y is NaN
	if hx == 0x3ff0_0000 && lx == 0 {
		return 1.0
	}

	// NaN if either arg is NaN
	if ix > 0x7ff0_0000 || (ix == 0x7ff0_0000 && lx != 0) || iy > 0x7ff0_0000
		|| (iy == 0x7ff0_0000 && ly != 0) {
		return x + y
	}

	// determine if y is an odd int when x < 0
	// yisint = 0       ... y is not an integer
	// yisint = 1       ... y is an odd int
	// yisint = 2       ... y is an even int
	mut yisint := i32(0)
	mut k := i32(0)
	mut j := i32(0)
	if hx < 0 {
		if iy >= 0x4340_0000 {
			yisint = 2 // even integer y
		} else if iy >= 0x3ff0_0000 {
			k = (iy >> 20) - 0x3ff // exponent

			if k > 20 {
				j = i32(ly >> u32(52 - k))

				// j << (52 - k) wraps in Rust; shift as u32 to avoid C's UB.
				if i32(u32(j) << u32(52 - k)) == i32(ly) {
					yisint = 2 - (j & 1)
				}
			} else if ly == 0 {
				j = iy >> (20 - k)

				if i32(u32(j) << u32(20 - k)) == iy {
					yisint = 2 - (j & 1)
				}
			}
		}
	}

	if ly == 0 {
		// special value of y
		if iy == 0x7ff0_0000 {
			// y is +-inf
			return if ((ix - 0x3ff0_0000) | i32(lx)) == 0 {
				// (-1)**+-inf is 1
				1.0
			} else if ix >= 0x3ff0_0000 {
				// (|x|>1)**+-inf = inf,0
				if hy >= 0 { y } else { 0.0 }
			} else {
				// (|x|<1)**+-inf = 0,inf
				if hy >= 0 { 0.0 } else { -y }
			}
		}

		if iy == 0x3ff0_0000 {
			// y is +-1
			return if hy >= 0 { x } else { 1.0 / x }
		}

		if hy == 0x4000_0000 {
			// y is 2
			return x * x
		}

		if hy == 0x3fe0_0000 {
			// y is 0.5
			if hx >= 0 {
				// x >= +0
				return sqrt(x)
			}
		}
	}

	mut ax := fabs(x)
	if lx == 0 {
		// special value of x
		if ix == 0x7ff0_0000 || ix == 0 || ix == 0x3ff0_0000 {
			// x is +-0,+-inf,+-1
			mut z := ax

			if hy < 0 {
				// z = (1/|x|)
				z = 1.0 / z
			}

			if hx < 0 {
				if ((ix - 0x3ff0_0000) | yisint) == 0 {
					z = (z - z) / (z - z) // (-1)**non-int is NaN
				} else if yisint == 1 {
					z = -z // (x<0)**odd = -(|x|**odd)
				}
			}

			return z
		}
	}

	mut s := 1.0 // sign of result
	if hx < 0 {
		if yisint == 0 {
			// (x<0)**(non-int) is NaN
			return (x - x) / (x - x)
		}

		if yisint == 1 {
			// (x<0)**(odd int)
			s = -1.0
		}
	}

	// |y| is HUGE
	if iy > 0x41e0_0000 {
		// if |y| > 2**31
		if iy > 0x43f0_0000 {
			// if |y| > 2**64, must o/uflow
			if ix <= 0x3fef_ffff {
				return if hy < 0 { pow_huge * pow_huge } else { pow_tiny * pow_tiny }
			}

			if ix >= 0x3ff0_0000 {
				return if hy > 0 { pow_huge * pow_huge } else { pow_tiny * pow_tiny }
			}
		}

		// over/underflow if x is not close to one
		if ix < 0x3fef_ffff {
			return if hy < 0 { s * pow_huge * pow_huge } else { s * pow_tiny * pow_tiny }
		}
		if ix > 0x3ff0_0000 {
			return if hy > 0 { s * pow_huge * pow_huge } else { s * pow_tiny * pow_tiny }
		}

		// now |1-x| is TINY <= 2**-20, suffice to compute
		// log(x) by x-x^2/2+x^3/3-x^4/4
		t := ax - 1.0 // t has 20 trailing zeros
		w := (t * t) * (0.5 - t * (0.3333333333333333333333 - t * 0.25))
		u := pow_ivln2_h * t // ivln2_h has 21 sig. bits
		v := t * pow_ivln2_l - w * pow_ivln2
		t1 = with_set_low_word(u + v, 0)
		t2 = v - (t1 - u)
	} else {
		mut n := i32(0)

		if ix < 0x0010_0000 {
			// take care subnormal number
			ax *= pow_two53
			n -= 53
			ix = i32(get_high_word(ax))
		}

		n += (ix >> 20) - 0x3ff
		j = ix & 0x000f_ffff

		// determine interval
		mut kk := i32(0)
		ix = j | 0x3ff0_0000 // normalize ix
		if j <= 0x3_988e {
			// |x|<sqrt(3/2)
			kk = 0
		} else if j < 0xb_b67a {
			// |x|<sqrt(3)
			kk = 1
		} else {
			kk = 0
			n += 1
			ix -= 0x0010_0000
		}
		ax = with_set_high_word(ax, u32(ix))

		// compute ss = s_h+s_l = (x-1)/(x+1) or (x-1.5)/(x+1.5)
		u := ax - pow_bp[kk] // bp[0]=1.0, bp[1]=1.5
		v := 1.0 / (ax + pow_bp[kk])
		ss := u * v
		s_h := with_set_low_word(ss, 0)

		// t_h=ax+bp[k] High
		t_h := with_set_high_word(0.0, ((u32(ix) >> 1) | 0x2000_0000) + 0x0008_0000 +
			(u32(kk) << 18))
		t_l := ax - (t_h - pow_bp[kk])
		s_l := v * ((u - s_h * t_h) - s_h * t_l)

		// compute log(ax)
		s2 := ss * ss
		mut r := s2 * s2 * (pow_l1 + s2 * (pow_l2 + s2 * (pow_l3 + s2 * (pow_l4 + s2 * (pow_l5 +
			s2 * pow_l6)))))
		r += s_l * (s_h + ss)
		s2b := s_h * s_h
		t_h2 := with_set_low_word(3.0 + s2b + r, 0)
		t_l2 := r - ((t_h2 - 3.0) - s2b)

		// u+v = ss*(1+...)
		u2 := s_h * t_h2
		v2 := s_l * t_h2 + t_l2 * ss

		// 2/(3log2)*(ss+...)
		p_h := with_set_low_word(u2 + v2, 0)
		p_l := v2 - (p_h - u2)
		z_h := pow_cp_h * p_h // cp_h+cp_l = 2/(3*log2)
		z_l := pow_cp_l * p_h + p_l * pow_cp + pow_dp_l[kk]

		// log2(ax) = (ss+..)*2/(3*log2) = n + dp_h + z_h + z_l
		t := f64(n)
		t1 = with_set_low_word(((z_h + z_l) + pow_dp_h[kk]) + t, 0)
		t2 = z_l - (((t1 - t) - pow_dp_h[kk]) - z_h)
	}

	// split up y into y1+y2 and compute (y1+y2)*(t1+t2)
	y1 := with_set_low_word(y, 0)
	p_l := (y - y1) * t1 + y * t2
	mut p_h := y1 * t1
	z0 := p_l + p_h
	j = i32(f64_to_bits(z0) >> 32)
	i0 := i32(f64_to_bits(z0))

	if j >= 0x4090_0000 {
		// z >= 1024
		if ((j - 0x4090_0000) | i0) != 0 {
			// if z > 1024
			return s * pow_huge * pow_huge // overflow
		}

		if p_l + pow_ovt > z0 - p_h {
			return s * pow_huge * pow_huge // overflow
		}
	} else if (j & 0x7fff_ffff) >= 0x4090_cc00 {
		// z <= -1075
		// FIXME: instead of abs(j) use unsigned j

		if ((u32(j) - 0xc090_cc00) | u32(i0)) != 0 {
			// z < -1075
			return s * pow_tiny * pow_tiny // underflow
		}

		if p_l <= z0 - p_h {
			return s * pow_tiny * pow_tiny // underflow
		}
	}

	// compute 2**(p_h+p_l)
	i := j & 0x7fff_ffff
	k = (i >> 20) - 0x3ff
	mut n := i32(0)

	if i > 0x3fe0_0000 {
		// if |z| > 0.5, set n = [z+0.5]
		n = j + (i32(0x0010_0000) >> (k + 1))
		k = ((n & 0x7fff_ffff) >> 20) - 0x3ff // new k for n
		t := with_set_high_word(0.0, u32(n & ~(i32(0x000f_ffff) >> k)))
		n = ((n & 0x000f_ffff) | 0x0010_0000) >> (20 - k)
		if j < 0 {
			n = -n
		}
		p_h -= t
	}

	t := with_set_low_word(p_l + p_h, 0)
	u := t * pow_lg2_h
	v := (p_l - (t - p_h)) * pow_lg2 + t * pow_lg2_l
	mut z := u + v
	w := v - (z - u)
	tt := z * z
	tt1 := z - tt * (pow_p1 + tt * (pow_p2 + tt * (pow_p3 + tt * (pow_p4 + tt * pow_p5))))
	r := (z * tt1) / (tt1 - 2.0) - (w + z * w)
	z = 1.0 - (r - z)
	j = i32(get_high_word(z))
	j += i32(u32(n) << 20) // n << 20 without C's signed-shift UB

	if (j >> 20) <= 0 {
		// subnormal output
		z = scalbn(z, int(n))
	} else {
		z = with_set_high_word(z, u32(j))
	}

	return s * z
}
