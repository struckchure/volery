// Bevy 0.20's isometry tests (bevy_math/src/isometry.rs:593-688), same names
// and values. `assert_abs_diff_eq!` is approx's `abs_diff_eq` with
// f32::EPSILON, applied as Bevy's `AbsDiffEq` impls do: to the rotation
// (`Rot2`'s cos and sin, `Quat`'s four components) and to the translation.
module math

const iso_frac_pi_2 = f32(1.57079632679489661923132169163975144)
const iso_frac_pi_3 = f32(1.04719755119659774615421446109316763)

fn iso_eq_f32(a f32, b f32) bool {
	return s_abs(a - b) <= f32_epsilon
}

fn iso2_abs_diff_eq(a Isometry2d, b Isometry2d) bool {
	return iso_eq_f32(a.rotation.cos, b.rotation.cos) && iso_eq_f32(a.rotation.sin, b.rotation.sin)
		&& a.translation.abs_diff_eq(b.translation, f32_epsilon)
}

fn iso3_abs_diff_eq(a Isometry3d, b Isometry3d) bool {
	return a.rotation.abs_diff_eq(b.rotation, f32_epsilon)
		&& a.translation.abs_diff_eq(b.translation, f32_epsilon)
}

// isometry.rs:600
fn test_mul_2d() {
	iso1 := isometry2d(vec2(1.0, 0.0), rot2_frac_pi_2)
	iso2 := isometry2d(vec2(0.0, 1.0), rot2_frac_pi_2)
	expected := isometry2d(vec2(0.0, 0.0), rot2_pi)
	assert iso2_abs_diff_eq(iso1 * iso2, expected)
}

// isometry.rs:608
fn test_inverse_mul_2d() {
	iso1 := isometry2d(vec2(1.0, 0.0), rot2_frac_pi_2)
	iso2 := isometry2d(vec2(0.0, 0.0), rot2_pi)
	expected := isometry2d(vec2(0.0, 1.0), rot2_frac_pi_2)
	assert iso2_abs_diff_eq(iso1.inverse_mul(iso2), expected)
}

// isometry.rs:616
fn test_mul_3d() {
	iso1 := isometry3d(vec3(1.0, 0.0, 0.0).to_vec3a(), quat_from_rotation_x(iso_frac_pi_2))
	iso2 := isometry3d(vec3(0.0, 1.0, 0.0).to_vec3a(), quat_identity)
	expected := isometry3d(vec3(1.0, 0.0, 1.0).to_vec3a(), quat_from_rotation_x(iso_frac_pi_2))
	assert iso3_abs_diff_eq(iso1 * iso2, expected)
}

// isometry.rs:624
fn test_inverse_mul_3d() {
	iso1 := isometry3d(vec3(1.0, 0.0, 0.0).to_vec3a(), quat_from_rotation_x(iso_frac_pi_2))
	iso2 := isometry3d(vec3(1.0, 0.0, 1.0).to_vec3a(), quat_from_rotation_x(iso_frac_pi_2))
	expected := isometry3d(vec3(0.0, 1.0, 0.0).to_vec3a(), quat_identity)
	assert iso3_abs_diff_eq(iso1.inverse_mul(iso2), expected)
}

// isometry.rs:632
fn test_identity_2d() {
	iso := isometry2d(vec2(-1.0, -0.5), rot2_degrees(75.0))
	assert iso2_abs_diff_eq(isometry2d_identity * iso, iso)
	assert iso2_abs_diff_eq(iso * isometry2d_identity, iso)
}

// isometry.rs:639
fn test_identity_3d() {
	iso := isometry3d(vec3(-1.0, 2.5, 3.3).to_vec3a(), quat_from_rotation_z(iso_frac_pi_3))
	assert iso3_abs_diff_eq(isometry3d_identity * iso, iso)
	assert iso3_abs_diff_eq(iso * isometry3d_identity, iso)
}

// isometry.rs:646
fn test_inverse_2d() {
	iso := isometry2d(vec2(-1.0, -0.5), rot2_degrees(75.0))
	inv := iso.inverse()
	assert iso2_abs_diff_eq(iso * inv, isometry2d_identity)
	assert iso2_abs_diff_eq(inv * iso, isometry2d_identity)
}

// isometry.rs:654
fn test_inverse_3d() {
	iso := isometry3d(vec3(-1.0, 2.5, 3.3).to_vec3a(), quat_from_rotation_z(iso_frac_pi_3))
	inv := iso.inverse()
	assert iso3_abs_diff_eq(iso * inv, isometry3d_identity)
	assert iso3_abs_diff_eq(inv * iso, isometry3d_identity)
}

// isometry.rs:662
fn test_transform_2d() {
	iso := isometry2d(vec2(0.5, -0.5), rot2_frac_pi_2)
	point := vec2(1.0, 1.0)
	assert vec2(-0.5, 0.5).abs_diff_eq(iso.mul_vec2(point), f32_epsilon)
}

// isometry.rs:669
fn test_inverse_transform_2d() {
	iso := isometry2d(vec2(0.5, -0.5), rot2_frac_pi_2)
	point := vec2(-0.5, 0.5)
	assert vec2(1.0, 1.0).abs_diff_eq(iso.inverse_transform_point(point), f32_epsilon)
}

// isometry.rs:676
fn test_transform_3d() {
	iso := isometry3d(vec3(1.0, 0.0, 0.0).to_vec3a(), quat_from_rotation_y(iso_frac_pi_2))
	point := vec3(1.0, 1.0, 1.0)
	assert vec3(2.0, 1.0, -1.0).abs_diff_eq(iso.mul_vec3(point), f32_epsilon)
}

// isometry.rs:683
fn test_inverse_transform_3d() {
	iso := isometry3d(vec3(1.0, 0.0, 0.0).to_vec3a(), quat_from_rotation_y(iso_frac_pi_2))
	point := vec3(2.0, 1.0, -1.0)
	assert vec3a(1.0, 1.0, 1.0).abs_diff_eq(iso.inverse_transform_point(point.to_vec3a()),
		f32_epsilon)
}

// Not in Bevy: the constructors, the conversions to affines (Bevy's `From`
// impls, isometry.rs:228-236 and 489-509) and the `Mul<Dir>` / `Mul<Vec3A>`
// forms agree with the transforms.
fn test_isometry_constructors_and_conversions() {
	assert isometry2d_from_xy(1, 2) == isometry2d(vec2(1, 2), rot2_identity)
	assert isometry2d_from_rotation(rot2_pi).translation == vec2_zero
	assert isometry2d_from_translation(vec2(3, 4)).rotation == rot2_identity
	assert isometry3d_from_xyz(1, 2, 3) == isometry3d(vec3a(1, 2, 3), quat_identity)
	assert isometry3d_from_rotation(quat_from_rotation_x(1)).translation == vec3a_zero
	assert isometry3d_from_translation(vec3a(5, 6, 7)).rotation == quat_identity

	iso2 := isometry2d(vec2(0.5, -0.5), rot2_degrees(30))
	p2 := vec2(1.5, -2)
	assert iso2.to_affine2().transform_point2(p2).abs_diff_eq(iso2.transform_point(p2),
		1e-6)
	d2 := dir2(vec2(1, 1)) or { panic(err) }
	assert iso2.mul_dir2(d2).Vec2.abs_diff_eq(iso2.rotation.mul_vec2(d2.Vec2), 1e-6)

	iso3 := isometry3d(vec3a(1, -2, 3), quat_from_rotation_y(0.7))
	p3 := vec3a(0.25, 2, -1)
	assert iso3.to_affine3a().transform_point3a(p3).abs_diff_eq(iso3.transform_point(p3),
		1e-5)
	assert iso3.to_affine3().transform_point3(p3.to_vec3()).abs_diff_eq(iso3.mul_vec3(p3.to_vec3()),
		1e-5)
	assert iso3.mul_vec3a(p3) == iso3.transform_point(p3)
	d3 := dir3(vec3(0, 0, 1)) or { panic(err) }
	assert iso3.mul_dir3(d3).Vec3.abs_diff_eq(iso3.rotation.mul_vec3(d3.Vec3), 1e-6)
	assert iso3.inverse_transform_point(iso3.transform_point(p3)).abs_diff_eq(p3, 1e-5)
}
