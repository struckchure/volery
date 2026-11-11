// Bevy 0.20's isometries (bevy_math/src/isometry.rs): rigid motions, a
// rotation followed by a translation, in two and three dimensions.
// Conventions: math/README.md.
module math

// Isometry2d is a 2D rotation followed by a translation (Bevy's
// `Isometry2d`). The V zero value is not a rotation; use
// `isometry2d_identity`.
pub struct Isometry2d {
pub mut:
	rotation    Rot2
	translation Vec2
}

// Isometry3d is a 3D rotation followed by a translation (Bevy's
// `Isometry3d`). The V zero value is not a rotation; use
// `isometry3d_identity`.
pub struct Isometry3d {
pub mut:
	rotation    Quat
	translation Vec3A
}

// isometry2d_identity is the identity isometry: no rotation, no translation.
pub const isometry2d_identity = Isometry2d{
	rotation:    rot2_identity
	translation: vec2_zero
}

// isometry3d_identity is the identity isometry: no rotation, no translation.
pub const isometry3d_identity = Isometry3d{
	rotation:    quat_identity
	translation: vec3a_zero
}

// --- Isometry2d ----------------------------------------------------------------

// isometry2d creates a 2D isometry from a translation and a rotation (Bevy's
// `Isometry2d::new`).
pub fn isometry2d(translation Vec2, rotation Rot2) Isometry2d {
	return Isometry2d{
		rotation:    rotation
		translation: translation
	}
}

// isometry2d_from_rotation creates a 2D isometry from a rotation alone
// (Bevy's `from_rotation` and `From<Rot2>`).
pub fn isometry2d_from_rotation(rotation Rot2) Isometry2d {
	return Isometry2d{
		rotation:    rotation
		translation: vec2_zero
	}
}

// isometry2d_from_translation creates a 2D isometry from a translation alone
// (Bevy's `from_translation` and `From<Vec2>`).
pub fn isometry2d_from_translation(translation Vec2) Isometry2d {
	return Isometry2d{
		rotation:    rot2_identity
		translation: translation
	}
}

// isometry2d_from_xy creates a 2D isometry translating by (x, y).
pub fn isometry2d_from_xy(x f32, y f32) Isometry2d {
	return Isometry2d{
		rotation:    rot2_identity
		translation: Vec2{x, y}
	}
}

// inverse returns the inverse isometry.
pub fn (iso Isometry2d) inverse() Isometry2d {
	inv_rot := iso.rotation.inverse()
	return Isometry2d{
		rotation:    inv_rot
		translation: inv_rot.mul_vec2(iso.translation.neg())
	}
}

// inverse_mul returns `iso.inverse() * rhs`, computed more cheaply.
pub fn (iso Isometry2d) inverse_mul(rhs Isometry2d) Isometry2d {
	inv_rot := iso.rotation.inverse()
	delta_translation := rhs.translation - iso.translation
	return isometry2d(inv_rot.mul_vec2(delta_translation), inv_rot * rhs.rotation)
}

// transform_point rotates and then translates `point`.
pub fn (iso Isometry2d) transform_point(point Vec2) Vec2 {
	return iso.rotation.mul_vec2(point) + iso.translation
}

// inverse_transform_point applies the inverse isometry to `point`.
pub fn (iso Isometry2d) inverse_transform_point(point Vec2) Vec2 {
	return iso.rotation.inverse().mul_vec2(point - iso.translation)
}

// * composes two isometries: `rhs` first, then `a`.
pub fn (a Isometry2d) * (rhs Isometry2d) Isometry2d {
	return Isometry2d{
		rotation:    a.rotation * rhs.rotation
		translation: a.rotation.mul_vec2(rhs.translation) + a.translation
	}
}

// mul_vec2 is Bevy's `Isometry2d * Vec2`: `transform_point`.
pub fn (iso Isometry2d) mul_vec2(point Vec2) Vec2 {
	return iso.transform_point(point)
}

// mul_dir2 is Bevy's `Isometry2d * Dir2`: the rotation alone.
pub fn (iso Isometry2d) mul_dir2(dir Dir2) Dir2 {
	return iso.rotation.mul_dir2(dir)
}

// to_affine2 converts to an `Affine2` (Bevy's `From<Isometry2d> for Affine2`).
pub fn (iso Isometry2d) to_affine2() Affine2 {
	return Affine2{
		matrix2:     iso.rotation.to_mat2()
		translation: iso.translation
	}
}

// --- Isometry3d ----------------------------------------------------------------

// isometry3d creates a 3D isometry from a translation and a rotation (Bevy's
// `Isometry3d::new`, which takes anything convertible to `Vec3A`; pass a
// `Vec3` as `v.to_vec3a()`).
pub fn isometry3d(translation Vec3A, rotation Quat) Isometry3d {
	return Isometry3d{
		rotation:    rotation
		translation: translation
	}
}

// isometry3d_from_rotation creates a 3D isometry from a rotation alone
// (Bevy's `from_rotation` and `From<Quat>`).
pub fn isometry3d_from_rotation(rotation Quat) Isometry3d {
	return Isometry3d{
		rotation:    rotation
		translation: vec3a_zero
	}
}

// isometry3d_from_translation creates a 3D isometry from a translation alone
// (Bevy's `from_translation`, `From<Vec3A>` and, with `v.to_vec3a()`,
// `From<Vec3>`).
pub fn isometry3d_from_translation(translation Vec3A) Isometry3d {
	return Isometry3d{
		rotation:    quat_identity
		translation: translation
	}
}

// isometry3d_from_xyz creates a 3D isometry translating by (x, y, z).
pub fn isometry3d_from_xyz(x f32, y f32, z f32) Isometry3d {
	return Isometry3d{
		rotation:    quat_identity
		translation: vec3a(x, y, z)
	}
}

// inverse returns the inverse isometry.
pub fn (iso Isometry3d) inverse() Isometry3d {
	inv_rot := iso.rotation.inverse()
	return Isometry3d{
		rotation:    inv_rot
		translation: inv_rot.mul_vec3a(iso.translation.neg())
	}
}

// inverse_mul returns `iso.inverse() * rhs`, computed more cheaply.
pub fn (iso Isometry3d) inverse_mul(rhs Isometry3d) Isometry3d {
	inv_rot := iso.rotation.inverse()
	delta_translation := rhs.translation - iso.translation
	return isometry3d(inv_rot.mul_vec3a(delta_translation), inv_rot * rhs.rotation)
}

// transform_point rotates and then translates `point`.
pub fn (iso Isometry3d) transform_point(point Vec3A) Vec3A {
	return iso.rotation.mul_vec3a(point) + iso.translation
}

// inverse_transform_point applies the inverse isometry to `point`.
pub fn (iso Isometry3d) inverse_transform_point(point Vec3A) Vec3A {
	return iso.rotation.inverse().mul_vec3a(point - iso.translation)
}

// * composes two isometries: `rhs` first, then `a`.
pub fn (a Isometry3d) * (rhs Isometry3d) Isometry3d {
	return Isometry3d{
		rotation:    a.rotation * rhs.rotation
		translation: a.rotation.mul_vec3a(rhs.translation) + a.translation
	}
}

// mul_vec3a is Bevy's `Isometry3d * Vec3A`: `transform_point`.
pub fn (iso Isometry3d) mul_vec3a(point Vec3A) Vec3A {
	return iso.transform_point(point)
}

// mul_vec3 is Bevy's `Isometry3d * Vec3`: `transform_point` through `Vec3A`.
pub fn (iso Isometry3d) mul_vec3(point Vec3) Vec3 {
	return iso.transform_point(point.to_vec3a()).to_vec3()
}

// mul_dir3 is Bevy's `Isometry3d * Dir3`: the rotation alone.
pub fn (iso Isometry3d) mul_dir3(dir Dir3) Dir3 {
	return iso.rotation.mul_dir3(dir)
}

// to_affine3 converts to an `Affine3` (Bevy's `From<Isometry3d> for Affine3`).
pub fn (iso Isometry3d) to_affine3() Affine3 {
	return Affine3{
		matrix3:     mat3_from_quat(iso.rotation)
		translation: iso.translation.to_vec3()
	}
}

// to_affine3a converts to an `Affine3A` (Bevy's `From<Isometry3d> for
// Affine3A`).
pub fn (iso Isometry3d) to_affine3a() Affine3A {
	return Affine3A{
		matrix3:     mat3a_from_quat(iso.rotation)
		translation: iso.translation
	}
}

// str formats as `Isometry2d { rotation: …, translation: … }`.
pub fn (iso Isometry2d) str() string {
	return 'Isometry2d { rotation: ${iso.rotation}, translation: ${iso.translation} }'
}

// str formats as `Isometry3d { rotation: …, translation: … }`.
pub fn (iso Isometry3d) str() string {
	return 'Isometry3d { rotation: ${iso.rotation}, translation: ${iso.translation} }'
}
