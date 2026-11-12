// volery.pkg.math.ops: bevy_math's `ops` (crates/bevy_math/src/ops.rs), the
// f32 functions with unspecified precision that Bevy routes through one
// place. Volery routes them through `volery.pkg.math.libm`, a pure-V port of
// musl's libm (roadmap Principle 7), which is what Bevy's `libm` feature
// does; `rem_euclid` and `fract` follow Rust's std definitions.
module ops

import volery.pkg.math.libm

// abs returns |x|.
pub fn abs(x f32) f32 {
	return libm.fabsf(x)
}

// acos returns the arccosine of x, in radians.
pub fn acos(x f32) f32 {
	return libm.acosf(x)
}

// acosh returns the inverse hyperbolic cosine of x.
pub fn acosh(x f32) f32 {
	return libm.acoshf(x)
}

// asin returns the arcsine of x, in radians.
pub fn asin(x f32) f32 {
	return libm.asinf(x)
}

// asinh returns the inverse hyperbolic sine of x.
pub fn asinh(x f32) f32 {
	return libm.asinhf(x)
}

// atan returns the arctangent of x, in radians.
pub fn atan(x f32) f32 {
	return libm.atanf(x)
}

// atan2 returns the four-quadrant arctangent of y and x, in radians.
pub fn atan2(y f32, x f32) f32 {
	return libm.atan2f(y, x)
}

// atanh returns the inverse hyperbolic tangent of x.
pub fn atanh(x f32) f32 {
	return libm.atanhf(x)
}

// cbrt returns the cube root of x.
pub fn cbrt(x f32) f32 {
	return libm.cbrtf(x)
}

// ceil returns the smallest integer value not below x.
pub fn ceil(x f32) f32 {
	return libm.ceilf(x)
}

// copysign returns x with the sign of y.
pub fn copysign(x f32, y f32) f32 {
	return libm.copysignf(x, y)
}

// cos returns the cosine of x (radians).
pub fn cos(x f32) f32 {
	return libm.cosf(x)
}

// cosh returns the hyperbolic cosine of x.
pub fn cosh(x f32) f32 {
	return libm.coshf(x)
}

// exp returns e^x.
pub fn exp(x f32) f32 {
	return libm.expf(x)
}

// exp2 returns 2^x.
pub fn exp2(x f32) f32 {
	return libm.exp2f(x)
}

// exp_m1 returns e^x − 1, accurate near zero.
pub fn exp_m1(x f32) f32 {
	return libm.expm1f(x)
}

// floor returns the largest integer value not above x.
pub fn floor(x f32) f32 {
	return libm.floorf(x)
}

// hypot returns sqrt(x² + y²) without undue overflow.
pub fn hypot(x f32, y f32) f32 {
	return libm.hypotf(x, y)
}

// ln returns the natural logarithm of x.
pub fn ln(x f32) f32 {
	return libm.logf(x)
}

// ln_1p returns ln(1 + x), accurate near zero.
pub fn ln_1p(x f32) f32 {
	return libm.log1pf(x)
}

// log10 returns the base-10 logarithm of x.
pub fn log10(x f32) f32 {
	return libm.log10f(x)
}

// log2 returns the base-2 logarithm of x.
pub fn log2(x f32) f32 {
	return libm.log2f(x)
}

// powf returns x^y.
pub fn powf(x f32, y f32) f32 {
	return libm.powf(x, y)
}

// round rounds half away from zero.
pub fn round(x f32) f32 {
	return libm.roundf(x)
}

// sin returns the sine of x (radians).
pub fn sin(x f32) f32 {
	return libm.sinf(x)
}

// sinh returns the hyperbolic sine of x.
pub fn sinh(x f32) f32 {
	return libm.sinhf(x)
}

// sqrt returns the square root of x.
pub fn sqrt(x f32) f32 {
	return libm.sqrtf(x)
}

// tan returns the tangent of x (radians).
pub fn tan(x f32) f32 {
	return libm.tanf(x)
}

// tanh returns the hyperbolic tangent of x.
pub fn tanh(x f32) f32 {
	return libm.tanhf(x)
}

// fract returns the fractional part, `x - trunc(x)` (Rust's `f32::fract`;
// negative for negative x).
pub fn fract(x f32) f32 {
	return x - libm.truncf(x)
}

// rem_euclid returns the least non-negative remainder of x / y (Rust's
// `f32::rem_euclid`).
pub fn rem_euclid(x f32, y f32) f32 {
	r := libm.fmodf(x, y)
	return if r < 0 { r + libm.fabsf(y) } else { r }
}

// sin_cos returns the sine and cosine of x (radians).
pub fn sin_cos(x f32) (f32, f32) {
	return libm.sincosf(x)
}

// squared returns x * x (Bevy's `FloatPow`).
pub fn squared(x f32) f32 {
	return x * x
}

// cubed returns x * x * x (Bevy's `FloatPow`).
pub fn cubed(x f32) f32 {
	return x * x * x
}
