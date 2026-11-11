// Hyperbolic functions and their inverses: sinhf, coshf, tanhf, asinhf,
// acoshf, atanhf, sinh, cosh, tanh, asinh, acosh, atanh. Ported from the
// `libm` crate 0.2.16 (sinhf.rs, coshf.rs, tanhf.rs, asinhf.rs, acoshf.rs,
// atanhf.rs, sinh.rs, cosh.rs, tanh.rs, asinh.rs, acosh.rs, atanh.rs),
// itself from musl (src/math/sinh.c, cosh.c, tanh.c, asinh.c, acosh.c,
// atanh.c and their f variants). Those files carry no copyright notice.
module libm

// sinhf returns the hyperbolic sine of x. Origin: musl src/math/sinhf.c.
pub fn sinhf(x f32) f32 {
	mut h := f32(0.5)
	mut ix := f32_to_bits(x)
	if ix >> 31 != 0 {
		h = -h
	}
	// |x|
	ix &= 0x7fff_ffff
	absx := f32_from_bits(ix)
	w := ix

	// |x| < log(FLT_MAX)
	if w < 0x42b1_7217 {
		t := expm1f(absx)
		if w < 0x3f80_0000 {
			if w < (0x3f80_0000 - (12 << 23)) {
				return x
			}
			return h * (2 * t - t * t / (t + 1))
		}
		return h * (t + t / (t + 1))
	}

	// |x| > logf(FLT_MAX) or nan
	return 2 * h * k_expo2f(absx)
}

// coshf returns the hyperbolic cosine of x, (exp(x) + exp(-x))/2.
// Origin: musl src/math/coshf.c.
pub fn coshf(x_ f32) f32 {
	// |x|
	mut ix := f32_to_bits(x_)
	ix &= 0x7fff_ffff
	x := f32_from_bits(ix)
	w := ix

	// |x| < log(2)
	if w < 0x3f31_7217 {
		if w < (0x3f80_0000 - (12 << 23)) {
			return 1
		}
		t := expm1f(x)
		return 1 + t * t / (2 * (1 + t))
	}

	// |x| < log(FLT_MAX)
	if w < 0x42b1_7217 {
		t := expf(x)
		return f32(0.5) * (t + 1 / t)
	}

	// |x| > log(FLT_MAX) or nan
	return k_expo2f(x)
}

// tanhf returns the hyperbolic tangent of x. Origin: musl src/math/tanhf.c.
pub fn tanhf(x_ f32) f32 {
	// x = |x|
	mut ix := f32_to_bits(x_)
	sign := ix >> 31 != 0
	ix &= 0x7fff_ffff
	x := f32_from_bits(ix)
	w := ix

	mut tt := f32(0)
	if w > 0x3f0c_9f54 {
		// |x| > log(3)/2 ~= 0.5493 or nan
		if w > 0x4120_0000 {
			// |x| > 10
			tt = 1 + f32(0) / x
		} else {
			t := expm1f(2 * x)
			tt = 1 - 2 / (t + 2)
		}
	} else if w > 0x3e82_c578 {
		// |x| > log(5/3)/2 ~= 0.2554
		t := expm1f(2 * x)
		tt = t / (t + 2)
	} else if w >= 0x0080_0000 {
		// |x| >= 0x1p-126
		t := expm1f(-2 * x)
		tt = -t / (t + 2)
	} else {
		// |x| is subnormal
		tt = x
	}
	return if sign { -tt } else { tt }
}

const asinhf_ln2 = f32(0.693147180559945309417232121458176568)

// asinhf returns the inverse hyperbolic sine of x,
// sgn(x)*log(|x|+sqrt(x*x+1)) ~= x - x^3/6 + o(x^5). Origin: musl
// src/math/asinhf.c.
pub fn asinhf(x_ f32) f32 {
	u := f32_to_bits(x_)
	i := u & 0x7fff_ffff
	sign := u >> 31 != 0

	// |x|
	mut x := f32_from_bits(i)

	if i >= 0x3f80_0000 + (12 << 23) {
		// |x| >= 0x1p12 or inf or nan
		x = logf(x) + asinhf_ln2
	} else if i >= 0x3f80_0000 + (1 << 23) {
		// |x| >= 2
		x = logf(2.0 * x + 1.0 / (sqrtf(x * x + 1.0) + x))
	} else if i >= 0x3f80_0000 - (12 << 23) {
		// |x| >= 0x1p-12, up to 1.6ulp error in [0.125,0.5]
		x = log1pf(x + x * x / (sqrtf(x * x + 1.0) + 1.0))
	}
	// else |x| < 0x1p-12: x is the result

	return if sign { -x } else { x }
}

// acoshf returns the inverse hyperbolic cosine of x, log(x + sqrt(x*x-1)),
// for x >= 1. Below 1 the result is NaN, except that musl branches on |x|,
// so some x <= -2 give a finite value; kept as in musl and the `libm`
// crate. Origin: musl src/math/acoshf.c.
pub fn acoshf(x f32) f32 {
	u := f32_to_bits(x)
	a := u & 0x7fff_ffff

	if a < 0x3f80_0000 + (1 << 23) {
		// |x| < 2, invalid if x < 1 or nan
		// up to 2ulp error in [1,1.125]
		return log1pf(x - 1.0 + sqrtf((x - 1.0) * (x - 1.0) + 2.0 * (x - 1.0)))
	}
	if a < 0x3f80_0000 + (12 << 23) {
		// |x| < 0x1p12
		return logf(2.0 * x - 1.0 / (x + sqrtf(x * x - 1.0)))
	}
	// x >= 0x1p12
	return logf(x) + asinhf_ln2
}

// atanhf returns the inverse hyperbolic tangent of x,
// log((1+x)/(1-x))/2 = log1p(2x/(1-x))/2 ~= x + x^3/3 + o(x^5).
// Origin: musl src/math/atanhf.c.
pub fn atanhf(x_ f32) f32 {
	mut u := f32_to_bits(x_)
	sign := u >> 31 != 0

	// |x|
	u &= 0x7fff_ffff
	mut x := f32_from_bits(u)

	if u < 0x3f80_0000 - (1 << 23) {
		if u >= 0x3f80_0000 - (32 << 23) {
			// |x| < 0.5, up to 1.7ulp error
			x = f32(0.5) * log1pf(2.0 * x + 2.0 * x * x / (1.0 - x))
		}
		// else |x| < 0x1p-32: x is the result
	} else {
		// avoid overflow
		x = f32(0.5) * log1pf(2.0 * (x / (1.0 - x)))
	}

	return if sign { -x } else { x }
}

// sinh returns the hyperbolic sine of x. Origin: musl src/math/sinh.c.
//
// sinh(x) = (exp(x) - 1/exp(x))/2
//         = (exp(x)-1 + (exp(x)-1)/exp(x))/2
//         = x + x^3/6 + o(x^5)
pub fn sinh(x f64) f64 {
	mut ui := f64_to_bits(x)
	mut h := 0.5
	if ui >> 63 != 0 {
		h = -h
	}
	// |x|
	ui &= ~u64(1) / 2
	absx := f64_from_bits(ui)
	w := u32(ui >> 32)

	// |x| < log(DBL_MAX)
	if w < 0x4086_2e42 {
		t := expm1(absx)
		if w < 0x3ff0_0000 {
			if w < 0x3ff0_0000 - (26 << 20) {
				// note: inexact and underflow are raised by expm1
				// note: this branch avoids spurious underflow
				return x
			}
			return h * (2.0 * t - t * t / (t + 1.0))
		}
		// note: |x|>log(0x1p26)+eps could be just h*exp(x)
		return h * (t + t / (t + 1.0))
	}

	// |x| > log(DBL_MAX) or nan
	// note: the result is stored to handle overflow
	return 2.0 * h * expo2(absx)
}

// cosh returns the hyperbolic cosine of x, (exp(x) + exp(-x))/2.
// Origin: musl src/math/cosh.c.
pub fn cosh(x_ f64) f64 {
	// |x|
	mut ix := f64_to_bits(x_)
	ix &= 0x7fff_ffff_ffff_ffff
	x := f64_from_bits(ix)
	w := ix >> 32

	// |x| < log(2)
	if w < 0x3fe6_2e42 {
		if w < 0x3ff0_0000 - (26 << 20) {
			return 1
		}
		t := expm1(x) // exponential minus 1
		return 1 + t * t / (2 * (1 + t))
	}

	// |x| < log(DBL_MAX)
	if w < 0x4086_2e42 {
		t := exp(x)
		// note: if x>log(0x1p26) then the 1/t is not needed
		return 0.5 * (t + 1 / t)
	}

	// |x| > log(DBL_MAX) or nan
	return k_expo2(x)
}

// tanh returns the hyperbolic tangent of x. Origin: musl src/math/tanh.c.
//
// tanh(x) = (exp(x) - exp(-x))/(exp(x) + exp(-x))
//         = (exp(2*x) - 1)/(exp(2*x) - 1 + 2)
//         = (1 - exp(-2*x))/(exp(-2*x) - 1 + 2)
pub fn tanh(x_ f64) f64 {
	mut ui := f64_to_bits(x_)

	// x = |x|
	sign := ui >> 63 != 0
	ui &= ~u64(1) / 2
	x := f64_from_bits(ui)
	w := u32(ui >> 32)

	mut t := 0.0
	if w > 0x3fe1_93ea {
		// |x| > log(3)/2 ~= 0.5493 or nan
		if w > 0x4034_0000 {
			// |x| > 20 or nan
			// note: this branch avoids raising overflow
			t = 1.0 - 0.0 / x
		} else {
			t = expm1(2.0 * x)
			t = 1.0 - 2.0 / (t + 2.0)
		}
	} else if w > 0x3fd0_58ae {
		// |x| > log(5/3)/2 ~= 0.2554
		t = expm1(2.0 * x)
		t = t / (t + 2.0)
	} else if w >= 0x0010_0000 {
		// |x| >= 0x1p-1022, up to 2ulp error in [0.1,0.2554]
		t = expm1(-2.0 * x)
		t = -t / (t + 2.0)
	} else {
		// |x| is subnormal
		t = x
	}

	return if sign { -t } else { t }
}

const asinh_ln2 = 0.693147180559945309417232121458176568 // 0x3fe62e42,  0xfefa39ef

// asinh returns the inverse hyperbolic sine of x,
// sgn(x)*log(|x|+sqrt(x*x+1)) ~= x - x^3/6 + o(x^5). Origin: musl
// src/math/asinh.c.
pub fn asinh(x_ f64) f64 {
	mut u := f64_to_bits(x_)
	e := int(u >> 52) & 0x7ff
	sign := u >> 63 != 0

	// |x|
	u &= ~u64(0) >> 1
	mut x := f64_from_bits(u)

	if e >= 0x3ff + 26 {
		// |x| >= 0x1p26 or inf or nan
		x = log(x) + asinh_ln2
	} else if e >= 0x3ff + 1 {
		// |x| >= 2
		x = log(2.0 * x + 1.0 / (sqrt(x * x + 1.0) + x))
	} else if e >= 0x3ff - 26 {
		// |x| >= 0x1p-26, up to 1.6ulp error in [0.125,0.5]
		x = log1p(x + x * x / (sqrt(x * x + 1.0) + 1.0))
	}
	// else |x| < 0x1p-26: x is the result

	return if sign { -x } else { x }
}

// acosh returns the inverse hyperbolic cosine of x, log(x + sqrt(x*x-1)),
// for x >= 1. Below 1 the result is NaN, except that musl branches on |x|,
// so some x <= -2 give a finite value; kept as in musl and the `libm`
// crate. Origin: musl src/math/acosh.c.
pub fn acosh(x f64) f64 {
	u := f64_to_bits(x)
	e := int(u >> 52) & 0x7ff

	// x < 1 domain error is handled in the called functions

	if e < 0x3ff + 1 {
		// |x| < 2, up to 2ulp error in [1,1.125]
		return log1p(x - 1.0 + sqrt((x - 1.0) * (x - 1.0) + 2.0 * (x - 1.0)))
	}
	if e < 0x3ff + 26 {
		// |x| < 0x1p26
		return log(2.0 * x - 1.0 / (x + sqrt(x * x - 1.0)))
	}
	// |x| >= 0x1p26 or nan
	return log(x) + asinh_ln2
}

// atanh returns the inverse hyperbolic tangent of x,
// log((1+x)/(1-x))/2 = log1p(2x/(1-x))/2 ~= x + x^3/3 + o(x^5).
// Origin: musl src/math/atanh.c.
pub fn atanh(x f64) f64 {
	u := f64_to_bits(x)
	e := int(u >> 52) & 0x7ff
	sign := u >> 63 != 0

	// |x|
	mut y := f64_from_bits(u & 0x7fff_ffff_ffff_ffff)

	if e < 0x3ff - 1 {
		if e >= 0x3ff - 32 {
			// |x| < 0.5, up to 1.7ulp error
			y = 0.5 * log1p(2.0 * y + 2.0 * y * y / (1.0 - y))
		}
		// else |x| < 0x1p-32: y is the result
	} else {
		// avoid overflow
		y = 0.5 * log1p(2.0 * (y / (1.0 - y)))
	}

	return if sign { -y } else { y }
}
