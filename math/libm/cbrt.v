// Cube root.
//
// cbrtf: origin FreeBSD /usr/src/lib/msun/src/s_cbrtf.c, through musl and
// the `libm` crate (cbrtf.rs).
// Conversion to float by Ian Lance Taylor, Cygnus Support, ian@cygnus.com.
// Debugged and optimized by Bruce D. Evans.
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
// cbrt: origin core-math/src/binary64/cbrt/cbrt.c, Copyright (c) 2021-2022
// Alexei Sibidanov (MIT), ported to Rust in 2025 by Trevor Gross (cbrt.rs).
// Correctly rounded. Only the round-to-nearest path is ported: Volery never
// changes the rounding mode, and the crate's `cbrt` always passes
// `Round::Nearest`, so its directed-rounding table is unreachable.
module libm

const cbrtf_b1 = u32(709958130) // B1 = (127-127.0/3-0.03306235651)*2**23
const cbrtf_b2 = u32(642849266) // B2 = (127-127.0/3-24/3-0.03306235651)*2**23

// cbrtf returns the cube root of x.
pub fn cbrtf(x f32) f32 {
	x1p24 := f32_from_bits(0x4b80_0000) // 0x1p24
	mut ui := f32_to_bits(x)
	mut hx := ui & 0x7fff_ffff
	if hx >= 0x7f80_0000 {
		// cbrt(NaN,INF) is itself
		return x + x
	}
	// rough cbrt to 5 bits
	if hx < 0x0080_0000 {
		// zero or subnormal?
		if hx == 0 {
			return x // cbrt(+-0) is itself
		}
		ui = f32_to_bits(x * x1p24)
		hx = ui & 0x7fff_ffff
		hx = hx / 3 + cbrtf_b2
	} else {
		hx = hx / 3 + cbrtf_b1
	}
	ui &= 0x8000_0000
	ui |= hx
	// First step Newton iteration (solving t*t-x/t == 0) to 16 bits. In
	// double precision so that its terms can be arranged for efficiency
	// without causing overflow or underflow.
	mut t := f64(f32_from_bits(ui))
	mut r := t * t * t
	t = t * (f64(x) + f64(x) + r) / (f64(x) + r + r)
	// Second step Newton iteration to 47 bits. In double precision for
	// efficiency and accuracy.
	r = t * t * t
	t = t * (f64(x) + f64(x) + r) / (f64(x) + r + r)
	// rounding to 24 bits is perfect in round-to-nearest mode
	return f32(t)
}

const cbrt_escale = [
	1.0,
	f64_from_bits(0x3ff4_28a2_f98d_728b), // 0x1.428a2f98d728bp+0 = 2^(1/3)
	f64_from_bits(0x3ff9_65fe_a53d_6e3d), // 0x1.965fea53d6e3dp+0 = 2^(2/3)
]!
// the polynomial c0+c1*x+c2*x^2+c3*x^3 approximates x^(1/3) on [1,2]
// with maximal error < 9.2e-5 (attained at x=2)
const cbrt_c = [
	f64_from_bits(0x3fe1_b0ba_bccf_ef9c), // 0x1.1b0babccfef9cp-1
	f64_from_bits(0x3fe2_c9a3_e94d_1da5), // 0x1.2c9a3e94d1da5p-1
	f64_from_bits(0xbfc4_dc30_b1a1_ddba), // -0x1.4dc30b1a1ddbap-3
	f64_from_bits(0x3f97_a8d3_e4ec_9b07), // 0x1.7a8d3e4ec9b07p-6
]!
const cbrt_rsc = [1.0, -1.0, 0.5, -0.5, 0.25, -0.25]!

// cbrt returns the correctly rounded cube root of x.
pub fn cbrt(x f64) f64 {
	u0 := f64_from_bits(0x3fd5_5555_5555_5555) // 0x1.5555555555555p-2
	u1 := f64_from_bits(0x3fcc_71c7_1c71_c71c) // 0x1.c71c71c71c71cp-3
	// off[round] for round = Nearest
	off := f64_from_bits(0x3ca0_0000_0000_0000) // 0x1p-53
	hx := f64_to_bits(x)
	mut mant := hx & f64_sig_mask
	sign := hx >> 63
	mut e := u32(hx >> 52) & 0x7ff
	if ((e + 1) & 0x7ff) < 2 {
		ix := hx & ~f64_sign_mask
		// 0, inf, nan: we return x + x instead of simply x, so that for x a
		// signaling NaN, it correctly triggers the invalid exception.
		if e == 0x7ff || ix == 0 {
			return x + x
		}
		nz := u32(clz64(ix)) - 11 // subnormal
		mant <<= nz
		mant &= f64_sig_mask
		e = e - (nz - 1)
	}
	e = e + 3072
	cvt1 := mant | (u64(0x3ff) << 52)
	mut cvt5 := cvt1
	et := e / 3
	it := e % 3
	// 2^(3k+it) <= x < 2^(3k+it+1), with 0 <= it <= 3
	cvt5 += u64(it) << 52
	cvt5 |= sign << 63
	zz := f64_from_bits(cvt5)
	// cbrt(x) = cbrt(zz)*2^(et-1365) where 1 <= zz < 8
	mut isc := f64_to_bits(cbrt_escale[it])
	isc |= sign << 63
	cvt2 := isc
	z := f64_from_bits(cvt1)
	// cbrt(zz) = cbrt(z)*isc, where isc encodes 1, 2^(1/3) or 2^(2/3),
	// and 1 <= z < 2
	r := 1.0 / z
	rr := r * cbrt_rsc[(int(it) << 1) | int(sign)]
	z2 := z * z
	c0 := cbrt_c[0] + z * cbrt_c[1]
	c2 := cbrt_c[2] + z * cbrt_c[3]
	mut y := c0 + z2 * c2
	mut y2 := y * y
	// y is an approximation of z^(1/3)
	mut h := y2 * (y * r) - 1.0
	// h determines the error between y and z^(1/3)
	y -= (h * y) * (u0 - u1 * h)
	// The correction y -= (h*y)*(u0 - u1*h) corresponds to a cubic variant
	// of Newton's method, with the function f(y) = 1-z/y^3.
	y *= f64_from_bits(cvt2)
	// Now y is an approximation of zz^(1/3), and rr an approximation of
	// 1/zz. We now perform another iteration of Newton-Raphson, this time
	// with a linear approximation only.
	y2 = y * y
	mut y2l := fma(y, y, -y2)
	// y2 + y2l = y^2 exactly
	mut y3 := y2 * y
	mut y3l := fma(y, y2, -y3) + y * y2l
	// y3 + y3l approximates y^3 with about 106 bits of accuracy
	h = ((y3 - zz) + y3l) * rr
	mut dy := h * (y * u0)
	// the approximation of zz^(1/3) is y - dy
	mut y1 := y - dy
	dy = (y - y1) - dy
	// the approximation of zz^(1/3) is now y1 + dy, where |dy| < 1/2 ulp(y)
	// (for rounding to nearest)
	mut ady := fabs(dy)
	// for rounding to nearest, ady0 is tiny when dy is near from 1/2 ulp(1),
	// or from 3/2 ulp(1).
	x1p_52 := f64_from_bits(0x3cb0_0000_0000_0000) // 0x1p-52
	mut ady0 := fabs(ady - off)
	mut ady1 := fabs(ady - (x1p_52 + off))
	x1p_75 := f64_from_bits(0x3b40_0000_0000_0000) // 0x1p-75
	if ady0 < x1p_75 || ady1 < x1p_75 {
		y2 = y1 * y1
		y2l = fma(y1, y1, -y2)
		y3 = y2 * y1
		y3l = fma(y1, y2, -y3) + y1 * y2l
		h = ((y3 - zz) + y3l) * rr
		dy = h * (y1 * u0)
		y = y1 - dy
		dy = (y1 - y) - dy
		y1 = y
		ady = fabs(dy)
		ady0 = fabs(ady - off)
		ady1 = fabs(ady - (x1p_52 + off))
		x1p_98 := f64_from_bits(0x39d0_0000_0000_0000) // 0x1p-98
		if ady0 < x1p_98 || ady1 < x1p_98 {
			azz := fabs(zz)
			// ~ 0x1.79d15d0e8d59b80000000000000ffc3dp+0
			if azz == f64_from_bits(0x4009_b782_23aa_307c) { // 0x1.9b78223aa307cp+1
				y1 = copysign(f64_from_bits(0x3ff7_9d15_d0e8_d59c), zz) // 0x1.79d15d0e8d59cp+0
			}
			// ~ 0x1.de87aa837820e80000000000001c0f08p+0
			if azz == f64_from_bits(0x401a_202b_fc89_ddff) { // 0x1.a202bfc89ddffp+2
				y1 = copysign(f64_from_bits(0x3ffd_e87a_a837_820f), zz) // 0x1.de87aa837820fp+0
			}
		}
	}
	mut cvt3 := f64_to_bits(y1)
	cvt3 = cvt3 + (u64(et - 342 - 1023) << 52)
	m0 := cvt3 << 30
	m1 := m0 >> 63
	if (m0 ^ m1) <= (u64(1) << 30) {
		mut cvt4 := f64_to_bits(y1)
		cvt4 = (cvt4 + (u64(164) << 15)) & 0xffff_ffff_ffff_0000
		x1p_60 := f64_from_bits(0x3c30_0000_0000_0000) // 0x1p-60
		if fabs((f64_from_bits(cvt4) - y1) - dy) < x1p_60 || fabs(zz) == 1.0 {
			cvt3 = (cvt3 + (u64(1) << 15)) & 0xffff_ffff_ffff_0000
		}
	}
	return f64_from_bits(cvt3)
}
