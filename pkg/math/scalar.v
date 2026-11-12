// Scalar helpers for the generic families: one function per operation,
// dispatching on T at compile time. Pure V (roadmap Principle 7): floats go
// through `volery.pkg.math.libm` (musl's algorithms); integer helpers follow
// Rust's std semantics (checked, wrapping, saturating, Euclidean division).
module math

import volery.pkg.math.libm

pub const f32_max = libm.f32_from_bits(0x7f7f_ffff)
pub const f32_min = libm.f32_from_bits(0xff7f_ffff)
pub const f32_min_positive = libm.f32_from_bits(0x0080_0000)
pub const f32_nan = libm.f32_from_bits(0x7fc0_0000)
pub const f32_infinity = libm.f32_from_bits(0x7f80_0000)
pub const f32_neg_infinity = libm.f32_from_bits(0xff80_0000)
pub const f64_max = libm.f64_from_bits(0x7fef_ffff_ffff_ffff)
pub const f64_min = libm.f64_from_bits(0xffef_ffff_ffff_ffff)
pub const f64_min_positive = libm.f64_from_bits(0x0010_0000_0000_0000)
pub const f64_nan = libm.f64_from_bits(0x7ff8_0000_0000_0000)
pub const f64_infinity = libm.f64_from_bits(0x7ff0_0000_0000_0000)
pub const f64_neg_infinity = libm.f64_from_bits(0xfff0_0000_0000_0000)
pub const i32_max = i32(2147483647)
pub const i32_min = i32(-2147483648)
pub const u32_max = u32(4294967295)

// --- per-type limits ---------------------------------------------------------

fn s_min_value[T]() T {
	$if T is f32 {
		return f32_min
	} $else $if T is f64 {
		return f64_min
	} $else $if T is i32 {
		return i32_min
	} $else $if T is u32 {
		return u32(0)
	} $else {
		$compile_error('unsupported element type')
	}
}

fn s_max_value[T]() T {
	$if T is f32 {
		return f32_max
	} $else $if T is f64 {
		return f64_max
	} $else $if T is i32 {
		return i32_max
	} $else $if T is u32 {
		return u32_max
	} $else {
		$compile_error('unsupported element type')
	}
}

// s_epsilon is Rust's `EPSILON` for the float type T.
fn s_epsilon[T]() T {
	$if T is f32 {
		return f32_epsilon
	} $else $if T is f64 {
		return f64_epsilon
	} $else {
		$compile_error('defined for float types only')
	}
}

// s_min2 is glam's scalar `min`: `a < b ? a : b` (a NaN in `a` yields `b`).
fn s_min2[T](a T, b T) T {
	return if a < b { a } else { b }
}

// s_max2 is glam's scalar `max`: `a > b ? a : b`.
fn s_max2[T](a T, b T) T {
	return if a > b { a } else { b }
}

// --- float helpers -----------------------------------------------------------

fn s_sqrt[T](x T) T {
	$if T is f32 {
		return libm.sqrtf(x)
	} $else $if T is f64 {
		return libm.sqrt(x)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_abs[T](x T) T {
	$if T is f32 {
		return libm.fabsf(x)
	} $else $if T is f64 {
		return libm.fabs(x)
	} $else $if T is i32 {
		// Rust's `i32::abs` in release builds: i32::MIN stays i32::MIN.
		return if x < 0 { -x } else { x }
	} $else {
		$compile_error('defined for signed types only')
	}
}

fn s_floor[T](x T) T {
	$if T is f32 {
		return libm.floorf(x)
	} $else $if T is f64 {
		return libm.floor(x)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_ceil[T](x T) T {
	$if T is f32 {
		return libm.ceilf(x)
	} $else $if T is f64 {
		return libm.ceil(x)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_round[T](x T) T {
	$if T is f32 {
		return libm.roundf(x)
	} $else $if T is f64 {
		return libm.round(x)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_trunc[T](x T) T {
	$if T is f32 {
		return libm.truncf(x)
	} $else $if T is f64 {
		return libm.trunc(x)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_copysign[T](x T, y T) T {
	$if T is f32 {
		return libm.copysignf(x, y)
	} $else $if T is f64 {
		return libm.copysign(x, y)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_fmod[T](x T, y T) T {
	$if T is f32 {
		return libm.fmodf(x, y)
	} $else $if T is f64 {
		return libm.fmod(x, y)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_sin[T](x T) T {
	$if T is f32 {
		return libm.sinf(x)
	} $else $if T is f64 {
		return libm.sin(x)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_cos[T](x T) T {
	$if T is f32 {
		return libm.cosf(x)
	} $else $if T is f64 {
		return libm.cos(x)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_tan[T](x T) T {
	$if T is f32 {
		return libm.tanf(x)
	} $else $if T is f64 {
		return libm.tan(x)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_sin_cos[T](x T) (T, T) {
	$if T is f32 {
		return libm.sincosf(x)
	} $else $if T is f64 {
		return libm.sincos(x)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_exp[T](x T) T {
	$if T is f32 {
		return libm.expf(x)
	} $else $if T is f64 {
		return libm.exp(x)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_exp2[T](x T) T {
	$if T is f32 {
		return libm.exp2f(x)
	} $else $if T is f64 {
		return libm.exp2(x)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_ln[T](x T) T {
	$if T is f32 {
		return libm.logf(x)
	} $else $if T is f64 {
		return libm.log(x)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_log2[T](x T) T {
	$if T is f32 {
		return libm.log2f(x)
	} $else $if T is f64 {
		return libm.log2(x)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_powf[T](x T, n T) T {
	$if T is f32 {
		return libm.powf(x, n)
	} $else $if T is f64 {
		return libm.pow(x, n)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_atan2[T](y T, x T) T {
	$if T is f32 {
		return libm.atan2f(y, x)
	} $else $if T is f64 {
		return libm.atan2(y, x)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_mul_add[T](a T, b T, c T) T {
	$if T is f32 {
		return libm.fmaf(a, b, c)
	} $else $if T is f64 {
		return libm.fma(a, b, c)
	} $else {
		$compile_error('defined for float types only')
	}
}

fn s_is_nan[T](x T) bool {
	return x != x
}

fn s_is_finite[T](x T) bool {
	$if T is f32 {
		return libm.f32_to_bits(x) & 0x7f80_0000 != 0x7f80_0000
	} $else $if T is f64 {
		return libm.f64_to_bits(x) & 0x7ff0_0000_0000_0000 != 0x7ff0_0000_0000_0000
	} $else {
		$compile_error('defined for float types only')
	}
}

// s_is_sign_negative is Rust's `is_sign_negative` for floats (true for -0.0
// and negative NaN) and `is_negative` for integers.
fn s_is_sign_negative[T](x T) bool {
	$if T is f32 {
		return libm.f32_to_bits(x) >> 31 != 0
	} $else $if T is f64 {
		return libm.f64_to_bits(x) >> 63 != 0
	} $else $if T is i32 {
		return x < 0
	} $else {
		$compile_error('defined for signed types only')
	}
}

// s_signum is Rust's `signum`: floats give ±1 by sign bit (NaN stays NaN),
// integers give -1, 0 or 1.
fn s_signum[T](x T) T {
	$if T is $float {
		if x != x {
			return x
		}
		return s_copysign(T(1), x)
	} $else $if T is i32 {
		return if x > 0 {
			i32(1)
		} else if x < 0 {
			i32(-1)
		} else {
			i32(0)
		}
	} $else {
		$compile_error('defined for signed types only')
	}
}

// s_div_euclid is Rust's `div_euclid`.
fn s_div_euclid[T](a T, b T) T {
	$if T is $float {
		q := s_trunc(a / b)
		if s_fmod(a, b) < 0 {
			return if b > 0 { q - T(1) } else { q + T(1) }
		}
		return q
	} $else $if T is i32 {
		q := a / b
		if a % b < 0 {
			return if b > 0 { q - 1 } else { q + 1 }
		}
		return q
	} $else {
		$compile_error('defined for signed types only')
	}
}

// s_rem_euclid is Rust's `rem_euclid`: the least non-negative remainder.
fn s_rem_euclid[T](a T, b T) T {
	$if T is $float {
		r := s_fmod(a, b)
		return if r < 0 { r + s_abs(b) } else { r }
	} $else $if T is i32 {
		r := a % b
		return if r < 0 { r + s_abs(b) } else { r }
	} $else {
		$compile_error('defined for signed types only')
	}
}

// s_rem is Rust's `%`: C's `fmod` for floats, truncating remainder for
// integers.
fn s_rem[T](a T, b T) T {
	$if T is $float {
		return s_fmod(a, b)
	} $else {
		return a % b
	}
}

// s_acos_approx is glam's `acos_approx`: for f32 a DirectXMath minimax
// polynomial (glam src/f32/math.rs), for f64 acos of the clamped input.
fn s_acos_approx[T](v T) T {
	$if T is f32 {
		nonnegative := v >= 0
		x := libm.fabsf(v)
		mut omx := f32(1) - x
		if omx < 0 {
			omx = 0
		}
		root := libm.sqrtf(omx)
		mut result := ((((((f32(-0.0012624911) * x + f32(0.00667009)) * x - f32(0.017088126)) * x +
			f32(0.03089188)) * x - f32(0.050174303)) * x + f32(0.08897899)) * x - f32(0.2145988)) * x +
			f32(1.5707963)
		result *= root
		return if nonnegative { result } else { f32(3.14159265358979323846) - result }
	} $else $if T is f64 {
		return libm.acos(if v < -1.0 {
			-1.0
		} else if v > 1.0 {
			1.0
		} else {
			v
		})
	} $else {
		$compile_error('defined for float types only')
	}
}

// s_as converts like Rust's `as`: float to integer truncates toward zero
// and saturates (NaN becomes 0); integer conversions wrap.
fn s_as[F, T](x F) T {
	$if F is $float {
		$if T is $float {
			return T(x)
		} $else {
			if x != x {
				return T(0)
			}
			lo := s_min_value[T]()
			hi := s_max_value[T]()
			if x <= F(lo) {
				return lo
			}
			if x >= F(hi) {
				return hi
			}
			return T(x)
		}
	} $else {
		return T(x)
	}
}

// --- integer helpers (Rust std semantics) ------------------------------------

fn s_checked_add[T](a T, b T) ?T {
	$if T is i32 {
		r := a + b
		if ((a ^ r) & (b ^ r)) < 0 {
			return none
		}
		return r
	} $else $if T is u32 {
		r := a + b
		if r < a {
			return none
		}
		return r
	} $else {
		$compile_error('defined for integer types only')
	}
}

fn s_checked_sub[T](a T, b T) ?T {
	$if T is i32 {
		r := a - b
		if ((a ^ b) & (a ^ r)) < 0 {
			return none
		}
		return r
	} $else $if T is u32 {
		if b > a {
			return none
		}
		return a - b
	} $else {
		$compile_error('defined for integer types only')
	}
}

fn s_checked_mul[T](a T, b T) ?T {
	$if T is i32 {
		p := i64(a) * i64(b)
		if p < i64(i32_min) || p > i64(i32_max) {
			return none
		}
		return i32(p)
	} $else $if T is u32 {
		p := u64(a) * u64(b)
		if p > u64(u32_max) {
			return none
		}
		return u32(p)
	} $else {
		$compile_error('defined for integer types only')
	}
}

fn s_checked_div[T](a T, b T) ?T {
	if b == 0 {
		return none
	}
	$if T is i32 {
		if a == i32_min && b == -1 {
			return none
		}
	}
	return a / b
}

fn s_wrapping_div[T](a T, b T) T {
	$if T is i32 {
		if a == i32_min && b == -1 {
			return a
		}
	}
	return a / b
}

fn s_saturating_add[T](a T, b T) T {
	return s_checked_add(a, b) or {
		$if T is i32 {
			if b > 0 { i32_max } else { i32_min }
		} $else {
			u32_max
		}
	}
}

fn s_saturating_sub[T](a T, b T) T {
	return s_checked_sub(a, b) or {
		$if T is i32 {
			if b < 0 { i32_max } else { i32_min }
		} $else {
			u32(0)
		}
	}
}

fn s_saturating_mul[T](a T, b T) T {
	$if T is i32 {
		p := i64(a) * i64(b)
		return if p > i64(i32_max) {
			i32_max
		} else if p < i64(i32_min) {
			i32_min
		} else {
			i32(p)
		}
	} $else $if T is u32 {
		p := u64(a) * u64(b)
		return if p > u64(u32_max) { u32_max } else { u32(p) }
	} $else {
		$compile_error('defined for integer types only')
	}
}

fn s_saturating_div[T](a T, b T) T {
	$if T is i32 {
		if a == i32_min && b == -1 {
			return i32_max
		}
	}
	return a / b
}

// s_abs_diff is Rust's `abs_diff`, returning u32 for i32 and u32.
fn s_abs_diff[T](a T, b T) u32 {
	return if a > b { u32(a) - u32(b) } else { u32(b) - u32(a) }
}

// i32 with u32 operands (Rust's `*_unsigned`).
fn checked_add_unsigned(a i32, b u32) ?i32 {
	s := i64(a) + i64(b)
	if s > i64(i32_max) {
		return none
	}
	return i32(s)
}

fn checked_sub_unsigned(a i32, b u32) ?i32 {
	s := i64(a) - i64(b)
	if s < i64(i32_min) {
		return none
	}
	return i32(s)
}

fn saturating_add_unsigned(a i32, b u32) i32 {
	return checked_add_unsigned(a, b) or { i32_max }
}

fn saturating_sub_unsigned(a i32, b u32) i32 {
	return checked_sub_unsigned(a, b) or { i32_min }
}

// u32 with i32 operands (Rust's `*_signed`).
fn checked_add_signed(a u32, b i32) ?u32 {
	s := i64(a) + i64(b)
	if s < 0 || s > i64(u32_max) {
		return none
	}
	return u32(s)
}

fn saturating_add_signed(a u32, b i32) u32 {
	s := i64(a) + i64(b)
	return if s < 0 {
		u32(0)
	} else if s > i64(u32_max) {
		u32_max
	} else {
		u32(s)
	}
}

// s_float_str formats a float like Rust's `Display`: no trailing `.0`,
// `NaN`, `inf` (very large magnitudes keep V's exponent form; Rust prints
// all digits).
fn s_float_str[T](x T) string {
	if x != x {
		return 'NaN'
	}
	mut s := x.str()
	if s.ends_with('.0') {
		s = s[..s.len - 2]
	}
	return s
}

// s_str formats one component like Rust's `Display`.
fn s_str[T](x T) string {
	$if T is $float {
		return s_float_str(x)
	} $else {
		return x.str()
	}
}
