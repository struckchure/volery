// Bevy 0.20's `Rot2` tests (bevy_math/src/rotation2d.rs:543-767).
// `assert_relative_eq!` is approx's `relative_eq` with f32::EPSILON for both
// tolerances unless the test gives `epsilon`; `assert_eq!` is exact.
module math

const frac_pi_2_r2 = f32(1.57079632679489661923132169163975144)
const frac_pi_4_r2 = f32(0.785398163397448309615660845819875721)

fn rel_eq_r2(a f32, b f32, eps f32) bool {
	if a == b {
		return true
	}
	if !s_is_finite(a) || !s_is_finite(b) {
		return false
	}
	diff := s_abs(a - b)
	if diff <= eps {
		return true
	}
	largest := if s_abs(a) > s_abs(b) { s_abs(a) } else { s_abs(b) }
	return diff <= largest * f32_epsilon
}

fn rel_eq_rot(a Rot2, b Rot2, eps f32) bool {
	return rel_eq_r2(a.cos, b.cos, eps) && rel_eq_r2(a.sin, b.sin, eps)
}

fn rel_eq_vec2(a Vec2, b Vec2) bool {
	return rel_eq_r2(a.x, b.x, f32_epsilon) && rel_eq_r2(a.y, b.y, f32_epsilon)
}

// rotation2d.rs:552
fn test_creation() {
	rotation1 := rot2_radians(frac_pi_2_r2)
	rotation2 := rot2_degrees(90.0)
	rotation3 := rot2_from_sin_cos(1.0, 0.0)
	rotation4 := rot2_turn_fraction(0.25)

	// All of them are equal.
	assert rel_eq_r2(rotation1.sin, rotation2.sin, f32_epsilon)
	assert rel_eq_r2(rotation1.cos, rotation2.cos, f32_epsilon)
	assert rel_eq_r2(rotation1.sin, rotation3.sin, f32_epsilon)
	assert rel_eq_r2(rotation1.cos, rotation3.cos, f32_epsilon)
	assert rel_eq_r2(rotation1.sin, rotation4.sin, f32_epsilon)
	assert rel_eq_r2(rotation1.cos, rotation4.cos, f32_epsilon)

	// The rotation is 90 degrees.
	assert rel_eq_r2(rotation1.as_radians(), frac_pi_2_r2, f32_epsilon)
	assert rel_eq_r2(rotation1.as_degrees(), 90.0, f32_epsilon)
	assert rel_eq_r2(rotation1.as_turn_fraction(), 0.25, f32_epsilon)
}

// rotation2d.rs:573
fn test_rotate() {
	rotation := rot2_degrees(90.0)
	assert rel_eq_vec2(rotation.mul_vec2(vec2_x), vec2_y)
	assert rel_eq_vec2(rotation.mul_dir2(dir2_y).Vec2, dir2_neg_x.Vec2)
}

// rotation2d.rs:581
fn test_rotation_range() {
	// The constructors normalise rotations to the `(-180, 180]` range.
	assert rel_eq_rot(rot2_radians(f32(3) * frac_pi_2_r2), rot2_radians(-frac_pi_2_r2),
		f32_epsilon)
	assert rel_eq_rot(rot2_degrees(270.0), rot2_degrees(-90.0), f32_epsilon)
	assert rel_eq_rot(rot2_turn_fraction(0.75), rot2_turn_fraction(-0.25), f32_epsilon)
}

// rotation2d.rs:590
fn test_add() {
	rotation1 := rot2_degrees(90.0)
	rotation2 := rot2_degrees(180.0)
	// 90° + 180° wraps around to -90°.
	assert (rotation1 * rotation2).as_degrees() == -90.0
}

// rotation2d.rs:599
fn test_subtract() {
	rotation1 := rot2_degrees(90.0)
	rotation2 := rot2_degrees(45.0)
	assert rel_eq_r2((rotation1 * rotation2.inverse()).as_degrees(), 45.0, f32_epsilon)
	// Equivalent to the above.
	assert rel_eq_r2(rotation2.angle_to(rotation1), frac_pi_4_r2, f32_epsilon)
}

// rotation2d.rs:610
fn test_length() {
	rotation := Rot2{
		sin: 10.0
		cos: 5.0
	}
	assert rotation.length_squared() == 125.0
	assert rotation.length() == 11.18034
	assert s_abs(rotation.normalize().length() - f32(1)) < 10e-7
}

// rotation2d.rs:622
fn test_is_near_identity() {
	assert !rot2_radians(0.1).is_near_identity()
	assert !rot2_radians(-0.1).is_near_identity()
	assert rot2_radians(0.00001).is_near_identity()
	assert rot2_radians(-0.00001).is_near_identity()
	assert rot2_radians(0.0).is_near_identity()
}

// rotation2d.rs:631
fn test_normalize() {
	rotation := Rot2{
		sin: 10.0
		cos: 5.0
	}
	normalized_rotation := rotation.normalize()
	assert normalized_rotation.sin == 0.89442724
	assert normalized_rotation.cos == 0.44721362
	assert !rotation.is_normalized()
	assert normalized_rotation.is_normalized()
}

// rotation2d.rs:646
fn test_fast_renormalize() {
	rotation := Rot2{
		sin: 1.0
		cos: 0.5
	}
	normalized_rotation := rotation.normalize()

	mut unnormalized_rot := rotation
	mut renormalized_rot := rotation
	mut initially_normalized_rot := normalized_rotation
	mut fully_normalized_rot := normalized_rotation

	// A 64x (= 2⁶) multiple of the rotation.
	for _ in 0 .. 6 {
		unnormalized_rot = unnormalized_rot * unnormalized_rot
		renormalized_rot = renormalized_rot * renormalized_rot
		initially_normalized_rot = initially_normalized_rot * initially_normalized_rot
		fully_normalized_rot = fully_normalized_rot * fully_normalized_rot

		renormalized_rot = renormalized_rot.fast_renormalize()
		fully_normalized_rot = fully_normalized_rot.normalize()
	}

	assert !unnormalized_rot.is_normalized()
	assert renormalized_rot.is_normalized()
	assert fully_normalized_rot.is_normalized()

	assert rel_eq_rot(fully_normalized_rot, renormalized_rot, 0.000001)
	assert rel_eq_rot(fully_normalized_rot, unnormalized_rot.normalize(), 0.000001)
	assert rel_eq_rot(fully_normalized_rot, initially_normalized_rot.normalize(), 0.000001)
}

fn some_rot(r ?Rot2) bool {
	if _ := r {
		return true
	}
	return false
}

// rotation2d.rs:685
fn test_try_normalize() {
	// Valid
	assert some_rot(Rot2{ sin: 10.0, cos: 5.0 }.try_normalize())
	// NaN
	assert !some_rot(Rot2{ sin: f32_nan, cos: 5.0 }.try_normalize())
	// Zero
	assert !some_rot(Rot2{ sin: 0.0, cos: 0.0 }.try_normalize())
	// Non-finite
	assert !some_rot(Rot2{ sin: f32_infinity, cos: 5.0 }.try_normalize())
}

// rotation2d.rs:715
fn test_nlerp() {
	rot1 := rot2_identity
	rot2 := rot2_degrees(135.0)

	assert rot1.nlerp(rot2, f32(1) / f32(3)).as_degrees() == 28.675055
	assert rot1.nlerp(rot2, 0.0).is_near_identity()
	assert rot1.nlerp(rot2, 0.5).as_degrees() == 67.5
	assert rot1.nlerp(rot2, 1.0).as_degrees() == 135.0

	rot3 := rot2_from_sin_cos(0.0, -1.0)

	assert rot1.nlerp(rot3, f32(1) / f32(3)).is_near_identity()
	assert rot1.nlerp(rot3, 0.0).is_near_identity()
	// At 0.5 there is no valid rotation, so the fallback is the original angle.
	assert rot1.nlerp(rot3, 0.5).as_degrees() == 0.0
	assert s_abs(rot1.nlerp(rot3, 1.0).as_degrees()) == 180.0
}

// rotation2d.rs:735
fn test_slerp() {
	rot1 := rot2_identity
	rot2 := rot2_degrees(135.0)

	assert rot1.slerp(rot2, f32(1) / f32(3)).as_degrees() == 45.0
	assert rot1.slerp(rot2, 0.0).is_near_identity()
	assert rot1.slerp(rot2, 0.5).as_degrees() == 67.5
	assert rot1.slerp(rot2, 1.0).as_degrees() == 135.0

	rot3 := rot2_from_sin_cos(0.0, -1.0)

	assert s_abs(rot1.slerp(rot3, f32(1) / f32(3)).as_degrees() - f32(60)) < 10e-6
	assert rot1.slerp(rot3, 0.0).is_near_identity()
	assert rot1.slerp(rot3, 0.5).as_degrees() == 90.0
	assert s_abs(rot1.slerp(rot3, 1.0).as_degrees()) == 180.0
}

// rotation2d.rs:754
fn test_rotation_matrix() {
	rotation := rot2_degrees(90.0)
	matrix := rotation.to_mat2()

	// The matrix is correct.
	assert rel_eq_vec2(matrix.x_axis, vec2_y)
	assert rel_eq_vec2(matrix.y_axis, vec2_neg_x)

	// It rotates vectors correctly.
	assert rel_eq_vec2(matrix.mul_vec2(vec2_x), vec2_y)
	assert rel_eq_vec2(matrix.mul_vec2(vec2_y), vec2_neg_x)
	assert rel_eq_vec2(matrix.mul_vec2(vec2_neg_x), vec2_neg_y)
	assert rel_eq_vec2(matrix.mul_vec2(vec2_neg_y), vec2_x)
}

// Not in Bevy: the constants match their angles, and Bevy's doc examples
// (rotation2d.rs:25-38, 417-421, 455-459).
fn test_constants_and_doc_examples() {
	assert rel_eq_rot(rot2_radians(frac_pi_4_r2), rot2_frac_pi_4, f32_epsilon)
	assert rel_eq_rot(rot2_degrees(60), rot2_frac_pi_3, 1e-7)
	assert rel_eq_rot(rot2_degrees(30), rot2_frac_pi_6, 1e-7)
	assert rel_eq_rot(rot2_degrees(22.5), rot2_frac_pi_8, 1e-7)
	assert rot2_radians(frac_pi_2_r2).as_degrees() == 90.0
	assert rot2_degrees(45.0).as_radians() == frac_pi_4_r2
	assert rel_eq_rot(rot2_radians(frac_pi_2_r2) * rot2_degrees(45.0), rot2_degrees(135.0),
		f32_epsilon)
	assert rel_eq_vec2(rot2_radians(frac_pi_2_r2).mul_vec2(vec2_x), vec2_y)
	r, c := rot2_frac_pi_2.sin_cos()
	assert r == 1 && c == 0
}
