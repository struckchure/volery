// glam 0.33's f32 `Affine2` (src/f32/affine2.rs): a 2D affine transform whose
// linear part is the 16-byte SIMD-layout `Mat2`, so 32 bytes (8 of them
// padding after the translation) and 16-byte aligned, as in glam's SIMD
// builds. glam's f32 `Affine2` computes exactly as `DAffine2` does, so the
// methods forward to `Affine2T[f32]` through by-value conversions (README, T4
// convention). The forwarding methods below the marker are generated from
// affine2.v's signatures (README, T4c).
module math

// Affine2 is glam's 16-byte-aligned f32 2D affine transform.
@[aligned: 16]
pub struct Affine2 {
pub mut:
	matrix2     Mat2
	translation Vec2
}

fn (a Affine2) t() Affine2T[f32] {
	return Affine2T[f32]{a.matrix2.t(), a.translation}
}

fn affine2_from_t(a Affine2T[f32]) Affine2 {
	return Affine2{mat2_from_t(a.matrix2), a.translation}
}

// to_affine2t converts to the generic `Affine2T[f32]`, for generic code;
// `Affine2T[f32].as_affine2()` converts back.
pub fn (a Affine2) to_affine2t() Affine2T[f32] {
	return a.t()
}

// as_affine2 converts to the SIMD-layout f32 Affine2 (glam's
// `DAffine2::as_affine2`).
pub fn (a Affine2T[T]) as_affine2() Affine2 {
	return Affine2{a.matrix2.as_mat2(), a.translation.as_vec2()}
}

// --- constructors (module-level, as for every type) ------------------------

// affine2_from_cols creates a transform from the three columns of its 3×2
// matrix; `z_axis` is the translation.
pub fn affine2_from_cols(x_axis Vec2, y_axis Vec2, z_axis Vec2) Affine2 {
	return Affine2{mat2_from_cols(x_axis, y_axis), z_axis}
}

// affine2_from_cols_array creates a transform from six elements in
// column-major order.
pub fn affine2_from_cols_array(m [6]f32) Affine2 {
	return affine2_from_t(affine2t_from_cols_array[f32](m))
}

// affine2_from_cols_array_2d creates a transform from three columns.
pub fn affine2_from_cols_array_2d(m [3][2]f32) Affine2 {
	return affine2_from_t(affine2t_from_cols_array_2d[f32](m))
}

// affine2_from_cols_slice creates a transform from the first six elements
// in column-major order; panics if there are fewer, as glam does.
pub fn affine2_from_cols_slice(s []f32) Affine2 {
	return affine2_from_t(affine2t_from_cols_slice[f32](s))
}

// affine2_from_scale creates a transform that scales by `scale`.
pub fn affine2_from_scale(scale Vec2) Affine2 {
	return affine2_from_t(affine2t_from_scale[f32](scale))
}

// affine2_from_angle creates a rotation of `angle` radians.
pub fn affine2_from_angle(angle f32) Affine2 {
	return affine2_from_t(affine2t_from_angle[f32](angle))
}

// affine2_from_translation creates a translation.
pub fn affine2_from_translation(translation Vec2) Affine2 {
	return affine2_from_t(affine2t_from_translation[f32](translation))
}

// affine2_from_mat2 creates a transform from the linear part `matrix2` with
// no translation.
pub fn affine2_from_mat2(matrix2 Mat2) Affine2 {
	return Affine2{matrix2, vec2_zero}
}

// affine2_from_mat2_translation creates a transform from a linear part and
// a translation (the linear part applies first).
pub fn affine2_from_mat2_translation(matrix2 Mat2, translation Vec2) Affine2 {
	return Affine2{matrix2, translation}
}

// affine2_from_scale_angle_translation creates a transform that scales,
// then rotates by `angle` radians, then translates.
pub fn affine2_from_scale_angle_translation(scale Vec2, angle f32, translation Vec2) Affine2 {
	return affine2_from_t(affine2t_from_scale_angle_translation[f32](scale, angle, translation))
}

// affine2_from_angle_translation creates a transform that rotates by
// `angle` radians, then translates.
pub fn affine2_from_angle_translation(angle f32, translation Vec2) Affine2 {
	return affine2_from_t(affine2t_from_angle_translation[f32](angle, translation))
}

// affine2_from_mat3 takes the affine part of a Mat3, which must be a 2D
// affine transform (its last row is ignored).
pub fn affine2_from_mat3(m Mat3) Affine2 {
	return affine2_from_t(affine2t_from_mat3[f32](m))
}

// affine2_from_mat3a takes the affine part of a Mat3A (glam's
// `Affine2::from_mat3a`).
pub fn affine2_from_mat3a(m Mat3A) Affine2 {
	return affine2_from_t(affine2t_from_mat3[f32](m.t()))
}

// affine2_product multiplies all transforms in `xs` in order, starting
// from the identity (glam's `Product`).
pub fn affine2_product(xs []Affine2) Affine2 {
	mut acc := affine2_identity
	for x in xs {
		acc = acc * x
	}
	return acc
}

// mat3_from_affine2 converts an Affine2 to a Mat3 (glam's `From<Affine2>
// for Mat3`).
pub fn mat3_from_affine2(a Affine2) Mat3 {
	return mat3t_from_affine2[f32](a.t())
}

// mat3a_from_affine2 converts an Affine2 to a Mat3A (glam's
// `From<Affine2> for Mat3A`).
pub fn mat3a_from_affine2(a Affine2) Mat3A {
	return mat3a_from_t(mat3t_from_affine2[f32](a.t()))
}

// --- constants -----------------------------------------------------------------

pub const affine2_zero = Affine2{mat2_zero, vec2_zero}
pub const affine2_identity = Affine2{mat2_identity, vec2_zero}
pub const affine2_nan = Affine2{mat2_nan, vec2_nan}

// --- methods whose types differ from Affine2T's ---------------------------------

// mul_mat3a is glam's `Affine2 * Mat3A`: the transform as a Mat3A times `m`.
pub fn (a Affine2) mul_mat3a(m Mat3A) Mat3A {
	return mat3a_from_t(a.t().mul_mat3(m.t()))
}

// mul_affine2 is glam's `Mat3A * Affine2`: the matrix times the transform as
// a Mat3A. (`Mat3 * Affine2` is `m.mul_affine2(a.to_affine2t())`.)
pub fn (m Mat3A) mul_affine2(a Affine2) Mat3A {
	return mat3a_from_t(m.t().mul_affine2(a.t()))
}

// str formats like glam's `Display`, one bracket per column:
// `[[1, 2], [3, 4], [5, 6]]`.
pub fn (a Affine2) str() string {
	return a.t().str()
}

// --- generated: forwarding to Affine2T[f32] ---------------------------------------

// * composes two transforms: `a * b` applies `b` first, then `a`.
pub fn (a Affine2) * (b Affine2) Affine2 {
	return affine2_from_t(a.t() * b.t())
}

// mul_mat3 is glam's `Affine2 * Mat3`: the transform as a 3×3 matrix times `m`.
pub fn (a Affine2) mul_mat3(m Mat3) Mat3 {
	return a.t().mul_mat3(m)
}

// x_axis returns the first column of the 3×2 matrix (glam's `a.x_axis`
// through `Deref`); write through `matrix2.x_axis`.
pub fn (a Affine2) x_axis() Vec2 {
	return a.t().x_axis()
}

// y_axis returns the second column (glam's `a.y_axis`).
pub fn (a Affine2) y_axis() Vec2 {
	return a.t().y_axis()
}

// z_axis returns the third column, the translation (glam's `a.z_axis`).
pub fn (a Affine2) z_axis() Vec2 {
	return a.t().z_axis()
}

// to_cols_array returns the six elements in column-major order.
pub fn (a Affine2) to_cols_array() [6]f32 {
	return a.t().to_cols_array()
}

// to_cols_array_2d returns the three columns.
pub fn (a Affine2) to_cols_array_2d() [3][2]f32 {
	return a.t().to_cols_array_2d()
}

// write_cols_to_slice writes the six elements in column-major order to the
// start of `s`; panics if it is shorter, as glam does.
pub fn (a Affine2) write_cols_to_slice(mut s []f32) {
	a.t().write_cols_to_slice(mut s)
}

// to_scale_angle_translation extracts the scale, rotation angle (radians)
// and translation. The determinant must be non-zero (`-d
// volery_math_assert` checks); a negative determinant gives a negative x
// scale.
pub fn (a Affine2) to_scale_angle_translation() (Vec2, f32, Vec2) {
	return a.t().to_scale_angle_translation()
}

// transform_point2 transforms the point `p` (linear part, then translation).
pub fn (a Affine2) transform_point2(p Vec2) Vec2 {
	return a.t().transform_point2(p)
}

// transform_vector2 transforms the vector `v` (linear part only).
pub fn (a Affine2) transform_vector2(v Vec2) Vec2 {
	return a.t().transform_vector2(v)
}

// is_finite reports whether every element is finite.
pub fn (a Affine2) is_finite() bool {
	return a.t().is_finite()
}

// is_nan reports whether any element is NaN.
pub fn (a Affine2) is_nan() bool {
	return a.t().is_nan()
}

// abs_diff_eq reports whether every element differs from `b`'s by at most
// `max_abs_diff`.
pub fn (a Affine2) abs_diff_eq(b Affine2, max_abs_diff f32) bool {
	return a.t().abs_diff_eq(b.t(), max_abs_diff)
}

// inverse returns the inverse transform; the linear part must be
// invertible (`-d volery_math_assert` checks).
pub fn (a Affine2) inverse() Affine2 {
	return affine2_from_t(a.t().inverse())
}

// as_daffine2 converts to DAffine2.
pub fn (a Affine2) as_daffine2() DAffine2 {
	return a.t().as_daffine2()
}

// str_prec formats with `digits` decimals (glam's `{:.N}`).
pub fn (a Affine2) str_prec(digits int) string {
	return a.t().str_prec(digits)
}
