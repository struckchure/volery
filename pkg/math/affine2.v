// 2D affine transforms: glam 0.33's `DAffine2` (src/f64/daffine2.rs) as the
// generic `Affine2T[T]`; `Affine2T[f32]` has the API of glam's f32 `Affine2`
// (src/f32/affine2.rs, the same arithmetic). glam's f32 `Affine2` itself is
// the 16-byte SIMD-layout type in affine2_f32.v (T4c), with `affine2_*`,
// `as_affine2` and the `Mat3A` interop. Conventions: math/README.md.
module math

// Affine2T is glam's 2D affine transform (a 2×2 linear part and a
// translation) over f32 or f64; use the alias `DAffine2`.
pub struct Affine2T[T] {
pub mut:
	matrix2     Mat2T[T]
	translation Vec2T[T]
}

// DAffine2 is glam's `DAffine2` (f64).
pub type DAffine2 = Affine2T[f64]

// --- generic constructors (one per glam associated function) ------------------

// affine2t_identity returns the identity transform (glam's `IDENTITY` and
// `Default`; a V zero value is the zero transform).
pub fn affine2t_identity[T]() Affine2T[T] {
	return Affine2T[T]{mat2t_from_diagonal[T](Vec2T[T]{T(1), T(1)}), Vec2T[T]{}}
}

// affine2t_from_cols creates a transform from the three columns of its 3×2
// matrix; `z_axis` is the translation.
pub fn affine2t_from_cols[T](x_axis Vec2T[T], y_axis Vec2T[T], z_axis Vec2T[T]) Affine2T[T] {
	return Affine2T[T]{mat2t_from_cols[T](x_axis, y_axis), z_axis}
}

// affine2t_from_cols_array creates a transform from six elements in
// column-major order.
pub fn affine2t_from_cols_array[T](m [6]T) Affine2T[T] {
	return Affine2T[T]{mat2t_from_cols_array[T]([m[0], m[1], m[2], m[3]]!), Vec2T[T]{m[4], m[5]}}
}

// affine2t_from_cols_array_2d creates a transform from three columns.
pub fn affine2t_from_cols_array_2d[T](m [3][2]T) Affine2T[T] {
	return Affine2T[T]{mat2t_from_cols[T](Vec2T[T]{m[0][0], m[0][1]}, Vec2T[T]{m[1][0], m[1][1]}), Vec2T[T]{m[2][0], m[2][1]}}
}

// affine2t_from_cols_slice creates a transform from the first six elements
// of `s` in column-major order; panics if there are fewer, as glam does.
pub fn affine2t_from_cols_slice[T](s []T) Affine2T[T] {
	if s.len < 6 {
		panic('from_cols_slice: expected at least 6 elements, got ${s.len}')
	}
	return Affine2T[T]{mat2t_from_cols_slice[T](s[0..4]), Vec2T[T]{s[4], s[5]}}
}

// affine2t_from_scale creates a transform that scales by `scale`.
pub fn affine2t_from_scale[T](scale Vec2T[T]) Affine2T[T] {
	return Affine2T[T]{mat2t_from_diagonal[T](scale), Vec2T[T]{}}
}

// affine2t_from_angle creates a rotation of `angle` radians.
pub fn affine2t_from_angle[T](angle T) Affine2T[T] {
	return Affine2T[T]{mat2t_from_angle[T](angle), Vec2T[T]{}}
}

// affine2t_from_translation creates a translation.
pub fn affine2t_from_translation[T](translation Vec2T[T]) Affine2T[T] {
	return Affine2T[T]{mat2t_from_diagonal[T](Vec2T[T]{T(1), T(1)}), translation}
}

// affine2t_from_mat2 creates a transform from the linear part `matrix2`
// (rotation, scale, shear) with no translation.
pub fn affine2t_from_mat2[T](matrix2 Mat2T[T]) Affine2T[T] {
	return Affine2T[T]{matrix2, Vec2T[T]{}}
}

// affine2t_from_mat2_translation creates a transform from a linear part
// and a translation (the linear part applies first).
pub fn affine2t_from_mat2_translation[T](matrix2 Mat2T[T], translation Vec2T[T]) Affine2T[T] {
	return Affine2T[T]{matrix2, translation}
}

// affine2t_from_scale_angle_translation creates a transform that scales,
// then rotates by `angle` radians, then translates.
pub fn affine2t_from_scale_angle_translation[T](scale Vec2T[T], angle T, translation Vec2T[T]) Affine2T[T] {
	rotation := mat2t_from_angle[T](angle)
	return Affine2T[T]{mat2t_from_cols[T](rotation.x_axis.mul_scalar(scale.x), rotation.y_axis.mul_scalar(scale.y)), translation}
}

// affine2t_from_angle_translation creates a transform that rotates by
// `angle` radians, then translates.
pub fn affine2t_from_angle_translation[T](angle T, translation Vec2T[T]) Affine2T[T] {
	return Affine2T[T]{mat2t_from_angle[T](angle), translation}
}

// affine2t_from_mat3 takes the affine part of `m`, which must be a 2D
// affine transform (its last row is ignored).
pub fn affine2t_from_mat3[T](m Mat3T[T]) Affine2T[T] {
	return Affine2T[T]{mat2t_from_cols[T](m.x_axis.xy(), m.y_axis.xy()), m.z_axis.xy()}
}

// affine2t_product multiplies all transforms in `xs` in order, starting
// from the identity (glam's `Product`).
pub fn affine2t_product[T](xs []Affine2T[T]) Affine2T[T] {
	mut acc := affine2t_identity[T]()
	for x in xs {
		acc = acc * x
	}
	return acc
}

// mat3t_from_affine2 converts to a 3×3 matrix (glam's `From<DAffine2> for
// DMat3`).
pub fn mat3t_from_affine2[T](a Affine2T[T]) Mat3T[T] {
	return Mat3T[T]{a.matrix2.x_axis.extend(T(0)), a.matrix2.y_axis.extend(T(0)), a.translation.extend(T(1))}
}

// --- DAffine2 wrappers and constants -------------------------------------------

// daffine2_from_cols creates a DAffine2 from the three columns of its 3×2 matrix.
pub fn daffine2_from_cols(x_axis DVec2, y_axis DVec2, z_axis DVec2) DAffine2 {
	return affine2t_from_cols[f64](x_axis, y_axis, z_axis)
}

// daffine2_from_cols_array creates a DAffine2 from six column-major elements.
pub fn daffine2_from_cols_array(m [6]f64) DAffine2 {
	return affine2t_from_cols_array[f64](m)
}

// daffine2_from_cols_array_2d creates a DAffine2 from three columns.
pub fn daffine2_from_cols_array_2d(m [3][2]f64) DAffine2 {
	return affine2t_from_cols_array_2d[f64](m)
}

// daffine2_from_cols_slice creates a DAffine2 from the first six elements.
pub fn daffine2_from_cols_slice(s []f64) DAffine2 {
	return affine2t_from_cols_slice[f64](s)
}

// daffine2_from_scale creates a DAffine2 that scales by `scale`.
pub fn daffine2_from_scale(scale DVec2) DAffine2 {
	return affine2t_from_scale[f64](scale)
}

// daffine2_from_angle creates a DAffine2 rotation of `angle` radians.
pub fn daffine2_from_angle(angle f64) DAffine2 {
	return affine2t_from_angle[f64](angle)
}

// daffine2_from_translation creates a DAffine2 translation.
pub fn daffine2_from_translation(translation DVec2) DAffine2 {
	return affine2t_from_translation[f64](translation)
}

// daffine2_from_mat2 creates a DAffine2 from a linear part.
pub fn daffine2_from_mat2(matrix2 DMat2) DAffine2 {
	return affine2t_from_mat2[f64](matrix2)
}

// daffine2_from_mat2_translation creates a DAffine2 from a linear part and
// a translation.
pub fn daffine2_from_mat2_translation(matrix2 DMat2, translation DVec2) DAffine2 {
	return affine2t_from_mat2_translation[f64](matrix2, translation)
}

// daffine2_from_scale_angle_translation creates a DAffine2 that scales,
// rotates, then translates.
pub fn daffine2_from_scale_angle_translation(scale DVec2, angle f64, translation DVec2) DAffine2 {
	return affine2t_from_scale_angle_translation[f64](scale, angle, translation)
}

// daffine2_from_angle_translation creates a DAffine2 that rotates, then
// translates.
pub fn daffine2_from_angle_translation(angle f64, translation DVec2) DAffine2 {
	return affine2t_from_angle_translation[f64](angle, translation)
}

// daffine2_from_mat3 takes the affine part of a DMat3.
pub fn daffine2_from_mat3(m DMat3) DAffine2 {
	return affine2t_from_mat3[f64](m)
}

// dmat3_from_affine2 converts a DAffine2 to a DMat3.
pub fn dmat3_from_affine2(a DAffine2) DMat3 {
	return mat3t_from_affine2[f64](a)
}

pub const daffine2_zero = DAffine2{dmat2_zero, dvec2_zero}
pub const daffine2_identity = DAffine2{dmat2_identity, dvec2_zero}
pub const daffine2_nan = DAffine2{dmat2_nan, dvec2_nan}

// --- operators ------------------------------------------------------------------

// * composes two transforms: `a * b` applies `b` first, then `a`.
pub fn (a Affine2T[T]) * (b Affine2T[T]) Affine2T[T] {
	return Affine2T[T]{a.matrix2 * b.matrix2, a.matrix2.mul_vec2(b.translation) + a.translation}
}

// mul_mat3 is glam's `Affine2 * Mat3`: the transform as a 3×3 matrix times `m`.
pub fn (a Affine2T[T]) mul_mat3(m Mat3T[T]) Mat3T[T] {
	return mat3t_from_affine2[T](a) * m
}

// mul_affine2 is glam's `Mat3 * Affine2`: the matrix times the transform as
// a 3×3 matrix.
pub fn (m Mat3T[T]) mul_affine2(a Affine2T[T]) Mat3T[T] {
	return m * mat3t_from_affine2[T](a)
}

// --- accessors (glam's `Deref` to `Cols3`) ----------------------------------------

// x_axis returns the first column of the 3×2 matrix (glam's `a.x_axis`
// through `Deref`); write through `matrix2.x_axis`.
pub fn (a Affine2T[T]) x_axis() Vec2T[T] {
	return a.matrix2.x_axis
}

// y_axis returns the second column (glam's `a.y_axis`).
pub fn (a Affine2T[T]) y_axis() Vec2T[T] {
	return a.matrix2.y_axis
}

// z_axis returns the third column, the translation (glam's `a.z_axis`).
pub fn (a Affine2T[T]) z_axis() Vec2T[T] {
	return a.translation
}

// --- methods ------------------------------------------------------------------------

// to_cols_array returns the six elements in column-major order.
pub fn (a Affine2T[T]) to_cols_array() [6]T {
	x := a.matrix2.x_axis
	y := a.matrix2.y_axis
	z := a.translation
	return [x.x, x.y, y.x, y.y, z.x, z.y]!
}

// to_cols_array_2d returns the three columns.
pub fn (a Affine2T[T]) to_cols_array_2d() [3][2]T {
	return [a.matrix2.x_axis.to_array(), a.matrix2.y_axis.to_array(), a.translation.to_array()]!
}

// write_cols_to_slice writes the six elements in column-major order to the
// start of `s`; panics if it is shorter, as glam does.
pub fn (a Affine2T[T]) write_cols_to_slice(mut s []T) {
	if s.len < 6 {
		panic('write_cols_to_slice: expected at least 6 elements, got ${s.len}')
	}
	c := a.to_cols_array()
	for i in 0 .. 6 {
		s[i] = c[i]
	}
}

// to_scale_angle_translation extracts the scale, rotation angle (radians)
// and translation. The determinant must be non-zero (`-d
// volery_math_assert` checks); a negative determinant gives a negative x
// scale.
pub fn (a Affine2T[T]) to_scale_angle_translation() (Vec2T[T], T, Vec2T[T]) {
	det := a.matrix2.determinant()
	$if volery_math_assert ? {
		assert det != 0, 'to_scale_angle_translation: determinant is zero'
	}
	scale := Vec2T[T]{a.matrix2.x_axis.length() * s_signum(det), a.matrix2.y_axis.length()}
	$if volery_math_assert ? {
		assert scale.cmpne(Vec2T[T]{}).all(), 'to_scale_angle_translation: zero scale'
	}
	angle := s_atan2(-a.matrix2.y_axis.x, a.matrix2.y_axis.y)
	return scale, angle, a.translation
}

// transform_point2 transforms the point `p` (linear part, then translation).
pub fn (a Affine2T[T]) transform_point2(p Vec2T[T]) Vec2T[T] {
	return a.matrix2.mul_vec2(p) + a.translation
}

// transform_vector2 transforms the vector `v` (linear part only).
pub fn (a Affine2T[T]) transform_vector2(v Vec2T[T]) Vec2T[T] {
	return a.matrix2.mul_vec2(v)
}

// is_finite reports whether every element is finite.
pub fn (a Affine2T[T]) is_finite() bool {
	return a.matrix2.is_finite() && a.translation.is_finite()
}

// is_nan reports whether any element is NaN.
pub fn (a Affine2T[T]) is_nan() bool {
	return a.matrix2.is_nan() || a.translation.is_nan()
}

// abs_diff_eq reports whether every element differs from `b`'s by at most
// `max_abs_diff`.
pub fn (a Affine2T[T]) abs_diff_eq(b Affine2T[T], max_abs_diff T) bool {
	return a.matrix2.abs_diff_eq(b.matrix2, max_abs_diff)
		&& a.translation.abs_diff_eq(b.translation, max_abs_diff)
}

// inverse returns the inverse transform; the linear part must be
// invertible (`-d volery_math_assert` checks, as `Mat2T.inverse` does).
pub fn (a Affine2T[T]) inverse() Affine2T[T] {
	matrix2 := a.matrix2.inverse()
	// Transform the negated translation by the inverse linear part.
	translation := matrix2.mul_vec2(a.translation).neg()
	return Affine2T[T]{matrix2, translation}
}

// as_daffine2 converts to DAffine2.
pub fn (a Affine2T[T]) as_daffine2() DAffine2 {
	return DAffine2{a.matrix2.as_dmat2(), a.translation.as_dvec2()}
}

// --- formatting -------------------------------------------------------------------

// str formats like glam's `Display`, one bracket per column:
// `[[1, 2], [3, 4], [5, 6]]`.
pub fn (a Affine2T[T]) str() string {
	return '[${a.matrix2.x_axis.str()}, ${a.matrix2.y_axis.str()}, ${a.translation.str()}]'
}

// str formats like glam's `Display`: `[[1, 2], [3, 4], [5, 6]]`.
pub fn (a DAffine2) str() string {
	return Affine2T[f64](a).str()
}

// str_prec formats with `digits` decimals (glam's `{:.N}`).
pub fn (a Affine2T[T]) str_prec(digits int) string {
	return '[${a.matrix2.x_axis.str_prec(digits)}, ${a.matrix2.y_axis.str_prec(digits)}, ${a.translation.str_prec(digits)}]'
}
