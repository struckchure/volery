// volery.math.ops: bevy_math's `ops` (crates/bevy_math/src/ops.rs), the
// f32 functions with unspecified precision that Bevy routes through one
// place. Volery follows Bevy's default `std` build: each function maps to
// the C library's f32 function, as Rust's std does; `rem_euclid` and
// `fract` follow Rust's std definitions. Bevy's `libm` feature (bit-exact
// results across platforms) is in the gap register (docs/features.md).
module ops

#include <math.h>

fn C.fabsf(x f32) f32
fn C.acosf(x f32) f32
fn C.acoshf(x f32) f32
fn C.asinf(x f32) f32
fn C.asinhf(x f32) f32
fn C.atanf(x f32) f32
fn C.atan2f(y f32, x f32) f32
fn C.atanhf(x f32) f32
fn C.cbrtf(x f32) f32
fn C.ceilf(x f32) f32
fn C.copysignf(x f32, y f32) f32
fn C.cosf(x f32) f32
fn C.coshf(x f32) f32
fn C.expf(x f32) f32
fn C.exp2f(x f32) f32
fn C.expm1f(x f32) f32
fn C.floorf(x f32) f32
fn C.fmodf(x f32, y f32) f32
fn C.hypotf(x f32, y f32) f32
fn C.logf(x f32) f32
fn C.log1pf(x f32) f32
fn C.log10f(x f32) f32
fn C.log2f(x f32) f32
fn C.powf(x f32, y f32) f32
fn C.roundf(x f32) f32
fn C.sinf(x f32) f32
fn C.sinhf(x f32) f32
fn C.sqrtf(x f32) f32
fn C.tanf(x f32) f32
fn C.tanhf(x f32) f32
fn C.truncf(x f32) f32

// abs returns |x|.
@[inline]
pub fn abs(x f32) f32 {
	return C.fabsf(x)
}

// acos returns the arccosine of x, in radians.
@[inline]
pub fn acos(x f32) f32 {
	return C.acosf(x)
}

// acosh returns the inverse hyperbolic cosine of x.
@[inline]
pub fn acosh(x f32) f32 {
	return C.acoshf(x)
}

// asin returns the arcsine of x, in radians.
@[inline]
pub fn asin(x f32) f32 {
	return C.asinf(x)
}

// asinh returns the inverse hyperbolic sine of x.
@[inline]
pub fn asinh(x f32) f32 {
	return C.asinhf(x)
}

// atan returns the arctangent of x, in radians.
@[inline]
pub fn atan(x f32) f32 {
	return C.atanf(x)
}

// atan2 returns the four-quadrant arctangent of y and x, in radians.
@[inline]
pub fn atan2(y f32, x f32) f32 {
	return C.atan2f(y, x)
}

// atanh returns the inverse hyperbolic tangent of x.
@[inline]
pub fn atanh(x f32) f32 {
	return C.atanhf(x)
}

// cbrt returns the cube root of x.
@[inline]
pub fn cbrt(x f32) f32 {
	return C.cbrtf(x)
}

// ceil returns the smallest integer value not below x.
@[inline]
pub fn ceil(x f32) f32 {
	return C.ceilf(x)
}

// copysign returns x with the sign of y.
@[inline]
pub fn copysign(x f32, y f32) f32 {
	return C.copysignf(x, y)
}

// cos returns the cosine of x (radians).
@[inline]
pub fn cos(x f32) f32 {
	return C.cosf(x)
}

// cosh returns the hyperbolic cosine of x.
@[inline]
pub fn cosh(x f32) f32 {
	return C.coshf(x)
}

// exp returns e^x.
@[inline]
pub fn exp(x f32) f32 {
	return C.expf(x)
}

// exp2 returns 2^x.
@[inline]
pub fn exp2(x f32) f32 {
	return C.exp2f(x)
}

// exp_m1 returns e^x − 1, accurate near zero.
@[inline]
pub fn exp_m1(x f32) f32 {
	return C.expm1f(x)
}

// floor returns the largest integer value not above x.
@[inline]
pub fn floor(x f32) f32 {
	return C.floorf(x)
}

// fract returns the fractional part, `x - trunc(x)` (Rust's `f32::fract`;
// negative for negative x).
@[inline]
pub fn fract(x f32) f32 {
	return x - C.truncf(x)
}

// hypot returns sqrt(x² + y²) without undue overflow.
@[inline]
pub fn hypot(x f32, y f32) f32 {
	return C.hypotf(x, y)
}

// ln returns the natural logarithm of x.
@[inline]
pub fn ln(x f32) f32 {
	return C.logf(x)
}

// ln_1p returns ln(1 + x), accurate near zero.
@[inline]
pub fn ln_1p(x f32) f32 {
	return C.log1pf(x)
}

// log10 returns the base-10 logarithm of x.
@[inline]
pub fn log10(x f32) f32 {
	return C.log10f(x)
}

// log2 returns the base-2 logarithm of x.
@[inline]
pub fn log2(x f32) f32 {
	return C.log2f(x)
}

// powf returns x^y.
@[inline]
pub fn powf(x f32, y f32) f32 {
	return C.powf(x, y)
}

// rem_euclid returns the least non-negative remainder of x / y (Rust's
// `f32::rem_euclid`).
@[inline]
pub fn rem_euclid(x f32, y f32) f32 {
	r := C.fmodf(x, y)
	return if r < 0 { r + C.fabsf(y) } else { r }
}

// round rounds half away from zero.
@[inline]
pub fn round(x f32) f32 {
	return C.roundf(x)
}

// sin returns the sine of x (radians).
@[inline]
pub fn sin(x f32) f32 {
	return C.sinf(x)
}

// sin_cos returns the sine and cosine of x (radians).
@[inline]
pub fn sin_cos(x f32) (f32, f32) {
	return C.sinf(x), C.cosf(x)
}

// sinh returns the hyperbolic sine of x.
@[inline]
pub fn sinh(x f32) f32 {
	return C.sinhf(x)
}

// sqrt returns the square root of x.
@[inline]
pub fn sqrt(x f32) f32 {
	return C.sqrtf(x)
}

// tan returns the tangent of x (radians).
@[inline]
pub fn tan(x f32) f32 {
	return C.tanf(x)
}

// tanh returns the hyperbolic tangent of x.
@[inline]
pub fn tanh(x f32) f32 {
	return C.tanhf(x)
}

// squared returns x * x (Bevy's `FloatPow`).
@[inline]
pub fn squared(x f32) f32 {
	return x * x
}

// cubed returns x * x * x (Bevy's `FloatPow`).
@[inline]
pub fn cubed(x f32) f32 {
	return x * x * x
}
