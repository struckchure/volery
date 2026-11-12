// Fused multiply-add for f32, computed in f64. Origin: musl
// src/math/fmaf.c via the `libm` crate (generic/fma_wide.rs): the product
// of two f32 is exact in f64; only halfway cases need a correction.
module libm

// soft_fmaf is the pure-V `fmaf`: x * y + z rounded once. `fmaf` (asm.v)
// uses the hardware instruction where T5a enables it.
pub fn soft_fmaf(x f32, y f32, z f32) f32 {
	xy := f64(x) * f64(y)
	zb := f64(z)
	result := xy + zb
	mut ui := f64_to_bits(result)
	re := (ui >> 52) & 0x7ff
	excess := ui & ((u64(1) << 29) - 1)
	halfway := u64(1) << 28
	if excess != halfway || re == 0x7ff || (result - xy == zb && result - zb == xy) {
		return f32(result)
	}
	neg := ui >> 63 != 0
	err := if neg == (zb > xy) { xy - result + zb } else { zb - result + xy }
	if neg == (err < 0) {
		ui++
	} else {
		ui--
	}
	return f32(f64_from_bits(ui))
}
