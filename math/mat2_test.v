// Ports of glam 0.33.12's tests/mat2.rs for DMat2 and for `Mat2T[f32]`
// (mat2_f32_test.v re-runs glam's f32 tests against the SIMD-layout `Mat2`). Each test in
// glam's `impl_mat2_tests` macro is a generic helper here, run for f32 and
// f64. Not ported: Rust reference forms (`&m * v`, `&2.0 * m`, …),
// `should_panic!` / `should_glam_assert!` cases (V tests cannot catch a
// panic), `{:?}` Debug formatting, `as_ref` / `as_mut` (`impl_as_ref_tests`:
// no V equivalent; `to_cols_array` covers reading). `Mat2::from_mat3a*`,
// `as_mat2` and the f32 `test_align` run in mat2_f32_test.v (T4b).
//
// V compiles each `_test.v` file on its own, so the small helpers shared with
// the other test files (`min_positive_of`, `glam_eps`, …) are repeated here.
module math

const mat2_identity_2d = [[1.0, 0.0]!, [0.0, 1.0]!]!
const mat2_array2x2 = [[1.0, 2.0]!, [3.0, 4.0]!]!
const mat2_array1x4 = [1.0, 2.0, 3.0, 4.0]!
const mat2_array3x3 = [[1.0, 2.0, 3.0]!, [4.0, 5.0, 6.0]!, [7.0, 8.0, 9.0]!]!

fn glam_eps[T]() T {
	return T(f32_epsilon)
}

fn min_positive_of[T]() T {
	$if T is f32 {
		return f32_min_positive
	} $else {
		return f64_min_positive
	}
}

fn inf_of[T]() T {
	$if T is f32 {
		return f32_infinity
	} $else {
		return f64_infinity
	}
}

fn nan_of[T]() T {
	$if T is f32 {
		return f32_nan
	} $else {
		return f64_nan
	}
}

// deg is tests/support.rs's `deg`: Rust's `to_radians` (`x * (π / 180)`,
// with π / 180 in T's precision).
fn deg[T](x T) T {
	return x * (T(3.14159265358979323846264338327950288) / T(180))
}

fn v2[T](x T, y T) Vec2T[T] {
	return Vec2T[T]{x, y}
}

fn a4[T](a [4]f64) [4]T {
	return [T(a[0]), T(a[1]), T(a[2]), T(a[3])]!
}

fn a2x2[T](a [2][2]f64) [2][2]T {
	return [[T(a[0][0]), T(a[0][1])]!, [T(a[1][0]), T(a[1][1])]!]!
}

fn m2_identity[T]() Mat2T[T] {
	return mat2t_from_diagonal[T](v2(T(1), T(1)))
}

fn m2_zero[T]() Mat2T[T] {
	return Mat2T[T]{}
}

fn m2_nan[T]() Mat2T[T] {
	n := nan_of[T]()
	return Mat2T[T]{v2(n, n), v2(n, n)}
}

fn m3_from_2d[T](a [3][3]f64) Mat3T[T] {
	return mat3t_from_cols_array_2d[T]([[T(a[0][0]), T(a[0][1]), T(a[0][2])]!,
		[T(a[1][0]), T(a[1][1]), T(a[1][2])]!, [T(a[2][0]), T(a[2][1]), T(a[2][2])]!]!)
}

// --- impl_mat2_tests (tests/mat2.rs:4) ----------------------------------------------

// tests/mat2.rs:11
fn check_inverse_tiny_entries[T]() {
	t := min_positive_of[T]() / T(8)
	m := mat2t_from_diagonal[T](v2(t, T(1)))
	assert m.try_inverse() == none
	assert m.inverse_or_zero() == m2_zero[T]()
}

fn test_inverse_tiny_entries() {
	check_inverse_tiny_entries[f32]()
	check_inverse_tiny_entries[f64]()
}

// tests/mat2.rs:21
fn check_const[T]() {
	m0 := mat2t_from_cols[T](v2(T(1), T(2)), v2(T(3), T(4)))
	m1 := mat2t_from_cols_array[T](a4[T](mat2_array1x4))
	m2 := mat2t_from_cols_array_2d[T](a2x2[T](mat2_array2x2))
	assert m0.to_cols_array() == a4[T](mat2_array1x4)
	assert m1.to_cols_array() == a4[T](mat2_array1x4)
	assert m2.to_cols_array() == a4[T](mat2_array1x4)
}

fn test_const() {
	check_const[f32]()
	check_const[f64]()
}

// tests/mat2.rs:31
fn check_mat2_identity[T]() {
	identity := m2_identity[T]()
	assert identity == mat2t_from_cols_array[T]([T(1), T(0), T(0), T(1)]!)
	assert identity.to_cols_array_2d() == a2x2[T](mat2_identity_2d)
	assert mat2t_from_cols_array_2d[T](a2x2[T](mat2_identity_2d)) == identity
	assert identity * identity == identity
	assert mat2t_from_diagonal[T](v2(T(1), T(1))) == identity
}

fn test_mat2_identity() {
	check_mat2_identity[f32]()
	check_mat2_identity[f64]()
	assert dmat2_identity == dmat2_from_cols_array([1.0, 0, 0, 1]!)
	// glam's `Default` is the identity; a V zero value is the zero matrix.
	assert DMat2{} == dmat2_zero
}

// tests/mat2.rs:41
fn test_mat2_zero() {
	assert dmat2_zero == dmat2_from_cols_array([0.0, 0, 0, 0]!)
	assert m2_zero[f32]() == mat2t_from_cols_array[f32]([f32(0), 0, 0, 0]!)
}

// tests/mat2.rs:45
fn test_mat2_nan() {
	assert dmat2_nan.is_nan()
	assert !dmat2_nan.is_finite()
	assert m2_nan[f32]().is_nan()
	assert !m2_nan[f32]().is_finite()
}

// tests/mat2.rs:50
fn check_mat2_accessors[T]() {
	mut m := m2_zero[T]()
	m.x_axis = v2(T(1), T(2))
	m.y_axis = v2(T(3), T(4))
	assert mat2t_from_cols_array_2d[T](a2x2[T](mat2_array2x2)) == m
	assert m.x_axis == v2(T(1), T(2))
	assert m.y_axis == v2(T(3), T(4))

	assert m.col(0) == v2(T(1), T(2))
	assert m.col(1) == v2(T(3), T(4))

	assert m.row(0) == v2(T(1), T(3))
	assert m.row(1) == v2(T(2), T(4))

	c0 := m.col(0).yx()
	c1 := m.col(1).yx()
	mut p0 := m.col_mut(0)
	unsafe {
		*p0 = c0
	}
	mut p1 := m.col_mut(1)
	unsafe {
		*p1 = c1
	}
	assert m.col(0) == v2(T(2), T(1))
	assert m.col(1) == v2(T(4), T(3))
}

fn test_mat2_accessors() {
	check_mat2_accessors[f32]()
	check_mat2_accessors[f64]()
}

// tests/mat2.rs:77
fn check_mat2_rows[T]() {
	row_major := a4[T]([1.0, 3.0, 2.0, 4.0]!)
	m := mat2t_from_cols_array[T](a4[T](mat2_array1x4))

	assert m.to_rows_array() == row_major
	assert m == mat2t_from_rows_array[T](row_major)
	assert m == mat2t_from_rows_slice[T](row_major[..])
	assert m == mat2t_from_rows[T](m.row(0), m.row(1))

	// rows are just the columns of the transpose
	assert m.to_rows_array() == m.transpose().to_cols_array()
	assert mat2t_from_rows_array[T](a4[T](mat2_array1x4)) == mat2t_from_cols_array[T](a4[T](mat2_array1x4)).transpose()

	mut m2 := m2_zero[T]()
	m2.set_row(0, m.row(0))
	m2.set_row(1, m.row(1))
	assert m == m2

	m0 := mat2t_from_rows[T](v2(T(1), T(3)), v2(T(2), T(4)))
	m1 := mat2t_from_rows_array[T](row_major)
	m3 := mat2t_from_rows_slice[T](row_major[..])
	assert m0.to_cols_array() == a4[T](mat2_array1x4)
	assert m1.to_cols_array() == a4[T](mat2_array1x4)
	assert m3.to_cols_array() == a4[T](mat2_array1x4)
	assert m0.to_rows_array() == row_major
}

fn test_mat2_rows() {
	check_mat2_rows[f32]()
	check_mat2_rows[f64]()
}

// tests/mat2.rs:117
fn check_mat2_from_axes[T]() {
	a := mat2t_from_cols_array_2d[T](a2x2[T](mat2_array2x2))
	assert a.to_cols_array_2d() == a2x2[T](mat2_array2x2)
	b := mat2t_from_cols[T](v2(T(1), T(2)), v2(T(3), T(4)))
	assert a == b
	d := b.to_cols_array()
	f := mat2t_from_cols_array[T](d)
	assert b == f
}

fn test_mat2_from_axes() {
	check_mat2_from_axes[f32]()
	check_mat2_from_axes[f64]()
	// glam's `dmat2(…)` free function
	assert dmat2(dvec2(1, 2), dvec2(3, 4)) == dmat2_from_cols_array_2d([[1.0, 2]!, [3.0, 4]!]!)
}

// tests/mat2.rs:129
fn check_diagonal[T]() {
	m := mat2t_from_cols_array[T](a4[T](mat2_array1x4))
	assert m.diagonal() == v2(T(1), T(4))
}

fn test_diagonal() {
	check_diagonal[f32]()
	check_diagonal[f64]()
}

// tests/mat2.rs:134
fn check_mat2_mul[T]() {
	mat_a := mat2t_from_angle[T](deg(T(90)))
	res_a := mat_a.mul_vec2(v2(T(0), T(1)))
	assert res_a.abs_diff_eq(v2(T(-1), T(0)), glam_eps[T]())
	res_b := mat_a.mul_vec2(v2(T(1), T(0)))
	assert res_b.abs_diff_eq(v2(T(0), T(1)), glam_eps[T]())
}

fn test_mat2_mul() {
	check_mat2_mul[f32]()
	check_mat2_mul[f64]()
}

// tests/mat2.rs:162
fn check_mat2_mul_vec2[T]() {
	m := mat2t_from_angle[T](deg(T(90)))
	assert m.mul_vec2(v2(T(0), T(1))).abs_diff_eq(v2(T(-1), T(0)), glam_eps[T]())
}

fn test_mat2_mul_vec2() {
	check_mat2_mul_vec2[f32]()
	check_mat2_mul_vec2[f64]()
}

// tests/mat2.rs:172
fn check_mat2_mul_transpose_vec2[T]() {
	v := v2(T(1), T(2))
	m := mat2t_from_cols_array[T](a4[T](mat2_array1x4))
	assert m.transpose().mul_vec2(v) == m.mul_transpose_vec2(v)
}

fn test_mat2_mul_transpose_vec2() {
	check_mat2_mul_transpose_vec2[f32]()
	check_mat2_mul_transpose_vec2[f64]()
}

// tests/mat2.rs:178
fn check_mat2_mul_diagonal[T]() {
	v := v2(T(1), T(2))
	assert m2_identity[T]() * mat2t_from_diagonal[T](v) == m2_identity[T]().mul_diagonal_scale(v)
}

fn test_mat2_mul_diagonal() {
	check_mat2_mul_diagonal[f32]()
	check_mat2_mul_diagonal[f64]()
}

// tests/mat2.rs:186
fn check_from_scale_angle[T]() {
	rot := mat2t_from_scale_angle[T](v2(T(4), T(2)), deg(T(180)))
	assert rot.mul_vec2(v2(T(1), T(0))).abs_diff_eq(v2(T(1), T(0)).mul_scalar(T(-4)),
		T(1.0e-6))
	assert rot.mul_vec2(v2(T(0), T(1))).abs_diff_eq(v2(T(0), T(1)).mul_scalar(T(-2)),
		T(1.0e-6))
}

fn test_from_scale_angle() {
	check_from_scale_angle[f32]()
	check_from_scale_angle[f64]()
}

// tests/mat2.rs:192
fn check_from_diagonal[T]() {
	m := mat2t_from_diagonal[T](v2(T(2), T(4)))
	assert mat2t_from_cols_array_2d[T]([[T(2), T(0)]!, [T(0), T(4)]!]!) == m
	assert m.mul_vec2(v2(T(1), T(1))).abs_diff_eq(v2(T(2), T(4)), glam_eps[T]())
	assert v2(T(1), T(0)).mul_scalar(T(2)).abs_diff_eq(m.x_axis, glam_eps[T]())
	assert v2(T(0), T(1)).mul_scalar(T(4)).abs_diff_eq(m.y_axis, glam_eps[T]())
}

fn test_from_diagonal() {
	check_from_diagonal[f32]()
	check_from_diagonal[f64]()
}

// tests/mat2.rs:203
fn check_from_mat3[T]() {
	m3 := m3_from_2d[T](mat2_array3x3)
	m2 := mat2t_from_mat3[T](m3)
	assert mat2t_from_cols_array_2d[T]([[T(1), T(2)]!, [T(4), T(5)]!]!) == m2
}

fn test_from_mat3() {
	check_from_mat3[f32]()
	check_from_mat3[f64]()
	assert dmat2_from_mat3(dmat3_from_cols_array_2d(mat2_array3x3)) == dmat2_from_cols_array_2d([
		[1.0, 2]!,
		[4.0, 5]!,
	]!)
}

// tests/support/macros.rs:555 `test_matrix_minor!`: the minor's (xx, yy)
// element is the input's (x, y) element with column i and row j skipped.
fn check_matrix_minor3[T](minor Mat2T[T], input Mat3T[T], i int, j int) {
	mut yy := 0
	for y in 0 .. 3 {
		if y != j {
			mut xx := 0
			for x in 0 .. 3 {
				if x != i {
					assert minor.col(xx).get(yy) == input.col(x).get(y)
					xx++
				}
			}
			yy++
		}
	}
}

// tests/mat2.rs:209
fn check_from_mat3_minor[T]() {
	m3 := m3_from_2d[T](mat2_array3x3)
	for i in 0 .. 3 {
		for j in 0 .. 3 {
			m2 := mat2t_from_mat3_minor[T](m3, i, j)
			check_matrix_minor3[T](m2, m3, i, j)
		}
	}
}

fn test_from_mat3_minor() {
	check_from_mat3_minor[f32]()
	check_from_mat3_minor[f64]()
	m3 := dmat3_from_cols_array_2d(mat2_array3x3)
	assert dmat2_from_mat3_minor(m3, 2, 2) == dmat2_from_mat3(m3)
}

// tests/mat2.rs:221
fn check_mat2_transpose[T]() {
	m := mat2t_from_cols[T](v2(T(1), T(2)), v2(T(3), T(4)))
	mt := m.transpose()
	assert mt.x_axis == v2(T(1), T(3))
	assert mt.y_axis == v2(T(2), T(4))
}

fn test_mat2_transpose() {
	check_mat2_transpose[f32]()
	check_mat2_transpose[f64]()
}

// tests/mat2.rs:228
fn check_mat2_det[T]() {
	assert m2_zero[T]().determinant() == T(0)
	assert m2_identity[T]().determinant() == T(1)
	assert mat2t_from_angle[T](deg(T(90))).determinant() == T(1)
	assert mat2t_from_angle[T](deg(T(180))).determinant() == T(1)
	assert mat2t_from_angle[T](deg(T(270))).determinant() == T(1)
	assert mat2t_from_diagonal[T](v2(T(2), T(2))).determinant() == T(2) * T(2)
	assert mat2t_from_cols_array[T](a4[T](mat2_array1x4)).determinant() == T(1) * T(4) - T(2) * T(3)
}

fn test_mat2_det() {
	check_mat2_det[f32]()
	check_mat2_det[f64]()
}

// tests/mat2.rs:244
fn check_mat2_inverse[T]() {
	eps := glam_eps[T]()
	identity := m2_identity[T]()
	assert m2_zero[T]().try_inverse() == none
	assert m2_zero[T]().inverse_or_zero() == m2_zero[T]()
	assert identity.try_inverse() or { m2_nan[T]() } == identity
	assert identity.inverse_or_zero() == identity
	assert identity.inverse() == identity

	rot := mat2t_from_angle[T](deg(T(90)))
	assert rot.try_inverse() != none
	rot_inv := rot.inverse()
	assert identity.abs_diff_eq(rot * rot_inv, eps)
	assert identity.abs_diff_eq(rot_inv * rot, eps)

	scale := mat2t_from_diagonal[T](v2(T(4), T(5)))
	assert scale.try_inverse() != none
	scale_inv := scale.inverse()
	assert identity.abs_diff_eq(scale * scale_inv, eps)
	assert identity.abs_diff_eq(scale_inv * scale, eps)

	m := scale * rot
	assert m.try_inverse() != none
	m_inv := m.inverse()
	assert identity.abs_diff_eq(m * m_inv, eps)
	assert identity.abs_diff_eq(m_inv * m, eps)
	assert m_inv.abs_diff_eq(rot_inv * scale_inv, eps)
}

fn test_mat2_inverse() {
	check_mat2_inverse[f32]()
	check_mat2_inverse[f64]()
}

// tests/mat2.rs:276
fn check_mat2_ops[T]() {
	m0 := mat2t_from_cols_array_2d[T](a2x2[T](mat2_array2x2))
	m0x2 := mat2t_from_cols_array_2d[T](a2x2[T]([[2.0, 4.0]!, [6.0, 8.0]!]!))
	m0_neg := mat2t_from_cols_array_2d[T](a2x2[T]([[-1.0, -2.0]!, [-3.0, -4.0]!]!))
	m0_recip := mat2t_from_cols_array_2d[T]([[T(1) / T(1), T(1) / T(2)]!, [T(1) / T(3), T(1) / T(4)]!]!)

	assert m0.mul_scalar(T(2)) == m0x2
	assert m0x2.div_scalar(T(2)) == m0
	assert m0.recip() == m0_recip
	assert m0.rdiv_scalar(T(1)) == m0_recip
	assert m0.add_mat2(m0) == m0x2
	assert m0 + m0 == m0x2
	assert m0.sub_mat2(m0) == m2_zero[T]()
	assert m0 - m0 == m2_zero[T]()
	assert m0.neg() == m0_neg
	identity := m2_identity[T]()
	assert m0.abs_diff_eq(m0.mul_mat2(identity), glam_eps[T]())
	assert m0.abs_diff_eq(m0 * identity, glam_eps[T]())
	assert m0.abs_diff_eq(identity * m0, glam_eps[T]())

	mut m1 := m0
	m1 = m1.mul_scalar(T(2))
	assert m1 == m0x2
	m1 = m0x2
	m1 = m1.div_scalar(T(2))
	assert m1 == m0
	m1 = m0
	m1 += m0
	assert m1 == m0x2
	m1 = m0
	m1 -= m0
	assert m1 == m2_zero[T]()
	m1 = identity
	m1 *= m0
	assert m1 == m0

	assert m0.neg().abs() == m0
}

fn test_mat2_ops() {
	check_mat2_ops[f32]()
	check_mat2_ops[f64]()
}

// tests/mat2.rs:370
fn test_mat2_fmt() {
	a := dmat2_from_cols_array_2d(mat2_array2x2)
	assert '${a}' == '[[1, 2], [3, 4]]'
	assert a.str_prec(2) == '[[1.00, 2.00], [3.00, 4.00]]'
	b := mat2t_from_cols_array_2d[f32](a2x2[f32](mat2_array2x2))
	assert b.str() == '[[1, 2], [3, 4]]'
	assert b.str_prec(2) == '[[1.00, 2.00], [3.00, 4.00]]'
}

// tests/mat2.rs:380
fn check_mat2_to_from_slice[T]() {
	m := mat2t_from_cols_slice[T](a4[T](mat2_array1x4)[..])
	assert m == mat2t_from_cols_array[T](a4[T](mat2_array1x4))
	mut out := []T{len: 4}
	m.write_cols_to_slice(mut out)
	assert out == a4[T](mat2_array1x4)[..]
}

fn test_mat2_to_from_slice() {
	check_mat2_to_from_slice[f32]()
	check_mat2_to_from_slice[f64]()
	assert dmat2_from_cols_slice([1.0, 2, 3, 4]) == dmat2_from_cols_array(mat2_array1x4)
	assert dmat2_from_rows_slice([1.0, 3, 2, 4]) == dmat2_from_cols_array(mat2_array1x4)
}

// tests/mat2.rs:391
fn check_sum[T]() {
	id := m2_identity[T]()
	mut ms := []Mat2T[T]{}
	ms << id
	ms << id
	assert mat2t_sum[T](ms) == id + id
}

fn test_sum() {
	check_sum[f32]()
	check_sum[f64]()
}

// tests/mat2.rs:397
fn check_product[T]() {
	two := m2_identity[T]() + m2_identity[T]()
	mut ms := []Mat2T[T]{}
	ms << two
	ms << two
	assert mat2t_product[T](ms) == two * two
}

fn test_product() {
	check_product[f32]()
	check_product[f64]()
}

// tests/mat2.rs:403
fn check_mat2_is_finite[T]() {
	identity := m2_identity[T]()
	assert identity.is_finite()
	assert !identity.mul_scalar(inf_of[T]()).is_finite()
	assert !identity.mul_scalar(-inf_of[T]()).is_finite()
	assert !identity.mul_scalar(nan_of[T]()).is_finite()
}

fn test_mat2_is_finite() {
	check_mat2_is_finite[f32]()
	check_mat2_is_finite[f64]()
}

// --- mod mat2 / mod dmat2 (tests/mat2.rs:426, :476) ---------------------------------

// tests/mat2.rs:480 (dmat2 `test_align`)
fn test_align() {
	assert sizeof(DMat2) == 32
	assert sizeof(Mat2T[f32]) == 16
}

// tests/mat2.rs:459 (`as_dmat2`; `as_mat2`, to the SIMD-layout `Mat2`, is tested in mat2_f32_test.v)
fn test_as() {
	m := mat2t_from_cols_array[f32]([f32(1), 2, 3, 4]!)
	assert m.as_dmat2() == dmat2_from_cols_array([1.0, 2, 3, 4]!)
	assert dmat2_from_cols_array([1.0, 2, 3, 4]!).as_dmat2() == dmat2_from_cols_array([
		1.0,
		2,
		3,
		4,
	]!)
}

// The DMat2 wrappers forward to the generic constructors.
fn test_dmat2_constructors() {
	assert dmat2_from_rows(dvec2(1, 3), dvec2(2, 4)) == dmat2_from_cols_array(mat2_array1x4)
	assert dmat2_from_rows_array([1.0, 3, 2, 4]!) == dmat2_from_cols_array(mat2_array1x4)
	assert dmat2_from_diagonal(dvec2(2, 4)) == dmat2_from_cols_array([2.0, 0, 0, 4]!)
	assert dmat2_from_angle(0.5) == mat2t_from_angle[f64](0.5)
	assert dmat2_from_scale_angle(dvec2(2, 3), 0.5) == mat2t_from_scale_angle[f64](dvec2(2, 3), 0.5)
	assert dmat2_from_cols(dvec2(1, 2), dvec2(3, 4)) == dmat2_from_cols_array(mat2_array1x4)
}
