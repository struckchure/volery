// Approximate comparison for tests, as glam's `assert_approx_eq!` does
// (glam tests/support/macros.rs): |a − b| ≤ eps per component, with eps
// defaulting to the type's machine epsilon.
module math

// f32_epsilon is Rust's `f32::EPSILON`.
pub const f32_epsilon = f32(1.1920929e-07)

// f64_epsilon is Rust's `f64::EPSILON`.
pub const f64_epsilon = 2.220446049250313e-16

fn approx_f32(a f32, b f32, eps f32) bool {
	d := a - b
	return (if d < 0 { -d } else { d }) <= eps
}

fn approx_f64(a f64, b f64, eps f64) bool {
	d := a - b
	return (if d < 0 { -d } else { d }) <= eps
}
