// Ports of glam 0.33.12's tests/mat2.rs for the SIMD-layout f32 Mat2: `mod
// mat2` (:426: test_align, test_from_mat3a, test_from_mat3a_minor, test_as and
// `impl_mat2_tests!(f32, mat2, Mat2, Mat3, vec2, Vec2)`). The macro's helpers
// are mat2_test.v's generic `check_*[T]` rewritten for Mat2 by script
// (Mat2T[T] -> Mat2, T -> f32; README, T4b), with the same values and line
// citations. Not ported: as for mat2_test.v.
//
// V compiles each `_test.v` file on its own, so the helpers are repeated.
module math

const mat2_identity_2d = [[1.0, 0.0]!, [0.0, 1.0]!]!
const mat2_array2x2 = [[1.0, 2.0]!, [3.0, 4.0]!]!
const mat2_array1x4 = [1.0, 2.0, 3.0, 4.0]!
const mat2_array3x3 = [[1.0, 2.0, 3.0]!, [4.0, 5.0, 6.0]!, [7.0, 8.0, 9.0]!]!

fn glam_eps() f32 {
	return f32(f32_epsilon)
}

fn min_positive_of() f32 {
	return f32_min_positive
}

fn inf_of() f32 {
	return f32_infinity
}

fn nan_of() f32 {
	return f32_nan
}

// deg is tests/support.rs's `deg`: Rust's `to_radians` (`x * (π / 180)`,
// with π / 180 in f32's precision).
fn deg(x f32) f32 {
	return x * (f32(3.14159265358979323846264338327950288) / f32(180))
}

fn v2(x f32, y f32) Vec2 {
	return Vec2{x, y}
}

fn a4(a [4]f64) [4]f32 {
	return [f32(a[0]), f32(a[1]), f32(a[2]), f32(a[3])]!
}

fn a2x2(a [2][2]f64) [2][2]f32 {
	return [[f32(a[0][0]), f32(a[0][1])]!, [f32(a[1][0]), f32(a[1][1])]!]!
}

fn m2_identity() Mat2 {
	return mat2_from_diagonal(v2(f32(1), f32(1)))
}

fn m2_zero() Mat2 {
	return Mat2{}
}

fn m2_nan() Mat2 {
	n := nan_of()
	return Mat2{v2(n, n), v2(n, n)}
}

fn m3_from_2d(a [3][3]f64) Mat3 {
	return mat3_from_cols_array_2d([[f32(a[0][0]), f32(a[0][1]), f32(a[0][2])]!,
		[f32(a[1][0]), f32(a[1][1]), f32(a[1][2])]!, [f32(a[2][0]), f32(a[2][1]), f32(a[2][2])]!]!)
}

// tests/mat2.rs:11
fn check_inverse_tiny_entries() {
	t := min_positive_of() / f32(8)
	m := mat2_from_diagonal(v2(t, f32(1)))
	assert m.try_inverse() == none
	assert m.inverse_or_zero() == m2_zero()
}

fn test_inverse_tiny_entries() {
	check_inverse_tiny_entries()
}

// tests/mat2.rs:21
fn check_const() {
	m0 := mat2_from_cols(v2(f32(1), f32(2)), v2(f32(3), f32(4)))
	m1 := mat2_from_cols_array(a4(mat2_array1x4))
	m2 := mat2_from_cols_array_2d(a2x2(mat2_array2x2))
	assert m0.to_cols_array() == a4(mat2_array1x4)
	assert m1.to_cols_array() == a4(mat2_array1x4)
	assert m2.to_cols_array() == a4(mat2_array1x4)
}

fn test_const() {
	check_const()
}

// tests/mat2.rs:31
fn check_mat2_identity() {
	identity := m2_identity()
	assert identity == mat2_from_cols_array([f32(1), f32(0), f32(0), f32(1)]!)
	assert identity.to_cols_array_2d() == a2x2(mat2_identity_2d)
	assert mat2_from_cols_array_2d(a2x2(mat2_identity_2d)) == identity
	assert identity * identity == identity
	assert mat2_from_diagonal(v2(f32(1), f32(1))) == identity
}

fn test_mat2_identity() {
	check_mat2_identity()
}

// tests/mat2.rs:41
fn test_mat2_zero() {
	assert m2_zero() == mat2_from_cols_array([f32(0), 0, 0, 0]!)
}

// tests/mat2.rs:45
fn test_mat2_nan() {
	assert m2_nan().is_nan()
	assert !m2_nan().is_finite()
}

// tests/mat2.rs:50
fn check_mat2_accessors() {
	mut m := m2_zero()
	m.x_axis = v2(f32(1), f32(2))
	m.y_axis = v2(f32(3), f32(4))
	assert mat2_from_cols_array_2d(a2x2(mat2_array2x2)) == m
	assert m.x_axis == v2(f32(1), f32(2))
	assert m.y_axis == v2(f32(3), f32(4))

	assert m.col(0) == v2(f32(1), f32(2))
	assert m.col(1) == v2(f32(3), f32(4))

	assert m.row(0) == v2(f32(1), f32(3))
	assert m.row(1) == v2(f32(2), f32(4))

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
	assert m.col(0) == v2(f32(2), f32(1))
	assert m.col(1) == v2(f32(4), f32(3))
}

fn test_mat2_accessors() {
	check_mat2_accessors()
}

// tests/mat2.rs:77
fn check_mat2_rows() {
	row_major := a4([1.0, 3.0, 2.0, 4.0]!)
	m := mat2_from_cols_array(a4(mat2_array1x4))

	assert m.to_rows_array() == row_major
	assert m == mat2_from_rows_array(row_major)
	assert m == mat2_from_rows_slice(row_major[..])
	assert m == mat2_from_rows(m.row(0), m.row(1))

	// rows are just the columns of the transpose
	assert m.to_rows_array() == m.transpose().to_cols_array()
	assert mat2_from_rows_array(a4(mat2_array1x4)) == mat2_from_cols_array(a4(mat2_array1x4)).transpose()

	mut m2 := m2_zero()
	m2.set_row(0, m.row(0))
	m2.set_row(1, m.row(1))
	assert m == m2

	m0 := mat2_from_rows(v2(f32(1), f32(3)), v2(f32(2), f32(4)))
	m1 := mat2_from_rows_array(row_major)
	m3 := mat2_from_rows_slice(row_major[..])
	assert m0.to_cols_array() == a4(mat2_array1x4)
	assert m1.to_cols_array() == a4(mat2_array1x4)
	assert m3.to_cols_array() == a4(mat2_array1x4)
	assert m0.to_rows_array() == row_major
}

fn test_mat2_rows() {
	check_mat2_rows()
}

// tests/mat2.rs:117
fn check_mat2_from_axes() {
	a := mat2_from_cols_array_2d(a2x2(mat2_array2x2))
	assert a.to_cols_array_2d() == a2x2(mat2_array2x2)
	b := mat2_from_cols(v2(f32(1), f32(2)), v2(f32(3), f32(4)))
	assert a == b
	d := b.to_cols_array()
	f := mat2_from_cols_array(d)
	assert b == f
}

fn test_mat2_from_axes() {
	check_mat2_from_axes()
}

// tests/mat2.rs:129
fn check_diagonal() {
	m := mat2_from_cols_array(a4(mat2_array1x4))
	assert m.diagonal() == v2(f32(1), f32(4))
}

fn test_diagonal() {
	check_diagonal()
}

// tests/mat2.rs:134
fn check_mat2_mul() {
	mat_a := mat2_from_angle(deg(f32(90)))
	res_a := mat_a.mul_vec2(v2(f32(0), f32(1)))
	assert res_a.abs_diff_eq(v2(f32(-1), f32(0)), glam_eps())
	res_b := mat_a.mul_vec2(v2(f32(1), f32(0)))
	assert res_b.abs_diff_eq(v2(f32(0), f32(1)), glam_eps())
}

fn test_mat2_mul() {
	check_mat2_mul()
}

// tests/mat2.rs:162
fn check_mat2_mul_vec2() {
	m := mat2_from_angle(deg(f32(90)))
	assert m.mul_vec2(v2(f32(0), f32(1))).abs_diff_eq(v2(f32(-1), f32(0)), glam_eps())
}

fn test_mat2_mul_vec2() {
	check_mat2_mul_vec2()
}

// tests/mat2.rs:172
fn check_mat2_mul_transpose_vec2() {
	v := v2(f32(1), f32(2))
	m := mat2_from_cols_array(a4(mat2_array1x4))
	assert m.transpose().mul_vec2(v) == m.mul_transpose_vec2(v)
}

fn test_mat2_mul_transpose_vec2() {
	check_mat2_mul_transpose_vec2()
}

// tests/mat2.rs:178
fn check_mat2_mul_diagonal() {
	v := v2(f32(1), f32(2))
	assert m2_identity() * mat2_from_diagonal(v) == m2_identity().mul_diagonal_scale(v)
}

fn test_mat2_mul_diagonal() {
	check_mat2_mul_diagonal()
}

// tests/mat2.rs:186
fn check_from_scale_angle() {
	rot := mat2_from_scale_angle(v2(f32(4), f32(2)), deg(f32(180)))
	assert rot.mul_vec2(v2(f32(1), f32(0))).abs_diff_eq(v2(f32(1), f32(0)).mul_scalar(f32(-4)),
		f32(1.0e-6))
	assert rot.mul_vec2(v2(f32(0), f32(1))).abs_diff_eq(v2(f32(0), f32(1)).mul_scalar(f32(-2)),
		f32(1.0e-6))
}

fn test_from_scale_angle() {
	check_from_scale_angle()
}

// tests/mat2.rs:192
fn check_from_diagonal() {
	m := mat2_from_diagonal(v2(f32(2), f32(4)))
	assert mat2_from_cols_array_2d([[f32(2), f32(0)]!, [f32(0), f32(4)]!]!) == m
	assert m.mul_vec2(v2(f32(1), f32(1))).abs_diff_eq(v2(f32(2), f32(4)), glam_eps())
	assert v2(f32(1), f32(0)).mul_scalar(f32(2)).abs_diff_eq(m.x_axis, glam_eps())
	assert v2(f32(0), f32(1)).mul_scalar(f32(4)).abs_diff_eq(m.y_axis, glam_eps())
}

fn test_from_diagonal() {
	check_from_diagonal()
}

// tests/mat2.rs:203
fn check_from_mat3() {
	m3 := m3_from_2d(mat2_array3x3)
	m2 := mat2_from_mat3(m3)
	assert mat2_from_cols_array_2d([[f32(1), f32(2)]!, [f32(4), f32(5)]!]!) == m2
}

fn test_from_mat3() {
	check_from_mat3()
}

// tests/support/macros.rs:555 `test_matrix_minor!`: the minor's (xx, yy)
// element is the input's (x, y) element with column i and row j skipped.
fn check_matrix_minor3(minor Mat2, input Mat3, i int, j int) {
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
fn check_from_mat3_minor() {
	m3 := m3_from_2d(mat2_array3x3)
	for i in 0 .. 3 {
		for j in 0 .. 3 {
			m2 := mat2_from_mat3_minor(m3, i, j)
			check_matrix_minor3(m2, m3, i, j)
		}
	}
}

fn test_from_mat3_minor() {
	check_from_mat3_minor()
}

// tests/mat2.rs:221
fn check_mat2_transpose() {
	m := mat2_from_cols(v2(f32(1), f32(2)), v2(f32(3), f32(4)))
	mt := m.transpose()
	assert mt.x_axis == v2(f32(1), f32(3))
	assert mt.y_axis == v2(f32(2), f32(4))
}

fn test_mat2_transpose() {
	check_mat2_transpose()
}

// tests/mat2.rs:228
fn check_mat2_det() {
	assert m2_zero().determinant() == f32(0)
	assert m2_identity().determinant() == f32(1)
	assert mat2_from_angle(deg(f32(90))).determinant() == f32(1)
	assert mat2_from_angle(deg(f32(180))).determinant() == f32(1)
	assert mat2_from_angle(deg(f32(270))).determinant() == f32(1)
	assert mat2_from_diagonal(v2(f32(2), f32(2))).determinant() == f32(2) * f32(2)
	assert mat2_from_cols_array(a4(mat2_array1x4)).determinant() == f32(1) * f32(4) - f32(2) * f32(3)
}

fn test_mat2_det() {
	check_mat2_det()
}

// tests/mat2.rs:244
fn check_mat2_inverse() {
	eps := glam_eps()
	identity := m2_identity()
	assert m2_zero().try_inverse() == none
	assert m2_zero().inverse_or_zero() == m2_zero()
	assert identity.try_inverse() or { m2_nan() } == identity
	assert identity.inverse_or_zero() == identity
	assert identity.inverse() == identity

	rot := mat2_from_angle(deg(f32(90)))
	assert rot.try_inverse() != none
	rot_inv := rot.inverse()
	assert identity.abs_diff_eq(rot * rot_inv, eps)
	assert identity.abs_diff_eq(rot_inv * rot, eps)

	scale := mat2_from_diagonal(v2(f32(4), f32(5)))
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
	check_mat2_inverse()
}

// tests/mat2.rs:276
fn check_mat2_ops() {
	m0 := mat2_from_cols_array_2d(a2x2(mat2_array2x2))
	m0x2 := mat2_from_cols_array_2d(a2x2([[2.0, 4.0]!, [6.0, 8.0]!]!))
	m0_neg := mat2_from_cols_array_2d(a2x2([[-1.0, -2.0]!, [-3.0, -4.0]!]!))
	m0_recip := mat2_from_cols_array_2d([[f32(1) / f32(1), f32(1) / f32(2)]!,
		[f32(1) / f32(3), f32(1) / f32(4)]!]!)

	assert m0.mul_scalar(f32(2)) == m0x2
	assert m0x2.div_scalar(f32(2)) == m0
	assert m0.recip() == m0_recip
	assert m0.rdiv_scalar(f32(1)) == m0_recip
	assert m0.add_mat2(m0) == m0x2
	assert m0 + m0 == m0x2
	assert m0.sub_mat2(m0) == m2_zero()
	assert m0 - m0 == m2_zero()
	assert m0.neg() == m0_neg
	identity := m2_identity()
	assert m0.abs_diff_eq(m0.mul_mat2(identity), glam_eps())
	assert m0.abs_diff_eq(m0 * identity, glam_eps())
	assert m0.abs_diff_eq(identity * m0, glam_eps())

	mut m1 := m0
	m1 = m1.mul_scalar(f32(2))
	assert m1 == m0x2
	m1 = m0x2
	m1 = m1.div_scalar(f32(2))
	assert m1 == m0
	m1 = m0
	m1 += m0
	assert m1 == m0x2
	m1 = m0
	m1 -= m0
	assert m1 == m2_zero()
	m1 = identity
	m1 *= m0
	assert m1 == m0

	assert m0.neg().abs() == m0
}

fn test_mat2_ops() {
	check_mat2_ops()
}

// tests/mat2.rs:380
fn check_mat2_to_from_slice() {
	m := mat2_from_cols_slice(a4(mat2_array1x4)[..])
	assert m == mat2_from_cols_array(a4(mat2_array1x4))
	mut out := []f32{len: 4}
	m.write_cols_to_slice(mut out)
	assert out == a4(mat2_array1x4)[..]
}

fn test_mat2_to_from_slice() {
	check_mat2_to_from_slice()
}

// tests/mat2.rs:391
fn check_sum() {
	id := m2_identity()
	mut ms := []Mat2{}
	ms << id
	ms << id
	assert mat2_sum(ms) == id + id
}

fn test_sum() {
	check_sum()
}

// tests/mat2.rs:397
fn check_product() {
	two := m2_identity() + m2_identity()
	mut ms := []Mat2{}
	ms << two
	ms << two
	assert mat2_product(ms) == two * two
}

fn test_product() {
	check_product()
}

// tests/mat2.rs:403
fn check_mat2_is_finite() {
	identity := m2_identity()
	assert identity.is_finite()
	assert !identity.mul_scalar(inf_of()).is_finite()
	assert !identity.mul_scalar(-inf_of()).is_finite()
	assert !identity.mul_scalar(nan_of()).is_finite()
}

fn test_mat2_is_finite() {
	check_mat2_is_finite()
}

// --- SIMD-layout Mat2 specifics (tests/mat2.rs:426 `mod mat2`) ------------------

struct AlignProbeM2 {
	b u8
	m Mat2
}

// tests/mat2.rs:430; Volery keeps the 16-byte alignment glam's SIMD builds
// have.
fn test_align() {
	assert sizeof(Mat2) == 16
	assert __offsetof(AlignProbeM2, m) == 16
	assert __offsetof(Mat2, y_axis) == 8
}

// tests/mat2.rs:440
fn test_from_mat3a() {
	m3 := m3_from_2d(mat2_array3x3).to_mat3a()
	m2 := mat2_from_mat3a(m3)
	assert mat2_from_cols_array_2d([[f32(1), 2]!, [f32(4), 5]!]!) == m2
}

// tests/mat2.rs:446
fn test_from_mat3a_minor() {
	m3 := m3_from_2d(mat2_array3x3)
	for i in 0 .. 3 {
		for j in 0 .. 3 {
			m2 := mat2_from_mat3a_minor(m3.to_mat3a(), i, j)
			check_matrix_minor3(m2, m3, i, j)
		}
	}
}

// tests/mat2.rs:459
fn test_as() {
	assert dmat2_from_cols_array([1.0, 2.0, 3.0, 4.0]!) == mat2_from_cols_array([
		f32(1),
		2,
		3,
		4,
	]!).as_dmat2()
	assert mat2_from_cols_array([f32(1), 2, 3, 4]!) == dmat2_from_cols_array([1.0, 2.0, 3.0, 4.0]!).as_mat2()
}

// The f32 constants, `mat2(…)`, Display and the bridges to `Mat2T[f32]`
// (mat2_test.v's test_mat2_fmt and constants, for the f32 parts).
fn test_mat2_simd_constants_and_conversions() {
	assert mat2_identity == m2_identity()
	assert Mat2{} == mat2_zero
	assert mat2_nan.is_nan()
	assert mat2(vec2(1, 2), vec2(3, 4)) == mat2_from_cols_array([f32(1), 2, 3, 4]!)
	a := mat2_from_cols_array_2d([[f32(1), 2]!, [f32(3), 4]!]!)
	assert '${a}' == '[[1, 2], [3, 4]]'
	assert a.str_prec(2) == '[[1.00, 2.00], [3.00, 4.00]]'
	assert a.to_mat2t().as_mat2() == a
	assert a.to_mat2t() == mat2t_from_cols_array_2d[f32]([[f32(1), 2]!, [f32(3), 4]!]!)
	assert mat2_sum([a, a]) == a + a
	assert mat2_product([a, mat2_identity]) == a
	assert mat3_from_mat2(a) == mat3t_from_mat2[f32](a.to_mat2t())
	mut c := a
	mut col := c.col_mut(1)
	unsafe {
		*col = vec2(0, 0)
	}
	assert c.y_axis == vec2_zero
	c.set_row(0, vec2(9, 9))
	assert c.row(0) == vec2(9, 9)
}
