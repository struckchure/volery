// glam 0.33's `Affine3A` (src/f32/affine3a.rs): a 3D affine transform of a
// `Mat3A` linear part and a `Vec3A` translation, 64 bytes and 16-byte aligned.
// glam's `Affine3A` computes exactly as `Affine3` does (the two files differ
// only in their vector types; `transform_point3a` is `transform_point3`'s
// left-to-right sum), so the methods forward to `Affine3T[f32]` through
// by-value conversions (README, T4 convention). The forwarding methods below
// the marker are generated from affine3.v's signatures (README, T4c).
module math

// Affine3A is glam's 16-byte-aligned f32 3D affine transform.
@[aligned: 16]
pub struct Affine3A {
pub mut:
	matrix3     Mat3A
	translation Vec3A
}

fn (a Affine3A) t() Affine3T[f32] {
	return Affine3T[f32]{a.matrix3.t(), a.translation.t()}
}

fn affine3a_from_t(a Affine3T[f32]) Affine3A {
	return Affine3A{mat3a_from_t(a.matrix3), vec3a_from_t(a.translation)}
}

// to_affine3 converts to the packed f32 Affine3 (glam's `Affine3::from(Affine3A)`).
pub fn (a Affine3A) to_affine3() Affine3 {
	return a.t()
}

// to_affine3a converts an Affine3 to the SIMD-layout Affine3A (glam's
// `Affine3A::from(Affine3)`); f32 only, like glam's.
pub fn (a Affine3T[T]) to_affine3a() Affine3A {
	$if T is f32 {
		return Affine3A{a.matrix3.to_mat3a(), a.translation.to_vec3a()}
	} $else {
		$compile_error('to_affine3a is defined for Affine3 only')
	}
}

// as_affine3a converts to the SIMD-layout f32 Affine3A (glam's
// `DAffine3::as_affine3a`).
pub fn (a Affine3T[T]) as_affine3a() Affine3A {
	return Affine3A{Mat3A{a.matrix3.x_axis.as_vec3a(), a.matrix3.y_axis.as_vec3a(), a.matrix3.z_axis.as_vec3a()}, a.translation.as_vec3a()}
}

// --- constructors (module-level, as for every type) ------------------------

// affine3a_from_cols creates a transform from the four columns of its 4×3
// matrix; `w_axis` is the translation.
pub fn affine3a_from_cols(x_axis Vec3A, y_axis Vec3A, z_axis Vec3A, w_axis Vec3A) Affine3A {
	return Affine3A{mat3a_from_cols(x_axis, y_axis, z_axis), w_axis}
}

// affine3a_from_cols_array creates a transform from twelve elements in
// column-major order.
pub fn affine3a_from_cols_array(m [12]f32) Affine3A {
	return affine3a_from_t(affine3t_from_cols_array[f32](m))
}

// affine3a_from_cols_array_2d creates a transform from four columns.
pub fn affine3a_from_cols_array_2d(m [4][3]f32) Affine3A {
	return affine3a_from_t(affine3t_from_cols_array_2d[f32](m))
}

// affine3a_from_cols_slice creates a transform from the first twelve
// elements in column-major order; panics if there are fewer, as glam does.
pub fn affine3a_from_cols_slice(s []f32) Affine3A {
	return affine3a_from_t(affine3t_from_cols_slice[f32](s))
}

// affine3a_from_scale creates a transform that scales by `scale`.
pub fn affine3a_from_scale(scale Vec3) Affine3A {
	return affine3a_from_t(affine3t_from_scale[f32](scale))
}

// affine3a_from_quat creates a rotation from a unit quaternion.
pub fn affine3a_from_quat(rotation Quat) Affine3A {
	return affine3a_from_t(affine3t_from_quat[f32](rotation.t()))
}

// affine3a_from_axis_angle creates a rotation of `angle` radians around the
// unit `axis`.
pub fn affine3a_from_axis_angle(axis Vec3, angle f32) Affine3A {
	return affine3a_from_t(affine3t_from_axis_angle[f32](axis, angle))
}

// affine3a_from_rotation_x creates a rotation of `angle` radians around x.
pub fn affine3a_from_rotation_x(angle f32) Affine3A {
	return affine3a_from_t(affine3t_from_rotation_x[f32](angle))
}

// affine3a_from_rotation_y creates a rotation of `angle` radians around y.
pub fn affine3a_from_rotation_y(angle f32) Affine3A {
	return affine3a_from_t(affine3t_from_rotation_y[f32](angle))
}

// affine3a_from_rotation_z creates a rotation of `angle` radians around z.
pub fn affine3a_from_rotation_z(angle f32) Affine3A {
	return affine3a_from_t(affine3t_from_rotation_z[f32](angle))
}

// affine3a_from_translation creates a translation.
pub fn affine3a_from_translation(translation Vec3) Affine3A {
	return affine3a_from_t(affine3t_from_translation[f32](translation))
}

// affine3a_from_mat3 creates a transform from the linear part `mat3`
// (rotation, scale, shear) with no translation.
pub fn affine3a_from_mat3(mat3 Mat3) Affine3A {
	return affine3a_from_t(affine3t_from_mat3[f32](mat3))
}

// affine3a_from_mat3_translation creates a transform from a linear part and
// a translation (the linear part applies first).
pub fn affine3a_from_mat3_translation(mat3 Mat3, translation Vec3) Affine3A {
	return affine3a_from_t(affine3t_from_mat3_translation[f32](mat3, translation))
}

// affine3a_from_scale_rotation_translation creates a transform that scales,
// then rotates by the unit `rotation`, then translates.
pub fn affine3a_from_scale_rotation_translation(scale Vec3, rotation Quat, translation Vec3) Affine3A {
	return affine3a_from_t(affine3t_from_scale_rotation_translation[f32](scale, rotation.t(),
		translation))
}

// affine3a_from_rotation_translation creates a transform that rotates by
// the unit `rotation`, then translates.
pub fn affine3a_from_rotation_translation(rotation Quat, translation Vec3) Affine3A {
	return affine3a_from_t(affine3t_from_rotation_translation[f32](rotation.t(), translation))
}

// affine3a_from_mat4 takes the affine part of a Mat4, which must be a 3D
// affine transform (its last row is ignored).
pub fn affine3a_from_mat4(m Mat4) Affine3A {
	return affine3a_from_t(affine3t_from_mat4[f32](m.t()))
}

// affine3a_look_to_lh creates a left-handed view transform at `eye` looking
// in direction `dir` (deprecated in glam 0.33 in favour of the camera module).
pub fn affine3a_look_to_lh(eye Vec3, dir Vec3, up Vec3) Affine3A {
	return affine3a_from_t(affine3t_look_to_lh[f32](eye, dir, up))
}

// affine3a_look_to_rh creates a right-handed view transform at `eye` looking
// in direction `dir` (deprecated in glam 0.33).
pub fn affine3a_look_to_rh(eye Vec3, dir Vec3, up Vec3) Affine3A {
	return affine3a_from_t(affine3t_look_to_rh[f32](eye, dir, up))
}

// affine3a_look_at_lh creates a left-handed view transform at `eye` looking
// at `center` (deprecated in glam 0.33).
pub fn affine3a_look_at_lh(eye Vec3, center Vec3, up Vec3) Affine3A {
	return affine3a_from_t(affine3t_look_at_lh[f32](eye, center, up))
}

// affine3a_look_at_rh creates a right-handed view transform at `eye` looking
// at `center` (deprecated in glam 0.33).
pub fn affine3a_look_at_rh(eye Vec3, center Vec3, up Vec3) Affine3A {
	return affine3a_from_t(affine3t_look_at_rh[f32](eye, center, up))
}

// affine3a_product multiplies all transforms in `xs` in order, starting
// from the identity (glam's `Product`).
pub fn affine3a_product(xs []Affine3A) Affine3A {
	mut acc := affine3a_identity
	for x in xs {
		acc = acc * x
	}
	return acc
}

// mat4_from_affine3a converts an Affine3A to a Mat4 (glam's
// `From<Affine3A> for Mat4`).
pub fn mat4_from_affine3a(a Affine3A) Mat4 {
	return mat4_from_t(mat4t_from_affine3[f32](a.t()))
}

// quat_from_affine3a creates a Quat from the rotation in an Affine3A, which
// must have no scale or shear (glam's `Quat::from_affine3a`).
pub fn quat_from_affine3a(a Affine3A) Quat {
	return quat_from_t(quatt_from_affine3[f32](a.t()))
}

// --- constants -----------------------------------------------------------------

pub const affine3a_zero = Affine3A{mat3a_zero, vec3a_zero}
pub const affine3a_identity = Affine3A{mat3a_identity, vec3a_zero}
pub const affine3a_nan = Affine3A{mat3a_nan, vec3a_nan}

// --- methods whose types differ from Affine3T's ---------------------------------

// x_axis returns the first column of the 4×3 matrix (glam's `a.x_axis`
// through `Deref`); write through `matrix3.x_axis`.
pub fn (a Affine3A) x_axis() Vec3A {
	return a.matrix3.x_axis
}

// y_axis returns the second column (glam's `a.y_axis`).
pub fn (a Affine3A) y_axis() Vec3A {
	return a.matrix3.y_axis
}

// z_axis returns the third column (glam's `a.z_axis`).
pub fn (a Affine3A) z_axis() Vec3A {
	return a.matrix3.z_axis
}

// w_axis returns the fourth column, the translation (glam's `a.w_axis`).
pub fn (a Affine3A) w_axis() Vec3A {
	return a.translation
}

// mul_mat4 is glam's `Affine3A * Mat4`: the transform as a 4×4 matrix times `m`.
pub fn (a Affine3A) mul_mat4(m Mat4) Mat4 {
	return mat4_from_t(a.t().mul_mat4(m.t()))
}

// mul_affine3a is glam's `Mat4 * Affine3A`: the matrix times the transform
// as a 4×4 matrix.
pub fn (m Mat4) mul_affine3a(a Affine3A) Mat4 {
	return mat4_from_t(m.t().mul_affine3(a.t()))
}

// to_scale_rotation_translation decomposes the transform into scale,
// rotation and translation; the determinant must be non-zero (`-d
// volery_math_assert` checks).
pub fn (a Affine3A) to_scale_rotation_translation() (Vec3, Quat, Vec3) {
	s, r, t := a.t().to_scale_rotation_translation()
	return s, quat_from_t(r), t
}

// transform_point3a transforms the point `p` (linear part, then translation).
pub fn (a Affine3A) transform_point3a(p Vec3A) Vec3A {
	return vec3a_from_t(a.t().transform_point3(p.t()))
}

// transform_vector3a transforms the vector `v` (linear part only).
pub fn (a Affine3A) transform_vector3a(v Vec3A) Vec3A {
	return vec3a_from_t(a.t().transform_vector3(v.t()))
}

// str formats like glam's `Display`, one bracket per column:
// `[[1, 2, 3], [4, 5, 6], [7, 8, 9], [10, 11, 12]]`.
pub fn (a Affine3A) str() string {
	return a.t().str()
}

// --- generated: forwarding to Affine3T[f32] ---------------------------------------

// * composes two transforms: `a * b` applies `b` first, then `a`.
pub fn (a Affine3A) * (b Affine3A) Affine3A {
	return affine3a_from_t(a.t() * b.t())
}

// to_cols_array returns the twelve elements in column-major order.
pub fn (a Affine3A) to_cols_array() [12]f32 {
	return a.t().to_cols_array()
}

// to_cols_array_2d returns the four columns.
pub fn (a Affine3A) to_cols_array_2d() [4][3]f32 {
	return a.t().to_cols_array_2d()
}

// write_cols_to_slice writes the twelve elements in column-major order to
// the start of `s`; panics if it is shorter, as glam does.
pub fn (a Affine3A) write_cols_to_slice(mut s []f32) {
	a.t().write_cols_to_slice(mut s)
}

// transform_point3 transforms the point `p` (linear part, then translation).
pub fn (a Affine3A) transform_point3(p Vec3) Vec3 {
	return a.t().transform_point3(p)
}

// transform_vector3 transforms the vector `v` (linear part only).
pub fn (a Affine3A) transform_vector3(v Vec3) Vec3 {
	return a.t().transform_vector3(v)
}

// is_finite reports whether every element is finite.
pub fn (a Affine3A) is_finite() bool {
	return a.t().is_finite()
}

// is_nan reports whether any element is NaN.
pub fn (a Affine3A) is_nan() bool {
	return a.t().is_nan()
}

// abs_diff_eq reports whether every element differs from `b`'s by at most
// `max_abs_diff`.
pub fn (a Affine3A) abs_diff_eq(b Affine3A, max_abs_diff f32) bool {
	return a.t().abs_diff_eq(b.t(), max_abs_diff)
}

// inverse returns the inverse transform; the linear part must be
// invertible (`-d volery_math_assert` checks).
pub fn (a Affine3A) inverse() Affine3A {
	return affine3a_from_t(a.t().inverse())
}

// as_daffine3 converts to DAffine3.
pub fn (a Affine3A) as_daffine3() DAffine3 {
	return a.t().as_daffine3()
}

// str_prec formats with `digits` decimals (glam's `{:.N}`).
pub fn (a Affine3A) str_prec(digits int) string {
	return a.t().str_prec(digits)
}
