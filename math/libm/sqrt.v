// Correctly rounded square root. Origin: musl src/math/sqrt.c, through the
// `libm` crate's generic port (generic/sqrt.rs): a 7-bit reciprocal
// square-root table refined by Goldschmidt iterations in fixed point, then
// a final rounding correction. `sqrtf` / `sqrt` in asm.v use the hardware
// instruction where enabled, which gives the same bits (asm_test.v).
module libm

const rsqrt_tab = [u16(0xb451), 0xb2f0, 0xb196, 0xb044, 0xaef9, 0xadb6, 0xac79, 0xab43, 0xaa14,
	0xa8eb, 0xa7c8, 0xa6aa, 0xa592, 0xa480, 0xa373, 0xa26b, 0xa168, 0xa06a, 0x9f70, 0x9e7b, 0x9d8a,
	0x9c9d, 0x9bb5, 0x9ad1, 0x99f0, 0x9913, 0x983a, 0x9765, 0x9693, 0x95c4, 0x94f8, 0x9430, 0x936b,
	0x92a9, 0x91ea, 0x912e, 0x9075, 0x8fbe, 0x8f0a, 0x8e59, 0x8daa, 0x8cfe, 0x8c54, 0x8bac, 0x8b07,
	0x8a64, 0x89c4, 0x8925, 0x8889, 0x87ee, 0x8756, 0x86c0, 0x862b, 0x8599, 0x8508, 0x8479, 0x83ec,
	0x8361, 0x82d8, 0x8250, 0x81c9, 0x8145, 0x80c2, 0x8040, 0xff02, 0xfd0e, 0xfb25, 0xf947, 0xf773,
	0xf5aa, 0xf3ea, 0xf234, 0xf087, 0xeee3, 0xed47, 0xebb3, 0xea27, 0xe8a3, 0xe727, 0xe5b2, 0xe443,
	0xe2dc, 0xe17a, 0xe020, 0xdecb, 0xdd7d, 0xdc34, 0xdaf1, 0xd9b3, 0xd87b, 0xd748, 0xd61a, 0xd4f1,
	0xd3cd, 0xd2ad, 0xd192, 0xd07b, 0xcf69, 0xce5b, 0xcd51, 0xcc4a, 0xcb48, 0xca4a, 0xc94f, 0xc858,
	0xc764, 0xc674, 0xc587, 0xc49d, 0xc3b7, 0xc2d4, 0xc1f4, 0xc116, 0xc03c, 0xbf65, 0xbe90, 0xbdbe,
	0xbcef, 0xbc23, 0xbb59, 0xba91, 0xb9cc, 0xb90a, 0xb84a, 0xb78c, 0xb6d0, 0xb617, 0xb560]!

// wmulh32 returns the high 32 bits of a * b.
@[inline]
fn wmulh32(a u32, b u32) u32 {
	return u32((u64(a) * u64(b)) >> 32)
}

// goldschmidt32 refines r ≈ 1/sqrt(m) and s ≈ sqrt(m) (fixed point).
fn goldschmidt32(r_u0_ u32, s_u2_ u32, count u32, final_set bool) (u32, u32) {
	mut r_u0 := r_u0_
	mut s_u2 := s_u2_
	three_u2 := u32(3) << 30
	mut u_u0 := r_u0
	for i in u32(0) .. count {
		s_u2 = wmulh32(s_u2, u_u0)
		if i > 0 && (!final_set || i + 1 < count) {
			s_u2 <<= 1
		}
		d_u2 := wmulh32(s_u2, r_u0)
		u_u0 = three_u2 - d_u2
		r_u0 = wmulh32(r_u0, u_u0) << 1
	}
	return r_u0, s_u2
}

fn goldschmidt64(r_u0_ u64, s_u2_ u64, count u32, final_set bool) (u64, u64) {
	mut r_u0 := r_u0_
	mut s_u2 := s_u2_
	three_u2 := u64(3) << 62
	mut u_u0 := r_u0
	for i in u32(0) .. count {
		s_u2 = mul_hi(s_u2, u_u0)
		if i > 0 && (!final_set || i + 1 < count) {
			s_u2 <<= 1
		}
		d_u2 := mul_hi(s_u2, r_u0)
		u_u0 = three_u2 - d_u2
		r_u0 = mul_hi(r_u0, u_u0) << 1
	}
	return r_u0, s_u2
}

// soft_sqrtf is the pure-V `sqrtf`: the correctly rounded square root of x.
// `sqrtf` (asm.v) uses the hardware instruction where T5a enables it.
pub fn soft_sqrtf(x f32) f32 {
	mut ix := f32_to_bits(x)
	exp_lsb := u32(1) << 23
	if ix - exp_lsb >= f32_exp_mask - exp_lsb {
		if ix << 1 == 0 {
			return x
		}
		if ix == f32_exp_mask {
			return x
		}
		if ix > f32_exp_mask {
			return nan_f32
		}
		// Subnormal: scale by 2^23 and take it back out of the exponent.
		scaled := x * f32_from_bits(u32(23 + 127) << 23)
		ix = f32_to_bits(scaled) - (u32(23) << 23)
	}
	even := ix & (u32(1) << 23) != 0
	mut e := ix >> 1
	e += (f32_exp_mask ^ (f32_sign_mask >> 1)) >> 1
	e &= f32_exp_mask
	m1 := (ix << 8) | f32_sign_mask
	m0 := (ix << 7) & ~f32_sign_mask
	m_u2 := if even { m0 } else { m1 }
	i := int(ix >> (23 - 6)) & 0x7f
	r_u0 := u32(rsqrt_tab[i]) << 16
	_, s_u2 := goldschmidt32(r_u0, m_u2, 3, true)
	mut m := s_u2 >> 6
	d0 := (m_u2 << 16) - m * m
	d1 := m - d0
	m += d1 >> 31
	m &= f32_sig_mask
	m |= e
	mut y := f32_from_bits(m)
	d2 := d1 + m + 1
	mut tiny := if d2 == 0 { u32(0) } else { f32_implicit_bit }
	tiny |= (d1 ^ d2) & f32_sign_mask
	y = y + f32_from_bits(tiny)
	return y
}

// soft_sqrt is the pure-V `sqrt`: the correctly rounded square root of x.
// `sqrt` (asm.v) uses the hardware instruction where T5a enables it.
pub fn soft_sqrt(x f64) f64 {
	mut ix := f64_to_bits(x)
	mut top := u32(ix >> 52)
	if top - 1 >= 0x7ff - 1 {
		if ix << 1 == 0 {
			return x
		}
		if ix == f64_exp_mask {
			return x
		}
		if ix > f64_exp_mask {
			return nan_f64
		}
		scaled := x * f64_from_bits(u64(52 + 1023) << 52)
		ix = f64_to_bits(scaled)
		top = u32((ix >> 52) & 0x7ff) - 52
	}
	mut e := top
	mut m_u2 := (ix | f64_implicit_bit) << 11
	if e & 1 != 0 {
		m_u2 >>= 1
	}
	e = (e + (0x7ff >> 1)) >> 1
	i := int(ix >> (52 - 6)) & 0x7f
	r1_u0 := u32(rsqrt_tab[i]) << 16
	r2_u0, _ := goldschmidt32(r1_u0, u32(m_u2 >> 32), 2, false)
	r_u0 := u64(r2_u0) << 32
	_, s_u2 := goldschmidt64(r_u0, m_u2, 2, true)
	mut m := s_u2 >> 9
	d0 := (m_u2 << 42) - m * m
	d1 := m - d0
	m += d1 >> 63
	m &= f64_sig_mask
	m |= u64(e) << 52
	mut y := f64_from_bits(m)
	d2 := d1 + m + 1
	mut tiny := if d2 == 0 { u64(0) } else { f64_implicit_bit }
	tiny |= (d1 ^ d2) & f64_sign_mask
	y = y + f64_from_bits(tiny)
	return y
}
