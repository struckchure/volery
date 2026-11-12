// Bevy 0.20's `Rot2` (bevy_math/src/rotation2d.rs): a 2D rotation stored as
// the cosine and sine of its angle, a unit complex number.
module math

// Rust's `core::f32::consts::TAU`.
const tau_f32 = f32(6.28318530717958647692528676655900577)

// Rot2 is a counter-clockwise 2D rotation (Bevy's `Rot2`). Bevy's `Default`
// is the identity; a V zero value `Rot2{}` is not a valid rotation, so use
// `rot2_identity`.
pub struct Rot2 {
pub mut:
	cos f32 // the real part of the unit complex number
	sin f32 // the imaginary part
}

pub const rot2_identity = Rot2{
	cos: 1
	sin: 0
}
pub const rot2_pi = Rot2{
	cos: -1
	sin: 0
}
pub const rot2_frac_pi_2 = Rot2{
	cos: 0
	sin: 1
}
pub const rot2_frac_pi_3 = Rot2{
	cos: 0.5
	sin: 0.866_025_4
}
pub const rot2_frac_pi_4 = Rot2{
	cos: frac_1_sqrt_2_f32
	sin: frac_1_sqrt_2_f32
}
pub const rot2_frac_pi_6 = Rot2{
	cos: 0.866_025_4
	sin: 0.5
}
pub const rot2_frac_pi_8 = Rot2{
	cos: 0.923_879_5
	sin: 0.382_683_43
}

// f32_to_radians is Rust's `f32::to_radians`: `x * (PI / 180)` in f32.
fn f32_to_radians(x f32) f32 {
	pi := f32(3.14159265358979323846264338327950288)
	return x * (pi / f32(180))
}

// f32_to_degrees is Rust's `f32::to_degrees`: `x * 57.29578`.
fn f32_to_degrees(x f32) f32 {
	return x * f32(57.2957795130823208767981548141051703)
}

// rot2_radians creates a rotation from a counter-clockwise angle in radians.
pub fn rot2_radians(radians f32) Rot2 {
	sin, cos := s_sin_cos(radians)
	return rot2_from_sin_cos(sin, cos)
}

// rot2_degrees creates a rotation from a counter-clockwise angle in degrees.
pub fn rot2_degrees(degrees f32) Rot2 {
	return rot2_radians(f32_to_radians(degrees))
}

// rot2_turn_fraction creates a rotation from a fraction of a full turn.
pub fn rot2_turn_fraction(fraction f32) Rot2 {
	return rot2_radians(tau_f32 * fraction)
}

// rot2_from_sin_cos creates a rotation from the sine and cosine of an
// angle; debug builds panic unless `sin² + cos²` is 1 within 2e-4, as
// Bevy's `debug_assert!` does.
pub fn rot2_from_sin_cos(sin f32, cos f32) Rot2 {
	rotation := Rot2{
		cos: cos
		sin: sin
	}
	$if !prod {
		if !rotation.is_normalized() {
			panic('the given sine and cosine produce an invalid rotation')
		}
	}
	return rotation
}

// as_radians returns the angle in radians, in (-π, π].
pub fn (r Rot2) as_radians() f32 {
	return s_atan2(r.sin, r.cos)
}

// as_degrees returns the angle in degrees, in (-180, 180].
pub fn (r Rot2) as_degrees() f32 {
	return f32_to_degrees(r.as_radians())
}

// as_turn_fraction returns the angle as a fraction of a full turn, in (-0.5, 0.5].
pub fn (r Rot2) as_turn_fraction() f32 {
	return r.as_radians() / tau_f32
}

// sin_cos returns the sine and cosine of the angle.
pub fn (r Rot2) sin_cos() (f32, f32) {
	return r.sin, r.cos
}

// length returns the length of the complex number (1 for a valid rotation).
pub fn (r Rot2) length() f32 {
	return vec2(r.sin, r.cos).length()
}

// length_squared returns the squared length of the complex number.
pub fn (r Rot2) length_squared() f32 {
	return vec2(r.sin, r.cos).length_squared()
}

// length_recip returns 1 / length.
pub fn (r Rot2) length_recip() f32 {
	return vec2(r.sin, r.cos).length_recip()
}

// try_normalize returns the rotation scaled to length 1, or none when the
// sine and cosine are both (nearly) zero, NaN or infinite.
pub fn (r Rot2) try_normalize() ?Rot2 {
	recip := r.length_recip()
	if s_is_finite(recip) && recip > 0 {
		return rot2_from_sin_cos(r.sin * recip, r.cos * recip)
	}
	return none
}

// normalize returns the rotation scaled to length 1; debug builds panic
// on a zero, NaN or infinite length.
pub fn (r Rot2) normalize() Rot2 {
	length_recip := r.length_recip()
	return rot2_from_sin_cos(r.sin * length_recip, r.cos * length_recip)
}

// fast_renormalize approximately renormalises a nearly unit rotation.
pub fn (r Rot2) fast_renormalize() Rot2 {
	length_squared := r.length_squared()
	length_recip_approx := f32(0.5) * (f32(3) - length_squared)
	return Rot2{
		sin: r.sin * length_recip_approx
		cos: r.cos * length_recip_approx
	}
}

// is_finite reports whether neither component is infinite or NaN.
pub fn (r Rot2) is_finite() bool {
	return s_is_finite(r.sin) && s_is_finite(r.cos)
}

// is_nan reports whether either component is NaN.
pub fn (r Rot2) is_nan() bool {
	return s_is_nan(r.sin) || s_is_nan(r.cos)
}

// is_normalized reports whether the length is 1 within about 1e-4.
pub fn (r Rot2) is_normalized() bool {
	return s_abs(r.length_squared() - f32(1)) <= f32(2e-4)
}

// is_near_identity reports whether the rotation is within about 0.0028
// radians of the identity (as glam's `Quat::is_near_identity`).
pub fn (r Rot2) is_near_identity() bool {
	threshold_angle_sin := f32(0.000_049_692_047)
	return r.cos > 0 && s_abs(r.sin) < threshold_angle_sin
}

// angle_to returns the angle in radians that turns `r` into `other`.
pub fn (r Rot2) angle_to(other Rot2) f32 {
	return (other * r.inverse()).as_radians()
}

// inverse returns the opposite rotation (the complex conjugate).
pub fn (r Rot2) inverse() Rot2 {
	return Rot2{
		cos: r.cos
		sin: -r.sin
	}
}

// nlerp interpolates the sine and cosine linearly toward `end` and
// normalises; when the angles are opposite and `s = 0.5` no rotation can be
// computed, and `r` is returned.
pub fn (r Rot2) nlerp(end Rot2, s f32) Rot2 {
	l := Rot2{
		sin: lerp(r.sin, end.sin, s)
		cos: lerp(r.cos, end.cos, s)
	}
	return l.try_normalize() or { r }
}

// slerp interpolates toward `end` at a constant angular velocity (Bevy's
// `rotation2d.rs:462`).
pub fn (r Rot2) slerp(end Rot2, s f32) Rot2 {
	return r * rot2_radians(r.angle_to(end) * s)
}

// * composes two rotations (adds their angles).
pub fn (a Rot2) * (b Rot2) Rot2 {
	return Rot2{
		cos: a.cos * b.cos - a.sin * b.sin
		sin: a.sin * b.cos + a.cos * b.sin
	}
}

// mul_vec2 rotates a vector (Bevy's `Rot2 * Vec2`).
pub fn (r Rot2) mul_vec2(v Vec2) Vec2 {
	return vec2(v.x * r.cos - v.y * r.sin, v.x * r.sin + v.y * r.cos)
}

// mul_dir2 rotates a direction (Bevy's `Rot2 * Dir2`); debug builds check
// that the result is still unit length.
pub fn (r Rot2) mul_dir2(d Dir2) Dir2 {
	rotated := r.mul_vec2(d.Vec2)
	assert_is_normalized('`Dir2` is denormalized after rotation.', rotated.length_squared())
	return Dir2{rotated}
}

// to_mat2 returns the rotation matrix (Bevy's `From<Rot2> for Mat2`).
pub fn (r Rot2) to_mat2() Mat2 {
	return mat2_from_cols_array([r.cos, r.sin, -r.sin, r.cos]!)
}
