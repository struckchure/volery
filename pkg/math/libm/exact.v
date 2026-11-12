// Exact operations: no rounding error, so any correct algorithm gives the
// same bits. Origins: musl src/math/{fabs,copysign,floor,ceil,trunc,round,
// rint,fmod,scalbn}.c via the `libm` crate's generic versions; `fmod` and
// `scalbn` follow musl's 32- and 64-bit code (the crate's generic `fmod`
// needs 128-bit division).
module libm

// fabsf returns |x|.
pub fn fabsf(x f32) f32 {
	return f32_from_bits(f32_to_bits(x) & ~f32_sign_mask)
}

// fabs returns |x|.
pub fn fabs(x f64) f64 {
	return f64_from_bits(f64_to_bits(x) & ~f64_sign_mask)
}

// copysignf returns x with the sign of y.
pub fn copysignf(x f32, y f32) f32 {
	return f32_from_bits((f32_to_bits(x) & ~f32_sign_mask) | (f32_to_bits(y) & f32_sign_mask))
}

// copysign returns x with the sign of y.
pub fn copysign(x f64, y f64) f64 {
	return f64_from_bits((f64_to_bits(x) & ~f64_sign_mask) | (f64_to_bits(y) & f64_sign_mask))
}

// floorf rounds toward negative infinity.
pub fn floorf(x f32) f32 {
	mut ix := f32_to_bits(x)
	e := int((ix >> 23) & 0xff) - 127
	if e >= 23 {
		return x
	}
	if e >= 0 {
		m := f32_sig_mask >> u32(e)
		if ix & m == 0 {
			return x
		}
		if ix >> 31 != 0 {
			ix += m
		}
		return f32_from_bits(ix & ~m)
	}
	if ix >> 31 == 0 {
		return 0
	} else if ix << 1 != 0 {
		return -1
	}
	return x
}

// floor rounds toward negative infinity.
pub fn floor(x f64) f64 {
	mut ix := f64_to_bits(x)
	e := int((ix >> 52) & 0x7ff) - 1023
	if e >= 52 {
		return x
	}
	if e >= 0 {
		m := f64_sig_mask >> u64(e)
		if ix & m == 0 {
			return x
		}
		if ix >> 63 != 0 {
			ix += m
		}
		return f64_from_bits(ix & ~m)
	}
	if ix >> 63 == 0 {
		return 0
	} else if ix << 1 != 0 {
		return -1
	}
	return x
}

// ceilf rounds toward positive infinity.
pub fn ceilf(x f32) f32 {
	mut ix := f32_to_bits(x)
	e := int((ix >> 23) & 0xff) - 127
	if e >= 23 {
		return x
	}
	if e >= 0 {
		m := f32_sig_mask >> u32(e)
		if ix & m == 0 {
			return x
		}
		if ix >> 31 == 0 {
			ix += m
		}
		return f32_from_bits(ix & ~m)
	}
	if ix >> 31 != 0 {
		return f32_from_bits(f32_sign_mask)
	} else if ix << 1 != 0 {
		return 1
	}
	return x
}

// ceil rounds toward positive infinity.
pub fn ceil(x f64) f64 {
	mut ix := f64_to_bits(x)
	e := int((ix >> 52) & 0x7ff) - 1023
	if e >= 52 {
		return x
	}
	if e >= 0 {
		m := f64_sig_mask >> u64(e)
		if ix & m == 0 {
			return x
		}
		if ix >> 63 == 0 {
			ix += m
		}
		return f64_from_bits(ix & ~m)
	}
	if ix >> 63 != 0 {
		return f64_from_bits(f64_sign_mask)
	} else if ix << 1 != 0 {
		return 1
	}
	return x
}

// truncf rounds toward zero.
pub fn truncf(x f32) f32 {
	xi := f32_to_bits(x)
	e := int((xi >> 23) & 0xff) - 127
	if e >= 23 {
		return x
	}
	mask := if e < 0 { f32_sign_mask } else { ~(f32_sig_mask >> u32(e)) }
	return f32_from_bits(xi & mask)
}

// trunc rounds toward zero.
pub fn trunc(x f64) f64 {
	xi := f64_to_bits(x)
	e := int((xi >> 52) & 0x7ff) - 1023
	if e >= 52 {
		return x
	}
	mask := if e < 0 { f64_sign_mask } else { ~(f64_sig_mask >> u64(e)) }
	return f64_from_bits(xi & mask)
}

// roundf rounds half away from zero.
pub fn roundf(x f32) f32 {
	// 0.5 - 0.25 * EPSILON keeps 0.49999997 from rounding up.
	return truncf(x + copysignf(f32(0.5) - f32(0.25) * f32_from_bits(0x3400_0000), x))
}

// round rounds half away from zero.
pub fn round(x f64) f64 {
	return trunc(x + copysign(0.5 - 0.25 * f64_from_bits(0x3cb0_0000_0000_0000), x))
}

// rintf rounds to the nearest integer, ties to even (Rust's `rint`).
pub fn rintf(x f32) f32 {
	toint := f32(8388608.0) // 1 / EPSILON
	e := (f32_to_bits(x) >> 23) & 0xff
	if e >= 127 + 23 {
		return x
	}
	positive := f32_to_bits(x) >> 31 == 0
	y := if positive { (x + toint) - toint } else { (x - toint) + toint }
	if y == 0 {
		return if positive { f32(0) } else { f32_from_bits(f32_sign_mask) }
	}
	return y
}

// rint rounds to the nearest integer, ties to even (Rust's `rint`).
pub fn rint(x f64) f64 {
	toint := 4503599627370496.0 // 1 / EPSILON
	e := (f64_to_bits(x) >> 52) & 0x7ff
	if e >= 1023 + 52 {
		return x
	}
	positive := f64_to_bits(x) >> 63 == 0
	y := if positive { (x + toint) - toint } else { (x - toint) + toint }
	if y == 0 {
		return if positive { 0.0 } else { f64_from_bits(f64_sign_mask) }
	}
	return y
}

// fmodf returns the remainder of x / y with the sign of x (C's fmodf).
pub fn fmodf(x f32, y f32) f32 {
	mut uxi := f32_to_bits(x)
	mut uyi := f32_to_bits(y)
	mut ex := int((uxi >> 23) & 0xff)
	mut ey := int((uyi >> 23) & 0xff)
	sx := uxi & f32_sign_mask
	if uyi << 1 == 0 || (uyi & ~f32_sign_mask) > f32_exp_mask || ex == 0xff {
		return (x * y) / (x * y)
	}
	if uxi << 1 <= uyi << 1 {
		if uxi << 1 == uyi << 1 {
			return 0 * x
		}
		return x
	}
	// Normalise x and y.
	if ex == 0 {
		mut i := uxi << 9
		for i >> 31 == 0 {
			ex--
			i <<= 1
		}
		uxi <<= u32(-ex + 1)
	} else {
		uxi &= u32(0xffff_ffff) >> 9
		uxi |= u32(1) << 23
	}
	if ey == 0 {
		mut i := uyi << 9
		for i >> 31 == 0 {
			ey--
			i <<= 1
		}
		uyi <<= u32(-ey + 1)
	} else {
		uyi &= u32(0xffff_ffff) >> 9
		uyi |= u32(1) << 23
	}
	// x mod y
	for ex > ey {
		i := uxi - uyi
		if i >> 31 == 0 {
			if i == 0 {
				return 0 * x
			}
			uxi = i
		}
		uxi <<= 1
		ex--
	}
	i := uxi - uyi
	if i >> 31 == 0 {
		if i == 0 {
			return 0 * x
		}
		uxi = i
	}
	for uxi >> 23 == 0 {
		uxi <<= 1
		ex--
	}
	// Scale the result up.
	if ex > 0 {
		uxi -= u32(1) << 23
		uxi |= u32(ex) << 23
	} else {
		uxi >>= u32(-ex + 1)
	}
	return f32_from_bits(uxi | sx)
}

// fmod returns the remainder of x / y with the sign of x (C's fmod).
pub fn fmod(x f64, y f64) f64 {
	mut uxi := f64_to_bits(x)
	mut uyi := f64_to_bits(y)
	mut ex := int((uxi >> 52) & 0x7ff)
	mut ey := int((uyi >> 52) & 0x7ff)
	sx := uxi & f64_sign_mask
	if uyi << 1 == 0 || (uyi & ~f64_sign_mask) > f64_exp_mask || ex == 0x7ff {
		return (x * y) / (x * y)
	}
	if uxi << 1 <= uyi << 1 {
		if uxi << 1 == uyi << 1 {
			return 0 * x
		}
		return x
	}
	if ex == 0 {
		mut i := uxi << 12
		for i >> 63 == 0 {
			ex--
			i <<= 1
		}
		uxi <<= u64(-ex + 1)
	} else {
		uxi &= u64(0xffff_ffff_ffff_ffff) >> 12
		uxi |= u64(1) << 52
	}
	if ey == 0 {
		mut i := uyi << 12
		for i >> 63 == 0 {
			ey--
			i <<= 1
		}
		uyi <<= u64(-ey + 1)
	} else {
		uyi &= u64(0xffff_ffff_ffff_ffff) >> 12
		uyi |= u64(1) << 52
	}
	for ex > ey {
		i := uxi - uyi
		if i >> 63 == 0 {
			if i == 0 {
				return 0 * x
			}
			uxi = i
		}
		uxi <<= 1
		ex--
	}
	i := uxi - uyi
	if i >> 63 == 0 {
		if i == 0 {
			return 0 * x
		}
		uxi = i
	}
	for uxi >> 52 == 0 {
		uxi <<= 1
		ex--
	}
	if ex > 0 {
		uxi -= u64(1) << 52
		uxi |= u64(ex) << 52
	} else {
		uxi >>= u64(-ex + 1)
	}
	return f64_from_bits(uxi | sx)
}

// scalbnf returns x * 2^n without computing 2^n.
pub fn scalbnf(x f32, n_ int) f32 {
	mut y := x
	mut n := n_
	if n > 127 {
		y *= f32_from_bits(0x7f00_0000) // 0x1p127
		n -= 127
		if n > 127 {
			y *= f32_from_bits(0x7f00_0000)
			n -= 127
			if n > 127 {
				n = 127
			}
		}
	} else if n < -126 {
		y *= f32_from_bits(0x0080_0000) * f32_from_bits(0x4b80_0000) // 0x1p-126 * 0x1p24
		n += 126 - 24
		if n < -126 {
			y *= f32_from_bits(0x0080_0000) * f32_from_bits(0x4b80_0000)
			n += 126 - 24
			if n < -126 {
				n = -126
			}
		}
	}
	return y * f32_from_bits(u32(0x7f + n) << 23)
}

// scalbn returns x * 2^n without computing 2^n.
pub fn scalbn(x f64, n_ int) f64 {
	mut y := x
	mut n := n_
	if n > 1023 {
		y *= f64_from_bits(0x7fe0_0000_0000_0000) // 0x1p1023
		n -= 1023
		if n > 1023 {
			y *= f64_from_bits(0x7fe0_0000_0000_0000)
			n -= 1023
			if n > 1023 {
				n = 1023
			}
		}
	} else if n < -1022 {
		// 0x1p-1022 * 0x1p53: stays normal, so no double rounding.
		y *= f64_from_bits(0x0010_0000_0000_0000) * f64_from_bits(0x4340_0000_0000_0000)
		n += 1022 - 53
		if n < -1022 {
			y *= f64_from_bits(0x0010_0000_0000_0000) * f64_from_bits(0x4340_0000_0000_0000)
			n += 1022 - 53
			if n < -1022 {
				n = -1022
			}
		}
	}
	return y * f64_from_bits(u64(0x3ff + n) << 52)
}
