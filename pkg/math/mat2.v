// 2×2 matrices: glam 0.33's `DMat2` (src/f64/dmat2.rs) as the generic
// `Mat2T[T]`, plus `Mat2T[f32]` with the API of glam's scalar-math `Mat2`
// (src/f32/scalar/mat2.rs; the two files differ only in `Mat3A`). glam's f32
// `Mat2` itself is a 16-byte SIMD-layout type in mat2_f32.v (T4b), with
// `mat2(…)`, the `mat2_*` constructors and constants, `as_mat2`,
// `from_mat3a` and `from_mat3a_minor`. Column-major; conventions:
// math/README.md.
module math

// Mat2T is glam's column-major 2×2 matrix over f32 or f64; use the alias
// `DMat2` (glam's f32 `Mat2` is the SIMD-layout type in mat2_f32.v).
pub struct Mat2T[T] {
pub mut:
	x_axis Vec2T[T]
	y_axis Vec2T[T]
}

// DMat2 is glam's `DMat2` (f64).
pub type DMat2 = Mat2T[f64]

// --- generic constructors (one per glam associated function) ------------------

// mat2t_from_cols creates a matrix from two column vectors.
pub fn mat2t_from_cols[T](x_axis Vec2T[T], y_axis Vec2T[T]) Mat2T[T] {
	return Mat2T[T]{x_axis, y_axis}
}

// mat2t_new creates a matrix from its elements in column-major order
// (glam's private `new`).
fn mat2t_new[T](m00 T, m01 T, m10 T, m11 T) Mat2T[T] {
	return Mat2T[T]{Vec2T[T]{m00, m01}, Vec2T[T]{m10, m11}}
}

// mat2t_from_rows creates a matrix from two row vectors.
pub fn mat2t_from_rows[T](row0 Vec2T[T], row1 Vec2T[T]) Mat2T[T] {
	return mat2t_new[T](row0.x, row1.x, row0.y, row1.y)
}

// mat2t_from_cols_array creates a matrix from four elements in column-major order.
pub fn mat2t_from_cols_array[T](m [4]T) Mat2T[T] {
	return mat2t_new[T](m[0], m[1], m[2], m[3])
}

// mat2t_from_cols_array_2d creates a matrix from two column arrays.
pub fn mat2t_from_cols_array_2d[T](m [2][2]T) Mat2T[T] {
	return Mat2T[T]{Vec2T[T]{m[0][0], m[0][1]}, Vec2T[T]{m[1][0], m[1][1]}}
}

// mat2t_from_rows_array creates a matrix from four elements in row-major order.
pub fn mat2t_from_rows_array[T](m [4]T) Mat2T[T] {
	return mat2t_new[T](m[0], m[2], m[1], m[3])
}

// mat2t_from_diagonal creates a matrix with `diagonal` on the diagonal and
// zeros elsewhere (a scale).
pub fn mat2t_from_diagonal[T](diagonal Vec2T[T]) Mat2T[T] {
	return mat2t_new[T](diagonal.x, T(0), T(0), diagonal.y)
}

// mat2t_from_scale_angle creates a matrix that scales by `scale`, then
// rotates by `angle` radians.
pub fn mat2t_from_scale_angle[T](scale Vec2T[T], angle T) Mat2T[T] {
	sin, cos := s_sin_cos(angle)
	return mat2t_new[T](cos * scale.x, sin * scale.x, -sin * scale.y, cos * scale.y)
}

// mat2t_from_angle creates a rotation by `angle` radians.
pub fn mat2t_from_angle[T](angle T) Mat2T[T] {
	sin, cos := s_sin_cos(angle)
	return mat2t_new[T](cos, sin, -sin, cos)
}

// mat2t_from_mat3 takes the upper-left 2×2 of `m`.
pub fn mat2t_from_mat3[T](m Mat3T[T]) Mat2T[T] {
	return Mat2T[T]{m.x_axis.xy(), m.y_axis.xy()}
}

// mat2t_from_mat3_minor drops column `i` and row `j` of `m`; panics if either
// is above 2.
pub fn mat2t_from_mat3_minor[T](m Mat3T[T], i int, j int) Mat2T[T] {
	return match true {
		i == 0 && j == 0 { Mat2T[T]{m.y_axis.yz(), m.z_axis.yz()} }
		i == 0 && j == 1 { Mat2T[T]{m.y_axis.xz(), m.z_axis.xz()} }
		i == 0 && j == 2 { Mat2T[T]{m.y_axis.xy(), m.z_axis.xy()} }
		i == 1 && j == 0 { Mat2T[T]{m.x_axis.yz(), m.z_axis.yz()} }
		i == 1 && j == 1 { Mat2T[T]{m.x_axis.xz(), m.z_axis.xz()} }
		i == 1 && j == 2 { Mat2T[T]{m.x_axis.xy(), m.z_axis.xy()} }
		i == 2 && j == 0 { Mat2T[T]{m.x_axis.yz(), m.y_axis.yz()} }
		i == 2 && j == 1 { Mat2T[T]{m.x_axis.xz(), m.y_axis.xz()} }
		i == 2 && j == 2 { Mat2T[T]{m.x_axis.xy(), m.y_axis.xy()} }
		else { panic('index out of bounds') }
	}
}

// mat2t_from_cols_slice creates a matrix from the first four elements in
// column-major order; panics if there are fewer, as glam does.
pub fn mat2t_from_cols_slice[T](s []T) Mat2T[T] {
	if s.len < 4 {
		panic('from_cols_slice: expected at least 4 elements, got ${s.len}')
	}
	return mat2t_new[T](s[0], s[1], s[2], s[3])
}

// mat2t_from_rows_slice creates a matrix from the first four elements in
// row-major order; panics if there are fewer.
pub fn mat2t_from_rows_slice[T](s []T) Mat2T[T] {
	if s.len < 4 {
		panic('from_rows_slice: expected at least 4 elements, got ${s.len}')
	}
	return mat2t_new[T](s[0], s[2], s[1], s[3])
}

// mat2t_sum adds all matrices in `ms` (glam's `Sum`).
pub fn mat2t_sum[T](ms []Mat2T[T]) Mat2T[T] {
	mut acc := Mat2T[T]{}
	for m in ms {
		acc = acc + m
	}
	return acc
}

// mat2t_product multiplies all matrices in `ms` in order (glam's `Product`).
pub fn mat2t_product[T](ms []Mat2T[T]) Mat2T[T] {
	mut acc := mat2t_new[T](T(1), T(0), T(0), T(1))
	for m in ms {
		acc = acc * m
	}
	return acc
}

// --- DMat2 constructors and constants ---------------------------------------------

// dmat2 creates a DMat2 from two columns.
pub fn dmat2(x_axis DVec2, y_axis DVec2) DMat2 {
	return DMat2{x_axis, y_axis}
}

// dmat2_from_cols creates a DMat2 from two columns.
pub fn dmat2_from_cols(x_axis DVec2, y_axis DVec2) DMat2 {
	return DMat2{x_axis, y_axis}
}

// dmat2_from_rows creates a DMat2 from two rows.
pub fn dmat2_from_rows(row0 DVec2, row1 DVec2) DMat2 {
	return mat2t_from_rows[f64](row0, row1)
}

// dmat2_from_cols_array creates a DMat2 from elements in column-major order.
pub fn dmat2_from_cols_array(m [4]f64) DMat2 {
	return mat2t_from_cols_array[f64](m)
}

// dmat2_from_cols_array_2d creates a DMat2 from two column arrays.
pub fn dmat2_from_cols_array_2d(m [2][2]f64) DMat2 {
	return mat2t_from_cols_array_2d[f64](m)
}

// dmat2_from_rows_array creates a DMat2 from elements in row-major order.
pub fn dmat2_from_rows_array(m [4]f64) DMat2 {
	return mat2t_from_rows_array[f64](m)
}

// dmat2_from_diagonal creates a diagonal DMat2.
pub fn dmat2_from_diagonal(diagonal DVec2) DMat2 {
	return mat2t_from_diagonal[f64](diagonal)
}

// dmat2_from_scale_angle creates a DMat2 that scales, then rotates by `angle` radians.
pub fn dmat2_from_scale_angle(scale DVec2, angle f64) DMat2 {
	return mat2t_from_scale_angle[f64](scale, angle)
}

// dmat2_from_angle creates a DMat2 rotating by `angle` radians.
pub fn dmat2_from_angle(angle f64) DMat2 {
	return mat2t_from_angle[f64](angle)
}

// dmat2_from_mat3 takes the upper-left 2×2 of a DMat3.
pub fn dmat2_from_mat3(m DMat3) DMat2 {
	return mat2t_from_mat3[f64](m)
}

// dmat2_from_mat3_minor drops column `i` and row `j` of a DMat3.
pub fn dmat2_from_mat3_minor(m DMat3, i int, j int) DMat2 {
	return mat2t_from_mat3_minor[f64](m, i, j)
}

// dmat2_from_cols_slice creates a DMat2 from a column-major slice.
pub fn dmat2_from_cols_slice(s []f64) DMat2 {
	return mat2t_from_cols_slice[f64](s)
}

// dmat2_from_rows_slice creates a DMat2 from a row-major slice.
pub fn dmat2_from_rows_slice(s []f64) DMat2 {
	return mat2t_from_rows_slice[f64](s)
}

pub const dmat2_zero = DMat2{dvec2_zero, dvec2_zero}
pub const dmat2_identity = DMat2{dvec2_x, dvec2_y}
pub const dmat2_nan = DMat2{dvec2_nan, dvec2_nan}

// --- operators --------------------------------------------------------------------

// + adds element-wise.
pub fn (a Mat2T[T]) + (b Mat2T[T]) Mat2T[T] {
	return Mat2T[T]{a.x_axis + b.x_axis, a.y_axis + b.y_axis}
}

// - subtracts element-wise.
pub fn (a Mat2T[T]) - (b Mat2T[T]) Mat2T[T] {
	return Mat2T[T]{a.x_axis - b.x_axis, a.y_axis - b.y_axis}
}

// * is the matrix product.
pub fn (a Mat2T[T]) * (b Mat2T[T]) Mat2T[T] {
	return Mat2T[T]{a.mul_vec2(b.x_axis), a.mul_vec2(b.y_axis)}
}

// neg negates every element (glam's unary `-`).
pub fn (a Mat2T[T]) neg() Mat2T[T] {
	return Mat2T[T]{a.x_axis.neg(), a.y_axis.neg()}
}

// mul_mat2 is the matrix product `a * b`.
pub fn (a Mat2T[T]) mul_mat2(b Mat2T[T]) Mat2T[T] {
	return a * b
}

// add_mat2 adds element-wise (`a + b`).
pub fn (a Mat2T[T]) add_mat2(b Mat2T[T]) Mat2T[T] {
	return a + b
}

// sub_mat2 subtracts element-wise (`a - b`).
pub fn (a Mat2T[T]) sub_mat2(b Mat2T[T]) Mat2T[T] {
	return a - b
}

// mul_vec2 transforms `v` (glam's `m * v`).
pub fn (a Mat2T[T]) mul_vec2(v Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{(a.x_axis.x * v.x) + (a.y_axis.x * v.y), (a.x_axis.y * v.x) + (a.y_axis.y * v.y)}
}

// mul_transpose_vec2 transforms `v` by the transpose (`transpose() * v`).
pub fn (a Mat2T[T]) mul_transpose_vec2(v Vec2T[T]) Vec2T[T] {
	return Vec2T[T]{a.x_axis.dot(v), a.y_axis.dot(v)}
}

// mul_scalar multiplies every element by `s` (glam's `m * s`, `s * m`).
pub fn (a Mat2T[T]) mul_scalar(s T) Mat2T[T] {
	return Mat2T[T]{a.x_axis.mul_scalar(s), a.y_axis.mul_scalar(s)}
}

// div_scalar divides every element by `s` (glam's `m / s`).
pub fn (a Mat2T[T]) div_scalar(s T) Mat2T[T] {
	d := Vec2T[T]{s, s}
	return Mat2T[T]{a.x_axis / d, a.y_axis / d}
}

// rdiv_scalar divides `s` by every element (glam's `s / m`).
pub fn (a Mat2T[T]) rdiv_scalar(s T) Mat2T[T] {
	n := Vec2T[T]{s, s}
	return Mat2T[T]{n / a.x_axis, n / a.y_axis}
}

// mul_diagonal_scale scales column i by `scale`'s component i (`m *
// from_diagonal(scale)`).
pub fn (a Mat2T[T]) mul_diagonal_scale(scale Vec2T[T]) Mat2T[T] {
	return Mat2T[T]{a.x_axis.mul_scalar(scale.x), a.y_axis.mul_scalar(scale.y)}
}

// --- accessors --------------------------------------------------------------------

// to_cols_array returns the elements in column-major order.
pub fn (a Mat2T[T]) to_cols_array() [4]T {
	return [a.x_axis.x, a.x_axis.y, a.y_axis.x, a.y_axis.y]!
}

// to_cols_array_2d returns the columns as arrays.
pub fn (a Mat2T[T]) to_cols_array_2d() [2][2]T {
	return [a.x_axis.to_array(), a.y_axis.to_array()]!
}

// to_rows_array returns the elements in row-major order.
pub fn (a Mat2T[T]) to_rows_array() [4]T {
	return [a.x_axis.x, a.y_axis.x, a.x_axis.y, a.y_axis.y]!
}

// write_cols_to_slice writes the elements in column-major order to the first
// four elements of `s`; panics if there are fewer.
pub fn (a Mat2T[T]) write_cols_to_slice(mut s []T) {
	if s.len < 4 {
		panic('write_cols_to_slice: expected at least 4 elements, got ${s.len}')
	}
	s[0] = a.x_axis.x
	s[1] = a.x_axis.y
	s[2] = a.y_axis.x
	s[3] = a.y_axis.y
}

// col returns column `index` (0 or 1); other indices panic.
pub fn (a Mat2T[T]) col(index int) Vec2T[T] {
	return match index {
		0 { a.x_axis }
		1 { a.y_axis }
		else { panic('index out of bounds') }
	}
}

// col_mut returns a reference to column `index` (0 or 1); other indices panic.
pub fn (mut a Mat2T[T]) col_mut(index int) &Vec2T[T] {
	return match index {
		0 { &a.x_axis }
		1 { &a.y_axis }
		else { panic('index out of bounds') }
	}
}

// row returns row `index` (0 or 1); other indices panic.
pub fn (a Mat2T[T]) row(index int) Vec2T[T] {
	return match index {
		0 { Vec2T[T]{a.x_axis.x, a.y_axis.x} }
		1 { Vec2T[T]{a.x_axis.y, a.y_axis.y} }
		else { panic('index out of bounds') }
	}
}

// set_row sets row `index` (0 or 1); other indices panic.
pub fn (mut a Mat2T[T]) set_row(index int, row Vec2T[T]) {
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

// diagonal returns the diagonal elements.
pub fn (a Mat2T[T]) diagonal() Vec2T[T] {
	return Vec2T[T]{a.x_axis.x, a.y_axis.y}
}

// --- maths ------------------------------------------------------------------------

// is_finite reports whether every element is finite.
pub fn (a Mat2T[T]) is_finite() bool {
	return a.x_axis.is_finite() && a.y_axis.is_finite()
}

// is_nan reports whether any element is NaN.
pub fn (a Mat2T[T]) is_nan() bool {
	return a.x_axis.is_nan() || a.y_axis.is_nan()
}

// transpose swaps rows and columns.
pub fn (a Mat2T[T]) transpose() Mat2T[T] {
	return Mat2T[T]{Vec2T[T]{a.x_axis.x, a.y_axis.x}, Vec2T[T]{a.x_axis.y, a.y_axis.y}}
}

// determinant returns the determinant.
pub fn (a Mat2T[T]) determinant() T {
	return a.x_axis.x * a.y_axis.y - a.x_axis.y * a.y_axis.x
}

// inverse_raw computes the inverse without checking it (glam's
// `inverse_checked` body).
fn (a Mat2T[T]) inverse_raw() Mat2T[T] {
	inv_det := T(1) / a.determinant()
	return mat2t_new[T](a.y_axis.y * inv_det, a.x_axis.y * -inv_det, a.y_axis.x * -inv_det,
		a.x_axis.x * inv_det)
}

// inverse returns the inverse. A non-invertible matrix gives a non-finite
// result (`-d volery_math_assert` asserts).
pub fn (a Mat2T[T]) inverse() Mat2T[T] {
	m := a.inverse_raw()
	$if volery_math_assert ? {
		assert m.is_finite(), 'inverse: result is not finite'
	}
	return m
}

// try_inverse returns the inverse, or none if it is not finite.
pub fn (a Mat2T[T]) try_inverse() ?Mat2T[T] {
	m := a.inverse_raw()
	if m.is_finite() {
		return m
	}
	return none
}

// inverse_or_zero returns the inverse, or zero if it is not finite.
pub fn (a Mat2T[T]) inverse_or_zero() Mat2T[T] {
	m := a.inverse_raw()
	return if m.is_finite() { m } else { Mat2T[T]{} }
}

// recip returns 1 / x for every element.
pub fn (a Mat2T[T]) recip() Mat2T[T] {
	return Mat2T[T]{a.x_axis.recip(), a.y_axis.recip()}
}

// abs returns the absolute value of every element.
pub fn (a Mat2T[T]) abs() Mat2T[T] {
	return Mat2T[T]{a.x_axis.abs(), a.y_axis.abs()}
}

// abs_diff_eq reports whether every element differs by at most `max_abs_diff`.
pub fn (a Mat2T[T]) abs_diff_eq(b Mat2T[T], max_abs_diff T) bool {
	return a.x_axis.abs_diff_eq(b.x_axis, max_abs_diff)
		&& a.y_axis.abs_diff_eq(b.y_axis, max_abs_diff)
}

// as_dmat2 converts to DMat2.
pub fn (a Mat2T[T]) as_dmat2() DMat2 {
	return DMat2{a.x_axis.as_dvec2(), a.y_axis.as_dvec2()}
}

// --- formatting -------------------------------------------------------------------

// str formats like glam's `Display`, one bracket per column: `[[1, 2], [3, 4]]`.
pub fn (a Mat2T[T]) str() string {
	return '[${a.x_axis.str()}, ${a.y_axis.str()}]'
}

// str formats like glam's `Display`: `[[1, 2], [3, 4]]`.
pub fn (a DMat2) str() string {
	return Mat2T[f64](a).str()
}

// str_prec formats with `digits` decimals (glam's `{:.N}`): `[[1.00, 2.00], [3.00, 4.00]]`.
pub fn (a Mat2T[T]) str_prec(digits int) string {
	return '[${a.x_axis.str_prec(digits)}, ${a.y_axis.str_prec(digits)}]'
}
