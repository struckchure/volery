// glam 0.33's `Mat3A` (src/f32/scalar/mat3a.rs for the maths): a
// column-major 3×3 f32 matrix whose columns are the 16-byte `Vec3A`, so 48
// bytes and 16-byte aligned. glam's `Mat3A` computes exactly as `Mat3` does
// (its `mul_vec3a` is `Mat3::mul_vec3`'s left-to-right sum), so the methods
// forward to `Mat3T[f32]` through by-value conversions (README, T4
// convention). The forwarding methods below the marker are generated from
// mat3.v's and euler.v's signatures (README, T4b).
module math

// Mat3A is glam's column-major 3×3 f32 matrix with `Vec3A` columns.
@[aligned: 16]
pub struct Mat3A {
pub mut:
	x_axis Vec3A
	y_axis Vec3A
	z_axis Vec3A
}

fn (a Mat3A) t() Mat3T[f32] {
	return Mat3T[f32]{a.x_axis.t(), a.y_axis.t(), a.z_axis.t()}
}

fn mat3a_from_t(m Mat3T[f32]) Mat3A {
	return Mat3A{vec3a_from_t(m.x_axis), vec3a_from_t(m.y_axis), vec3a_from_t(m.z_axis)}
}

// to_mat3 converts to the packed f32 Mat3 (glam's `Mat3::from(Mat3A)`).
pub fn (a Mat3A) to_mat3() Mat3 {
	return a.t()
}

// to_mat3a converts a Mat3 to the SIMD-layout Mat3A (glam's
// `Mat3A::from(Mat3)`); f32 only, like glam's.
pub fn (a Mat3T[T]) to_mat3a() Mat3A {
	$if T is f32 {
		return Mat3A{a.x_axis.to_vec3a(), a.y_axis.to_vec3a(), a.z_axis.to_vec3a()}
	} $else {
		$compile_error('to_mat3a is defined for Mat3 only')
	}
}

// mul_vec3a transforms a Vec3A (glam's `Mat3::mul_vec3a`, `Mat3 * Vec3A`);
// f32 only, like glam's.
pub fn (a Mat3T[T]) mul_vec3a(v Vec3A) Vec3A {
	$if T is f32 {
		return a.mul_vec3(Vec3T[T]{v.x, v.y, v.z}).to_vec3a()
	} $else {
		$compile_error('mul_vec3a is defined for Mat3 only')
	}
}

// --- constructors (module-level, as for every type) ------------------------

// mat3a creates a matrix from three column vectors.
pub fn mat3a(x_axis Vec3A, y_axis Vec3A, z_axis Vec3A) Mat3A {
	return Mat3A{x_axis, y_axis, z_axis}
}

// mat3a_from_cols creates a matrix from three column vectors.
pub fn mat3a_from_cols(x_axis Vec3A, y_axis Vec3A, z_axis Vec3A) Mat3A {
	return Mat3A{x_axis, y_axis, z_axis}
}

// mat3a_from_rows creates a matrix from three row vectors.
pub fn mat3a_from_rows(row0 Vec3A, row1 Vec3A, row2 Vec3A) Mat3A {
	return mat3a_from_t(mat3t_from_rows[f32](row0.t(), row1.t(), row2.t()))
}

// mat3a_from_cols_array creates a matrix from nine elements, column by column.
pub fn mat3a_from_cols_array(m [9]f32) Mat3A {
	return mat3a_from_t(mat3t_from_cols_array[f32](m))
}

// mat3a_from_cols_array_2d creates a matrix from one array per column.
pub fn mat3a_from_cols_array_2d(m [3][3]f32) Mat3A {
	return mat3a_from_t(mat3t_from_cols_array_2d[f32](m))
}

// mat3a_from_rows_array creates a matrix from nine elements, row by row.
pub fn mat3a_from_rows_array(m [9]f32) Mat3A {
	return mat3a_from_t(mat3t_from_rows_array[f32](m))
}

// mat3a_from_diagonal creates a matrix with `diagonal` on the diagonal and zeros elsewhere.
pub fn mat3a_from_diagonal(diagonal Vec3) Mat3A {
	return mat3a_from_t(mat3t_from_diagonal[f32](diagonal))
}

// mat3a_from_mat4 takes the upper-left 3×3 of a Mat4.
pub fn mat3a_from_mat4(m Mat4) Mat3A {
	return mat3a_from_t(mat3t_from_mat4[f32](m.t()))
}

// mat3a_from_mat4_minor removes column `i` and row `j` of a Mat4; both must be below 4.
pub fn mat3a_from_mat4_minor(m Mat4, i int, j int) Mat3A {
	return mat3a_from_t(mat3t_from_mat4_minor[f32](m.t(), i, j))
}

// mat3a_from_quat creates a rotation from a unit quaternion.
pub fn mat3a_from_quat(rotation Quat) Mat3A {
	return mat3a_from_t(mat3t_from_quat[f32](rotation.t()))
}

// mat3a_from_axis_angle creates a rotation of `angle` radians around the unit `axis`.
pub fn mat3a_from_axis_angle(axis Vec3, angle f32) Mat3A {
	return mat3a_from_t(mat3t_from_axis_angle[f32](axis, angle))
}

// mat3a_from_euler creates a rotation from Euler angles `a`, `b`, `c` (radians) applied in `order`.
pub fn mat3a_from_euler(order EulerRot, a f32, b f32, c f32) Mat3A {
	return mat3a_from_t(mat3t_from_euler[f32](order, a, b, c))
}

// mat3a_from_rotation_x creates a rotation of `angle` radians around the x axis.
pub fn mat3a_from_rotation_x(angle f32) Mat3A {
	return mat3a_from_t(mat3t_from_rotation_x[f32](angle))
}

// mat3a_from_rotation_y creates a rotation of `angle` radians around the y axis.
pub fn mat3a_from_rotation_y(angle f32) Mat3A {
	return mat3a_from_t(mat3t_from_rotation_y[f32](angle))
}

// mat3a_from_rotation_z creates a rotation of `angle` radians around the z axis.
pub fn mat3a_from_rotation_z(angle f32) Mat3A {
	return mat3a_from_t(mat3t_from_rotation_z[f32](angle))
}

// mat3a_from_translation creates a 2D affine translation.
pub fn mat3a_from_translation(translation Vec2) Mat3A {
	return mat3a_from_t(mat3t_from_translation[f32](translation))
}

// mat3a_from_angle creates a 2D affine rotation by `angle` radians.
pub fn mat3a_from_angle(angle f32) Mat3A {
	return mat3a_from_t(mat3t_from_angle[f32](angle))
}

// mat3a_from_scale_angle_translation creates a 2D affine transform from
// scale, rotation (radians) and translation.
pub fn mat3a_from_scale_angle_translation(scale Vec2, angle f32, translation Vec2) Mat3A {
	return mat3a_from_t(mat3t_from_scale_angle_translation[f32](scale, angle, translation))
}

// mat3a_from_scale creates a 2D affine non-uniform scale (no zero components).
pub fn mat3a_from_scale(scale Vec2) Mat3A {
	return mat3a_from_t(mat3t_from_scale[f32](scale))
}

// mat3a_from_mat2 creates a 2D affine transform from a Mat2 (no translation).
pub fn mat3a_from_mat2(m Mat2) Mat3A {
	return mat3a_from_t(mat3t_from_mat2[f32](m.t()))
}

// mat3a_from_cols_slice creates a matrix from the first nine elements,
// column by column; panics if there are fewer.
pub fn mat3a_from_cols_slice(s []f32) Mat3A {
	return mat3a_from_t(mat3t_from_cols_slice[f32](s))
}

// mat3a_from_rows_slice creates a matrix from the first nine elements, row
// by row; panics if there are fewer.
pub fn mat3a_from_rows_slice(s []f32) Mat3A {
	return mat3a_from_t(mat3t_from_rows_slice[f32](s))
}

// mat3a_look_to_lh creates a left-handed view rotation looking along the unit `dir`.
pub fn mat3a_look_to_lh(dir Vec3, up Vec3) Mat3A {
	return mat3a_from_t(mat3t_look_to_lh[f32](dir, up))
}

// mat3a_look_to_rh creates a right-handed view rotation looking along the unit `dir`.
pub fn mat3a_look_to_rh(dir Vec3, up Vec3) Mat3A {
	return mat3a_from_t(mat3t_look_to_rh[f32](dir, up))
}

// mat3a_look_at_lh creates a left-handed view rotation looking from `eye` at `center`.
pub fn mat3a_look_at_lh(eye Vec3, center Vec3, up Vec3) Mat3A {
	return mat3a_from_t(mat3t_look_at_lh[f32](eye, center, up))
}

// mat3a_look_at_rh creates a right-handed view rotation looking from `eye` at `center`.
pub fn mat3a_look_at_rh(eye Vec3, center Vec3, up Vec3) Mat3A {
	return mat3a_from_t(mat3t_look_at_rh[f32](eye, center, up))
}

// mat3a_sum adds all matrices in `ms` (glam's `Sum`).
pub fn mat3a_sum(ms []Mat3A) Mat3A {
	mut acc := mat3a_zero
	for m in ms {
		acc = acc + m
	}
	return acc
}

// mat3a_product multiplies all matrices in `ms` in order (glam's `Product`).
pub fn mat3a_product(ms []Mat3A) Mat3A {
	mut acc := mat3a_identity
	for m in ms {
		acc = acc * m
	}
	return acc
}

// --- constants -----------------------------------------------------------------

pub const mat3a_zero = Mat3A{vec3a_zero, vec3a_zero, vec3a_zero}
pub const mat3a_identity = Mat3A{vec3a_x, vec3a_y, vec3a_z}
pub const mat3a_nan = Mat3A{vec3a_nan, vec3a_nan, vec3a_nan}

// --- methods whose types differ from Mat3T's -----------------------------------

// col returns column `index` (0 to 2); other indices panic.
pub fn (a Mat3A) col(index int) Vec3A {
	return match index {
		0 { a.x_axis }
		1 { a.y_axis }
		2 { a.z_axis }
		else { panic('index out of bounds') }
	}
}

// col_mut returns a reference to column `index` (0 to 2); other indices panic.
pub fn (mut a Mat3A) col_mut(index int) &Vec3A {
	return match index {
		0 { &a.x_axis }
		1 { &a.y_axis }
		2 { &a.z_axis }
		else { panic('index out of bounds') }
	}
}

// row returns row `index` (0 to 2); other indices panic.
pub fn (a Mat3A) row(index int) Vec3A {
	return vec3a_from_t(a.t().row(index))
}

// set_row sets row `index` (0 to 2); other indices panic.
pub fn (mut a Mat3A) set_row(index int, row Vec3A) {
	match index {
		0 {
			a.x_axis.x = row.x
			a.y_axis.x = row.y
			a.z_axis.x = row.z
		}
		1 {
			a.x_axis.y = row.x
			a.y_axis.y = row.y
			a.z_axis.y = row.z
		}
		2 {
			a.x_axis.z = row.x
			a.y_axis.z = row.y
			a.z_axis.z = row.z
		}
		else {
			panic('index out of bounds')
		}
	}
}

// diagonal returns the diagonal elements.
pub fn (a Mat3A) diagonal() Vec3A {
	return vec3a_from_t(a.t().diagonal())
}

// mul_vec3a transforms a Vec3A (glam's `Mat3A * Vec3A`).
pub fn (a Mat3A) mul_vec3a(v Vec3A) Vec3A {
	return vec3a_from_t(a.t().mul_vec3(v.t()))
}

// mul_transpose_vec3a transforms a Vec3A by the transpose of the matrix.
pub fn (a Mat3A) mul_transpose_vec3a(v Vec3A) Vec3A {
	return vec3a_from_t(a.t().mul_transpose_vec3(v.t()))
}

// str formats like glam's `Display`, one bracket per column.
pub fn (a Mat3A) str() string {
	return a.t().str()
}

// --- generated: forwarding to Mat3T[f32] -----------------------------------------

// + adds element-wise.
pub fn (a Mat3A) + (b Mat3A) Mat3A {
	return mat3a_from_t(a.t() + b.t())
}

// - subtracts element-wise.
pub fn (a Mat3A) - (b Mat3A) Mat3A {
	return mat3a_from_t(a.t() - b.t())
}

// * is the matrix product.
pub fn (a Mat3A) * (b Mat3A) Mat3A {
	return mat3a_from_t(a.t() * b.t())
}

// neg negates every element (glam's unary `-`).
pub fn (a Mat3A) neg() Mat3A {
	return mat3a_from_t(a.t().neg())
}

// mul_mat3 is the matrix product `a * b`.
pub fn (a Mat3A) mul_mat3(b Mat3A) Mat3A {
	return mat3a_from_t(a.t().mul_mat3(b.t()))
}

// add_mat3 adds element-wise (`a + b`).
pub fn (a Mat3A) add_mat3(b Mat3A) Mat3A {
	return mat3a_from_t(a.t().add_mat3(b.t()))
}

// sub_mat3 subtracts element-wise (`a - b`).
pub fn (a Mat3A) sub_mat3(b Mat3A) Mat3A {
	return mat3a_from_t(a.t().sub_mat3(b.t()))
}

// mul_vec3 transforms `v` (glam's `m * v`).
pub fn (a Mat3A) mul_vec3(v Vec3) Vec3 {
	return a.t().mul_vec3(v)
}

// mul_transpose_vec3 transforms `v` by the transpose (`transpose() * v`).
pub fn (a Mat3A) mul_transpose_vec3(v Vec3) Vec3 {
	return a.t().mul_transpose_vec3(v)
}

// mul_scalar multiplies every element by `s` (glam's `m * s`, `s * m`).
pub fn (a Mat3A) mul_scalar(s f32) Mat3A {
	return mat3a_from_t(a.t().mul_scalar(s))
}

// div_scalar divides every element by `s` (glam's `m / s`).
pub fn (a Mat3A) div_scalar(s f32) Mat3A {
	return mat3a_from_t(a.t().div_scalar(s))
}

// rdiv_scalar divides `s` by every element (glam's `s / m`).
pub fn (a Mat3A) rdiv_scalar(s f32) Mat3A {
	return mat3a_from_t(a.t().rdiv_scalar(s))
}

// mul_diagonal_scale scales column i by `scale`'s component i (`m *
// from_diagonal(scale)`).
pub fn (a Mat3A) mul_diagonal_scale(scale Vec3) Mat3A {
	return mat3a_from_t(a.t().mul_diagonal_scale(scale))
}

// transform_point2 applies the 2D affine transform to the point `p`
// (`-d volery_math_assert` checks that the last row is (0, 0, 1)).
pub fn (a Mat3A) transform_point2(p Vec2) Vec2 {
	return a.t().transform_point2(p)
}

// transform_vector2 applies the 2D affine transform to the vector `v`,
// ignoring the translation.
pub fn (a Mat3A) transform_vector2(v Vec2) Vec2 {
	return a.t().transform_vector2(v)
}

// to_cols_array returns the elements in column-major order.
pub fn (a Mat3A) to_cols_array() [9]f32 {
	return a.t().to_cols_array()
}

// to_cols_array_2d returns the columns as arrays.
pub fn (a Mat3A) to_cols_array_2d() [3][3]f32 {
	return a.t().to_cols_array_2d()
}

// to_rows_array returns the elements in row-major order.
pub fn (a Mat3A) to_rows_array() [9]f32 {
	return a.t().to_rows_array()
}

// write_cols_to_slice writes the elements in column-major order to the first
// nine elements of `s`; panics if there are fewer.
pub fn (a Mat3A) write_cols_to_slice(mut s []f32) {
	a.t().write_cols_to_slice(mut s)
}

// is_finite reports whether every element is finite.
pub fn (a Mat3A) is_finite() bool {
	return a.t().is_finite()
}

// is_nan reports whether any element is NaN.
pub fn (a Mat3A) is_nan() bool {
	return a.t().is_nan()
}

// transpose swaps rows and columns.
pub fn (a Mat3A) transpose() Mat3A {
	return mat3a_from_t(a.t().transpose())
}

// determinant returns the determinant (`x · (y × z)`).
pub fn (a Mat3A) determinant() f32 {
	return a.t().determinant()
}

// inverse returns the inverse. A non-invertible matrix gives a non-finite
// result (`-d volery_math_assert` asserts).
pub fn (a Mat3A) inverse() Mat3A {
	return mat3a_from_t(a.t().inverse())
}

// try_inverse returns the inverse, or none if it is not finite.
pub fn (a Mat3A) try_inverse() ?Mat3A {
	r := a.t().try_inverse() or { return none }
	return mat3a_from_t(r)
}

// inverse_or_zero returns the inverse, or zero if it is not finite.
pub fn (a Mat3A) inverse_or_zero() Mat3A {
	return mat3a_from_t(a.t().inverse_or_zero())
}

// recip returns 1 / x for every element.
pub fn (a Mat3A) recip() Mat3A {
	return mat3a_from_t(a.t().recip())
}

// abs returns the absolute value of every element.
pub fn (a Mat3A) abs() Mat3A {
	return mat3a_from_t(a.t().abs())
}

// abs_diff_eq reports whether every element differs by at most `max_abs_diff`.
pub fn (a Mat3A) abs_diff_eq(b Mat3A, max_abs_diff f32) bool {
	return a.t().abs_diff_eq(b.t(), max_abs_diff)
}

// as_dmat3 converts to DMat3.
pub fn (a Mat3A) as_dmat3() DMat3 {
	return a.t().as_dmat3()
}

// str_prec formats with `digits` decimals (glam's `{:.N}`).
pub fn (a Mat3A) str_prec(digits int) string {
	return a.t().str_prec(digits)
}

// to_euler returns the Euler angles (in radians) of this rotation for the
// sequence `order`; `-d volery_math_assert` checks that the columns are
// normalized.
pub fn (m Mat3A) to_euler(order EulerRot) (f32, f32, f32) {
	return m.t().to_euler(order)
}
