// 32-bit word views of an f64, as musl's GET_HIGH_WORD / SET_LOW_WORD
// macros and the `libm` crate's helpers in math/mod.rs.
module libm

// get_high_word returns the upper 32 bits of x.
fn get_high_word(x f64) u32 {
	return u32(f64_to_bits(x) >> 32)
}

// with_set_high_word returns f with its upper 32 bits replaced by hi.
fn with_set_high_word(f f64, hi u32) f64 {
	return f64_from_bits((f64_to_bits(f) & 0x0000_0000_ffff_ffff) | (u64(hi) << 32))
}

// with_set_low_word returns f with its lower 32 bits replaced by lo.
fn with_set_low_word(f f64, lo u32) f64 {
	return f64_from_bits((f64_to_bits(f) & 0xffff_ffff_0000_0000) | u64(lo))
}

// combine_words builds an f64 from its upper and lower 32 bits.
fn combine_words(hi u32, lo u32) f64 {
	return f64_from_bits((u64(hi) << 32) | u64(lo))
}

// zero_f32 and zero_f64 stand in for the literal 0.0 divisor in musl's
// `(x - x) / 0.0` and `x / 0.0`: V rejects division by a literal zero.
const zero_f32 = f32(0)
const zero_f64 = 0.0
