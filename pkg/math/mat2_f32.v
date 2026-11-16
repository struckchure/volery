// glam 0.33's f32 `Mat2` (src/f32/scalar/mat2.rs for the maths): a
// column-major 2×2 f32 matrix with glam's SIMD layout, 16 bytes and 16-byte
// aligned. The methods forward to `Mat2T[f32]` through by-value conversions,
// so the maths has one source (README, T4 convention). The forwarding methods
// below the marker are generated from mat2.v's signatures (README, T4b).
module math

// Mat2 is glam's 16-byte-aligned column-major 2×2 f32 matrix.
@[aligned: 16]
pub struct Mat2 {
pub mut:
	x_axis Vec2
	y_axis Vec2
}

fn (a Mat2) t() Mat2T[f32] {
	return Mat2T[f32]{a.x_axis, a.y_axis}
}

fn mat2_from_t(m Mat2T[f32]) Mat2 {
	return Mat2{m.x_axis, m.y_axis}
}

// to_mat2t converts to the generic `Mat2T[f32]`, for generic code;
// `Mat2T[f32].as_mat2()` converts back.
pub fn (a Mat2) to_mat2t() Mat2T[f32] {
	return a.t()
}

// as_mat2 converts to the SIMD-layout f32 Mat2 (glam's `DMat2::as_mat2`).
pub fn (a Mat2T[T]) as_mat2() Mat2 {
	return Mat2{a.x_axis.as_vec2(), a.y_axis.as_vec2()}
}

// --- constructors (module-level, as for every type) ------------------------

// mat2 creates a matrix from two column vectors.
pub fn mat2(x_axis Vec2, y_axis Vec2) Mat2 {
	return Mat2{x_axis, y_axis}
}

// mat2_from_cols creates a matrix from two column vectors.
pub fn mat2_from_cols(x_axis Vec2, y_axis Vec2) Mat2 {
	return Mat2{x_axis, y_axis}
}

// mat2_from_rows creates a matrix from two row vectors.
pub fn mat2_from_rows(row0 Vec2, row1 Vec2) Mat2 {
	return mat2_from_t(mat2t_from_rows[f32](row0, row1))
}

// mat2_from_cols_array creates a matrix from `[m00, m01, m10, m11]`, column by column.
pub fn mat2_from_cols_array(m [4]f32) Mat2 {
	return mat2_from_t(mat2t_from_cols_array[f32](m))
}

// mat2_from_cols_array_2d creates a matrix from `[[m00, m01], [m10, m11]]`, one array per column.
pub fn mat2_from_cols_array_2d(m [2][2]f32) Mat2 {
	return mat2_from_t(mat2t_from_cols_array_2d[f32](m))
}

// mat2_from_rows_array creates a matrix from `[m00, m10, m01, m11]`, row by row.
pub fn mat2_from_rows_array(m [4]f32) Mat2 {
	return mat2_from_t(mat2t_from_rows_array[f32](m))
}

// mat2_from_diagonal creates a matrix with `diagonal` on the diagonal and zeros elsewhere.
pub fn mat2_from_diagonal(diagonal Vec2) Mat2 {
	return mat2_from_t(mat2t_from_diagonal[f32](diagonal))
}

// mat2_from_scale_angle creates a matrix from a non-uniform `scale` and a rotation by `angle` radians.
pub fn mat2_from_scale_angle(scale Vec2, angle f32) Mat2 {
	return mat2_from_t(mat2t_from_scale_angle[f32](scale, angle))
}

// mat2_from_angle creates a rotation by `angle` radians.
pub fn mat2_from_angle(angle f32) Mat2 {
	return mat2_from_t(mat2t_from_angle[f32](angle))
}

// mat2_from_mat3 takes the upper-left 2×2 of a Mat3.
pub fn mat2_from_mat3(m Mat3) Mat2 {
	return mat2_from_t(mat2t_from_mat3[f32](m))
}

// mat2_from_mat3_minor removes column `i` and row `j` of a Mat3; both must be below 3.
pub fn mat2_from_mat3_minor(m Mat3, i int, j int) Mat2 {
	return mat2_from_t(mat2t_from_mat3_minor[f32](m, i, j))
}

// mat2_from_mat3a takes the upper-left 2×2 of a Mat3A.
pub fn mat2_from_mat3a(m Mat3A) Mat2 {
	return mat2_from_t(mat2t_from_mat3[f32](m.t()))
}

// mat2_from_mat3a_minor removes column `i` and row `j` of a Mat3A; both must be below 3.
pub fn mat2_from_mat3a_minor(m Mat3A, i int, j int) Mat2 {
	return mat2_from_t(mat2t_from_mat3_minor[f32](m.t(), i, j))
}

// mat2_from_cols_slice creates a matrix from the first four elements, column
// by column; panics if there are fewer.
pub fn mat2_from_cols_slice(s []f32) Mat2 {
	return mat2_from_t(mat2t_from_cols_slice[f32](s))
}

// mat2_from_rows_slice creates a matrix from the first four elements, row by
// row; panics if there are fewer.
pub fn mat2_from_rows_slice(s []f32) Mat2 {
	return mat2_from_t(mat2t_from_rows_slice[f32](s))
}

// mat2_sum adds all matrices in `ms` (glam's `Sum`).
pub fn mat2_sum(ms []Mat2) Mat2 {
	mut acc := mat2_zero
	for m in ms {
		acc = acc + m
	}
	return acc
}

// mat2_product multiplies all matrices in `ms` in order (glam's `Product`).
pub fn mat2_product(ms []Mat2) Mat2 {
	mut acc := mat2_identity
	for m in ms {
		acc = acc * m
	}
	return acc
}

// mat3_from_mat2 creates a Mat3 2D affine transform from a Mat2, with no
// translation (glam's `Mat3::from_mat2`).
pub fn mat3_from_mat2(m Mat2) Mat3 {
	return mat3t_from_mat2[f32](m.t())
}

// --- constants -----------------------------------------------------------------

pub const mat2_zero = Mat2{vec2_zero, vec2_zero}
pub const mat2_identity = Mat2{vec2_x, vec2_y}
pub const mat2_nan = Mat2{vec2_nan, vec2_nan}

// --- methods whose types differ from Mat2T's -----------------------------------

// col_mut returns a reference to column `index` (0 or 1); other indices panic.
pub fn (mut a Mat2) col_mut(index int) &Vec2 {
	return match index {
		0 { &a.x_axis }
		1 { &a.y_axis }
		else { panic('index out of bounds') }
	}
}

// set_row sets row `index` (0 or 1); other indices panic.
pub fn (mut a Mat2) set_row(index int, row Vec2) {
	match index {
		0 {
			a.x_axis.x = row.x
			a.y_axis.x = row.y
		}
		1 {
			a.x_axis.y = row.x
			a.y_axis.y = row.y
		}
		else {
			panic('index out of bounds')
		}
	}
}

// str formats like glam's `Display`, one bracket per column: `[[1, 2], [3, 4]]`.
pub fn (a Mat2) str() string {
	return a.t().str()
}

// --- generated: forwarding to Mat2T[f32] -----------------------------------------

// + adds element-wise.
pub fn (a Mat2) + (b Mat2) Mat2 {
	return mat2_from_t(a.t() + b.t())
}

// - subtracts element-wise.
pub fn (a Mat2) - (b Mat2) Mat2 {
	return mat2_from_t(a.t() - b.t())
}

// * is the matrix product.
pub fn (a Mat2) * (b Mat2) Mat2 {
	return mat2_from_t(a.t() * b.t())
}

// neg negates every element (glam's unary `-`).
pub fn (a Mat2) neg() Mat2 {
	return mat2_from_t(a.t().neg())
}

// mul_mat2 is the matrix product `a * b`.
pub fn (a Mat2) mul_mat2(b Mat2) Mat2 {
	return mat2_from_t(a.t().mul_mat2(b.t()))
}

// add_mat2 adds element-wise (`a + b`).
pub fn (a Mat2) add_mat2(b Mat2) Mat2 {
	return mat2_from_t(a.t().add_mat2(b.t()))
}

// sub_mat2 subtracts element-wise (`a - b`).
pub fn (a Mat2) sub_mat2(b Mat2) Mat2 {
	return mat2_from_t(a.t().sub_mat2(b.t()))
}

// mul_vec2 transforms `v` (glam's `m * v`).
pub fn (a Mat2) mul_vec2(v Vec2) Vec2 {
	return a.t().mul_vec2(v)
}

// mul_transpose_vec2 transforms `v` by the transpose (`transpose() * v`).
pub fn (a Mat2) mul_transpose_vec2(v Vec2) Vec2 {
	return a.t().mul_transpose_vec2(v)
}

// mul_scalar multiplies every element by `s` (glam's `m * s`, `s * m`).
pub fn (a Mat2) mul_scalar(s f32) Mat2 {
	return mat2_from_t(a.t().mul_scalar(s))
}

// div_scalar divides every element by `s` (glam's `m / s`).
pub fn (a Mat2) div_scalar(s f32) Mat2 {
	return mat2_from_t(a.t().div_scalar(s))
}

// rdiv_scalar divides `s` by every element (glam's `s / m`).
pub fn (a Mat2) rdiv_scalar(s f32) Mat2 {
	return mat2_from_t(a.t().rdiv_scalar(s))
}

// mul_diagonal_scale scales column i by `scale`'s component i (`m *
// from_diagonal(scale)`).
pub fn (a Mat2) mul_diagonal_scale(scale Vec2) Mat2 {
	return mat2_from_t(a.t().mul_diagonal_scale(scale))
}

// to_cols_array returns the elements in column-major order.
pub fn (a Mat2) to_cols_array() [4]f32 {
	return a.t().to_cols_array()
}

// to_cols_array_2d returns the columns as arrays.
pub fn (a Mat2) to_cols_array_2d() [2][2]f32 {
	return a.t().to_cols_array_2d()
}

// to_rows_array returns the elements in row-major order.
pub fn (a Mat2) to_rows_array() [4]f32 {
	return a.t().to_rows_array()
}

// write_cols_to_slice writes the elements in column-major order to the first
// four elements of `s`; panics if there are fewer.
pub fn (a Mat2) write_cols_to_slice(mut s []f32) {
	a.t().write_cols_to_slice(mut s)
}

// col returns column `index` (0 or 1); other indices panic.
pub fn (a Mat2) col(index int) Vec2 {
	return a.t().col(index)
}

// row returns row `index` (0 or 1); other indices panic.
pub fn (a Mat2) row(index int) Vec2 {
	return a.t().row(index)
}

// diagonal returns the diagonal elements.
pub fn (a Mat2) diagonal() Vec2 {
	return a.t().diagonal()
}

// is_finite reports whether every element is finite.
pub fn (a Mat2) is_finite() bool {
	return a.t().is_finite()
}

// is_nan reports whether any element is NaN.
pub fn (a Mat2) is_nan() bool {
	return a.t().is_nan()
}

// transpose swaps rows and columns.
pub fn (a Mat2) transpose() Mat2 {
	return mat2_from_t(a.t().transpose())
}

// determinant returns the determinant.
pub fn (a Mat2) determinant() f32 {
	return a.t().determinant()
}

// inverse returns the inverse. A non-invertible matrix gives a non-finite
// result (`-d volery_math_assert` asserts).
pub fn (a Mat2) inverse() Mat2 {
	return mat2_from_t(a.t().inverse())
}

// try_inverse returns the inverse, or none if it is not finite.
pub fn (a Mat2) try_inverse() ?Mat2 {
	r := a.t().try_inverse() or { return none }
	return mat2_from_t(r)
}

// inverse_or_zero returns the inverse, or zero if it is not finite.
pub fn (a Mat2) inverse_or_zero() Mat2 {
	return mat2_from_t(a.t().inverse_or_zero())
}

// recip returns 1 / x for every element.
pub fn (a Mat2) recip() Mat2 {
	return mat2_from_t(a.t().recip())
}

// abs returns the absolute value of every element.
pub fn (a Mat2) abs() Mat2 {
	return mat2_from_t(a.t().abs())
}

// abs_diff_eq reports whether every element differs by at most `max_abs_diff`.
pub fn (a Mat2) abs_diff_eq(b Mat2, max_abs_diff f32) bool {
	return a.t().abs_diff_eq(b.t(), max_abs_diff)
}

// as_dmat2 converts to DMat2.
pub fn (a Mat2) as_dmat2() DMat2 {
	return a.t().as_dmat2()
}

// str_prec formats with `digits` decimals (glam's `{:.N}`): `[[1.00, 2.00], [3.00, 4.00]]`.
pub fn (a Mat2) str_prec(digits int) string {
	return a.t().str_prec(digits)
}
