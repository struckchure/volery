// Correctly rounded fused multiply-add for f64. Origin: musl src/math/fma.c,
// through the `libm` crate's generic port (generic/fma.rs, "Ported to generic
// Rust algorithm in 2025, TG."), instantiated for f64: the 106-bit product
// is held as two u64 halves (`rhi`, `rlo`), as the generic code does with
// `widen_mul(..).lo_hi()`.
module libm

// Norm constants for f64: EXP_UNBIAS = EXP_BIAS + SIG_BITS + 1, and
// ZERO_INF_NAN = EXP_SAT - EXP_UNBIAS.
const fma_exp_unbias = 1023 + 52 + 1
const fma_zero_inf_nan = 0x7ff - fma_exp_unbias

// FmaNorm is an f64 with subnormals handled: m * 2^e == |x|, with the
// implicit bit set and one guard bit (1.0 is m = 1 << 53, e = -53).
struct FmaNorm {
	m   u64
	e   int
	neg bool
}

fn fma_norm(x f64) FmaNorm {
	mut ix := f64_to_bits(x)
	mut e := int((ix >> 52) & 0x7ff)
	neg := ix >> 63 != 0
	if e == 0 {
		// Normalize subnormals by multiplication
		scale_i := 63
		scale_f := f64_from_bits(u64(scale_i + 1023) << 52)
		scaled := x * scale_f
		ix = f64_to_bits(scaled)
		e = int((ix >> 52) & 0x7ff)
		e = if e == 0 {
			// The input was zero: set e so that the final e exceeds ZERO_INF_NAN.
			1 << 11
		} else {
			e - scale_i
		}
	}
	e -= fma_exp_unbias
	// Absolute value, set the implicit bit, and shift to create a guard bit
	ix &= f64_sig_mask
	ix |= f64_implicit_bit
	ix <<= 1
	return FmaNorm{
		m:   ix
		e:   e
		neg: neg
	}
}

// is_zero_nan_inf reports whether the value was zero, infinity or NaN.
fn (n FmaNorm) is_zero_nan_inf() bool {
	return n.e >= fma_zero_inf_nan
}

// is_zero reports whether the value was zero (the only sentinel above).
fn (n FmaNorm) is_zero() bool {
	return n.e > fma_zero_inf_nan
}

// clz64 returns the number of leading zero bits of x (64 for zero).
fn clz64(x_ u64) int {
	if x_ == 0 {
		return 64
	}
	mut x := x_
	mut n := 0
	if x >> 32 == 0 {
		n += 32
		x <<= 32
	}
	if x >> 48 == 0 {
		n += 16
		x <<= 16
	}
	if x >> 56 == 0 {
		n += 8
		x <<= 8
	}
	if x >> 60 == 0 {
		n += 4
		x <<= 4
	}
	if x >> 62 == 0 {
		n += 2
		x <<= 2
	}
	if x >> 63 == 0 {
		n += 1
	}
	return n
}

@[inline]
fn b2u64(b bool) u64 {
	return if b { u64(1) } else { u64(0) }
}

// soft_fma is the pure-V `fma`: x * y + z computed with infinite precision
// and rounded once. `fma` (asm.v) uses the hardware instruction where T5a
// enables it.
pub fn soft_fma(x f64, y f64, z f64) f64 {
	sbits := 64
	// Normalize such that the top of the mantissa is zero and we have a guard bit.
	nx := fma_norm(x)
	ny := fma_norm(y)
	nz := fma_norm(z)
	if nx.is_zero_nan_inf() || ny.is_zero_nan_inf() {
		// Value will overflow, defer to non-fused operations.
		return x * y + z
	}
	if nz.is_zero_nan_inf() {
		if nz.is_zero() {
			// Empty add component means we only need to multiply.
			return x * y
		}
		// z is NaN or infinity, which sets the result.
		return z
	}
	// multiply: r = x * y
	mut zhi := u64(0)
	mut zlo := u64(0)
	p := mul_wide(nx.m, ny.m)
	mut rlo := p.lo
	mut rhi := p.hi
	// Exponent result of multiplication
	mut e := nx.e + ny.e
	// Needed shift to align z to the multiplication result
	mut d := nz.e - e
	// Scale z. Shift z <<= kz, r >>= kr, so kz+kr == d, set e = e+kr (== ez-kz)
	if d > 0 {
		// The magnitude of z is larger than x * y
		if d < sbits {
			// Shifted z fits into 2 * 64 bits. No exponent adjustment necessary.
			zlo = nz.m << d
			zhi = nz.m >> (sbits - d)
		} else {
			// Shift larger than 64: z only needs the top half (a shift by 64).
			zlo = 0
			zhi = nz.m
			d -= sbits
			// z's exponent is large enough that it now needs to be taken into account.
			e = nz.e - sbits
			if d == 0 {
				// Exactly 64, nothing to do
			} else if d < sbits {
				// Remaining shift fits within 64. Leave z in place, shift x * y
				rlo = (rhi << (sbits - d)) | (rlo >> d)
				// Set the sticky bit
				rlo |= b2u64((rlo << (sbits - d)) != 0)
				rhi = rhi >> d
			} else {
				// z's magnitude is enough that x * y is irrelevant. It was nonzero,
				// so set the sticky bit.
				rlo = 1
				rhi = 0
			}
		}
	} else {
		// z's magnitude once shifted fits entirely within zlo
		zhi = 0
		d = -d
		if d == 0 {
			// No shift needed
			zlo = nz.m
		} else if d < sbits {
			// Shift so that nz.m fits into zlo
			sticky := b2u64((nz.m << (sbits - d)) != 0)
			zlo = (nz.m >> d) | sticky
		} else {
			// Would be entirely shifted out, only set the sticky bit
			zlo = 1
		}
	}
	// addition
	mut neg := nx.neg != ny.neg
	samesign := !neg != nz.neg
	mut rhi_nonzero := true
	if samesign {
		// r += z
		rlo = rlo + zlo
		rhi += zhi + b2u64(rlo < zlo)
	} else {
		// r -= z
		borrow := rlo < zlo
		rlo = rlo - zlo
		rhi = rhi - (zhi + b2u64(borrow))
		if rhi >> 63 != 0 {
			rlo = u64(-i64(rlo))
			rhi = u64(-i64(rhi)) - b2u64(rlo != 0)
			neg = !neg
		}
		rhi_nonzero = rhi != 0
	}
	// Construct result
	// Shift result into rhi, left-aligned. Last bit is sticky
	if rhi_nonzero {
		// d > 0, need to shift both rhi and rlo into result
		e += sbits
		d = clz64(rhi) - 1
		rhi = (rhi << d) | (rlo >> (sbits - d))
		// Update sticky
		rhi |= b2u64((rlo << d) != 0)
	} else if rlo != 0 {
		// rhi is zero, rlo is the entire result and needs to be shifted
		d = clz64(rlo) - 1
		if d < 0 {
			// Shift and set sticky
			rhi = (rlo >> 1) | (rlo & 1)
		} else {
			rhi = rlo << d
		}
	} else {
		// exact +/- 0.0
		return x * y + z
	}
	e -= d
	// Use int->float conversion to populate the significand.
	// i is in [1 << 62, (1 << 63) - 1]
	mut i := i64(rhi)
	if neg {
		i = -i
	}
	// |r| is in [0x1p62,0x1p63]
	mut r := f64(i)
	// Account for subnormal and rounding
	// Unbiased exponent for the maximum value of r
	max_pow := 64 - 1 + 1023
	if e < -(max_pow - 2) {
		// Result is subnormal before rounding
		if e == -(max_pow - 1) {
			mut c := f64_from_bits(u64(max_pow) << 52)
			if neg {
				c = -c
			}
			if r == c {
				// Min normal after rounding
				return copysign(f64_from_bits(f64_implicit_bit), r)
			}
			if (rhi << (52 + 1)) != 0 {
				// Account for truncated bits. One bit will be lost in the scalbn
				// call, add another top bit to avoid double rounding if inexact.
				iu := (rhi >> 1) | (rhi & 1) | (u64(1) << (64 - 2))
				i = i64(iu)
				if neg {
					i = -i
				}
				r = f64(i)
				// Remove the top bit
				r = 2.0 * r - c
			}
		} else {
			// Only round once when scaled
			d = 11 - 1
			sticky := b2u64(rhi << (sbits - d) != 0)
			i = i64(((rhi >> d) | sticky) << d)
			if neg {
				i = -i
			}
			r = f64(i)
		}
	}
	// Use our exponent to scale the final value.
	return scalbn(r, e)
}
