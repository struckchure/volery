// volery.pkg.shape: Bevy 0.20's `bevy_shape` (primitives, measurements,
// bounding volumes, casts, sampling). Each primitive is a struct with
// methods; Bevy's traits become methods with the same names. Conventions and
// divergences: shape/README.md.
module shape

import volery.pkg.math.libm

// WindingOrder is the winding order of a set of points (Bevy's `WindingOrder`).
pub enum WindingOrder {
	clockwise
	counter_clockwise
	invalid // could not be computed reliably, e.g. collinear points
}

// Measured2d is a 2D shape with a perimeter and an area (Bevy's
// `Measured2d`); every 2D primitive with measurements satisfies it.
pub interface Measured2d {
	perimeter() f32
	area() f32
}

// Rust's f32 constants (`core::f32::consts`), as f32.
const pi = f32(3.14159265358979323846264338327950288)
const tau = f32(6.28318530717958647692528676655900577)
const frac_pi_2 = f32(1.57079632679489661923132169163975144)
const frac_pi_3 = f32(1.04719755119659774615421446109316763)
const frac_1_sqrt_2 = f32(0.707106781186547524400844362104849039)
const sqrt_2 = f32(1.41421356237309504880168872420969808)
const f32_epsilon = f32(1.1920929e-07)

// rads_per_deg is Rust's `f32::to_radians` constant, `PI / 180.0` in f32.
const rads_per_deg = pi / f32(180)

// to_radians is Rust's `f32::to_radians`.
fn to_radians(degrees f32) f32 {
	return degrees * rads_per_deg
}

// fmax is Rust's `f32::max`: a NaN argument yields the other one.
fn fmax(a f32, b f32) f32 {
	if a != a {
		return b
	}
	if b != b {
		return a
	}
	return if a > b { a } else { b }
}

// is_sign_negative is Rust's `f32::is_sign_negative` (true for -0.0 and
// NaNs with the sign bit set).
fn is_sign_negative(x f32) bool {
	return libm.f32_to_bits(x) >> 31 != 0
}

// Measured3d is a 3D shape with a surface area and a volume (Bevy's
// `Measured3d`); every 3D primitive with measurements satisfies it.
pub interface Measured3d {
	area() f32
	volume() f32
}
