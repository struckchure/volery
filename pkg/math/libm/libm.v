// volery.pkg.math.libm: a pure-V port of musl's libm, through Rust's `libm`
// crate 0.2.16 (MIT; the crate Bevy's `libm` feature uses). Roadmap
// Principle 7: Volery calls no C maths. Results are identical on every
// platform and match Bevy built with `libm`. Function names follow C
// (`sinf` for f32, `sin` for f64). See README.md for provenance.
module libm

// Bit views of floats. Unions compile to register moves under -prod.
union F32Bits {
	f f32
	u u32
}

union F64Bits {
	f f64
	u u64
}

// f32_to_bits returns the IEEE 754 bits of x.
@[inline]
pub fn f32_to_bits(x f32) u32 {
	b := F32Bits{
		f: x
	}
	return unsafe { b.u }
}

// f32_from_bits builds an f32 from its IEEE 754 bits.
@[inline]
pub fn f32_from_bits(u u32) f32 {
	b := F32Bits{
		u: u
	}
	return unsafe { b.f }
}

// f64_to_bits returns the IEEE 754 bits of x.
@[inline]
pub fn f64_to_bits(x f64) u64 {
	b := F64Bits{
		f: x
	}
	return unsafe { b.u }
}

// f64_from_bits builds an f64 from its IEEE 754 bits.
@[inline]
pub fn f64_from_bits(u u64) f64 {
	b := F64Bits{
		u: u
	}
	return unsafe { b.f }
}

// U128 is an unsigned 128-bit integer as two halves; V has no u128.
pub struct U128 {
pub:
	hi u64
	lo u64
}

// mul_wide returns the full 128-bit product a * b.
pub fn mul_wide(a u64, b u64) U128 {
	a_lo := a & 0xffff_ffff
	a_hi := a >> 32
	b_lo := b & 0xffff_ffff
	b_hi := b >> 32
	p0 := a_lo * b_lo
	p1 := a_lo * b_hi
	p2 := a_hi * b_lo
	p3 := a_hi * b_hi
	mid := (p0 >> 32) + (p1 & 0xffff_ffff) + (p2 & 0xffff_ffff)
	return U128{
		hi: p3 + (p1 >> 32) + (p2 >> 32) + (mid >> 32)
		lo: (mid << 32) | (p0 & 0xffff_ffff)
	}
}

// mul_hi returns the high 64 bits of a * b.
@[inline]
pub fn mul_hi(a u64, b u64) u64 {
	return mul_wide(a, b).hi
}

// f32 and f64 constants used across the port.
const f32_sign_mask = u32(0x8000_0000)
const f32_exp_mask = u32(0x7f80_0000)
const f32_sig_mask = u32(0x007f_ffff)
const f32_implicit_bit = u32(0x0080_0000)
const f64_sign_mask = u64(0x8000_0000_0000_0000)
const f64_exp_mask = u64(0x7ff0_0000_0000_0000)
const f64_sig_mask = u64(0x000f_ffff_ffff_ffff)
const f64_implicit_bit = u64(0x0010_0000_0000_0000)

// nan_f32 and nan_f64 are the default quiet NaNs.
const nan_f32 = f32_from_bits(0x7fc0_0000)
const nan_f64 = f64_from_bits(0x7ff8_0000_0000_0000)
