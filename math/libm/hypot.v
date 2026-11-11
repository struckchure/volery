// Euclidean distance sqrt(x*x + y*y) without undue overflow or underflow.
// Origin: musl src/math/hypot.c and hypotf.c, through the `libm` crate
// (hypot.rs, hypotf.rs).
module libm

const hypot_split = f64_from_bits(0x41a0_0000_0200_0000) // 0x1p27 + 1

// hypot_sq returns x*x as hi + lo exactly (Dekker's split).
fn hypot_sq(x f64) (f64, f64) {
	xc := x * hypot_split
	xh := x - xc + xc
	xl := x - xh
	hi := x * x
	lo := xh * xh - hi + 2.0 * xh * xl + xl * xl
	return hi, lo
}

// hypot returns sqrt(x*x + y*y), avoiding overflow and underflow.
pub fn hypot(x_ f64, y_ f64) f64 {
	mut x := x_
	mut y := y_
	x1p700 := f64_from_bits(0x6bb0_0000_0000_0000) // 0x1p700
	x1p_700 := f64_from_bits(0x1430_0000_0000_0000) // 0x1p-700
	mut uxi := f64_to_bits(x)
	mut uyi := f64_to_bits(y)
	// arrange |x| >= |y|
	uxi &= u64(0xffff_ffff_ffff_ffff) >> 1
	uyi &= u64(0xffff_ffff_ffff_ffff) >> 1
	if uxi < uyi {
		uti := uxi
		uxi = uyi
		uyi = uti
	}
	// special cases
	ex := i64(uxi >> 52)
	ey := i64(uyi >> 52)
	x = f64_from_bits(uxi)
	y = f64_from_bits(uyi)
	// note: hypot(inf,nan) == inf
	if ey == 0x7ff {
		return y
	}
	if ex == 0x7ff || uyi == 0 {
		return x
	}
	// note: hypot(x,y) ~= x + y*y/x/2 with inexact for small y/x
	// 64 difference is enough for ld80 double_t
	if ex - ey > 64 {
		return x + y
	}
	// precise sqrt argument in nearest rounding mode without overflow
	// xh*xh must not overflow and xl*xl must not underflow in sq
	mut z := 1.0
	if ex > 0x3ff + 510 {
		z = x1p700
		x *= x1p_700
		y *= x1p_700
	} else if ey < 0x3ff - 450 {
		z = x1p_700
		x *= x1p700
		y *= x1p700
	}
	hx, lx := hypot_sq(x)
	hy, ly := hypot_sq(y)
	return z * sqrt(ly + lx + hy + hx)
}

// hypotf returns sqrt(x*x + y*y), avoiding overflow and underflow.
pub fn hypotf(x_ f32, y_ f32) f32 {
	mut x := x_
	mut y := y_
	x1p90 := f32_from_bits(0x6c80_0000) // 0x1p90
	x1p_90 := f32_from_bits(0x1280_0000) // 0x1p-90
	mut uxi := f32_to_bits(x)
	mut uyi := f32_to_bits(y)
	uxi &= u32(0xffff_ffff) >> 1
	uyi &= u32(0xffff_ffff) >> 1
	if uxi < uyi {
		uti := uxi
		uxi = uyi
		uyi = uti
	}
	x = f32_from_bits(uxi)
	y = f32_from_bits(uyi)
	if uyi == u32(0xff) << 23 {
		return y
	}
	if uxi >= u32(0xff) << 23 || uyi == 0 || uxi - uyi >= u32(25) << 23 {
		return x + y
	}
	mut z := f32(1.0)
	if uxi >= u32(0x7f + 60) << 23 {
		z = x1p90
		x *= x1p_90
		y *= x1p_90
	} else if uyi < u32(0x7f - 60) << 23 {
		z = x1p_90
		x *= x1p90
		y *= x1p90
	}
	return z * sqrtf(f32(f64(x) * f64(x) + f64(y) * f64(y)))
}
