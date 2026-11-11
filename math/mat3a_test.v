// Ports of glam 0.33.12's tests/mat3.rs for Mat3A: `mod mat3a` (:588:
// test_align, test_mul_vec3a, test_mul_transpose_vec3a, test_as and
// `impl_mat3_tests!(f32, mat3a, Mat3A, Mat2, Mat4, Quat, vec3a, Vec3, Vec2)`).
// The macro's helpers are mat3_test.v's generic `check_*[T]` rewritten for
// Mat3A by script (Mat3T[T] -> Mat3A, Mat4T[T] -> Mat4, QuatT[T] -> Quat,
// T -> f32; README, T4b), with the same values and line citations; columns,
// rows and the diagonal are `Vec3A`, as in glam. Not ported: as for
// mat3_test.v.
//
// V compiles each `_test.v` file on its own, so the helpers are repeated.
module math

const mat3_identity_3x3 = [[1.0, 0.0, 0.0]!, [0.0, 1.0, 0.0]!, [0.0, 0.0, 1.0]!]!
const mat3_array3x3 = [[1.0, 2.0, 3.0]!, [4.0, 5.0, 6.0]!, [7.0, 8.0, 9.0]!]!
const mat3_array1x9 = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0]!

fn glam_eps() f32 {
	return f32(f32_epsilon)
}

fn min_positive_of() f32 {
	return f32_min_positive
}

fn max_of() f32 {
	return f32_max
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

fn v3(x f32, y f32, z f32) Vec3A {
	return Vec3A{x, y, z, 0}
}

fn a9(a [9]f64) [9]f32 {
	return [f32(a[0]), f32(a[1]), f32(a[2]), f32(a[3]), f32(a[4]), f32(a[5]), f32(a[6]), f32(a[7]),
		f32(a[8])]!
}

fn a3x3(a [3][3]f64) [3][3]f32 {
	return [[f32(a[0][0]), f32(a[0][1]), f32(a[0][2])]!, [f32(a[1][0]), f32(a[1][1]), f32(a[1][2])]!,
		[f32(a[2][0]), f32(a[2][1]), f32(a[2][2])]!]!
}

fn m3_from_2d(a [3][3]f64) Mat3A {
	return mat3a_from_cols_array_2d(a3x3(a))
}

fn m3_identity() Mat3A {
	return mat3a_from_diagonal(v3(f32(1), f32(1), f32(1)).to_vec3())
}

fn m3_zero() Mat3A {
	return Mat3A{}
}

// tests/mat3.rs:16
fn check_inverse_tiny_entries() {
	t := min_positive_of() / f32(8)
	m := mat3a_from_diagonal(v3(t, f32(1), f32(1)).to_vec3())
	assert m.try_inverse() == none
	assert m.inverse_or_zero() == m3_zero()
}

fn test_inverse_tiny_entries() {
	check_inverse_tiny_entries()
}

// tests/mat3.rs:26
fn check_inverse_cofactor_overflow() {
	a := s_sqrt(max_of()) * f32(2)
	m := mat3a_from_diagonal(v3(a, a, f32(1) / a).to_vec3())
	assert s_is_finite(m.determinant())
	assert s_is_finite(f32(1) / m.determinant())
	assert m.try_inverse() == none
	assert m.inverse_or_zero() == m3_zero()
}

fn test_inverse_cofactor_overflow() {
	check_inverse_cofactor_overflow()
}

// tests/mat3.rs:38
fn check_const() {
	m0 := mat3a_from_cols(v3(f32(1), f32(2), f32(3)), v3(f32(4), f32(5), f32(6)), v3(f32(7), f32(8),
		f32(9)))
	m1 := mat3a_from_cols_array(a9(mat3_array1x9))
	m2 := m3_from_2d(mat3_array3x3)
	assert m0.to_cols_array() == a9(mat3_array1x9)
	assert m1.to_cols_array() == a9(mat3_array1x9)
	assert m2.to_cols_array() == a9(mat3_array1x9)
}

fn test_const() {
	check_const()
}

// tests/mat3.rs:52
fn check_mat3_identity() {
	identity := m3_identity()
	assert identity == mat3a_from_cols_array(a9([1.0, 0, 0, 0, 1, 0, 0, 0, 1]!))
	assert identity.to_cols_array_2d() == a3x3(mat3_identity_3x3)
	assert m3_from_2d(mat3_identity_3x3) == identity
	assert identity * identity == identity
	assert mat3a_from_diagonal(v3(f32(1), f32(1), f32(1)).to_vec3()) == identity
}

fn test_mat3_identity() {
	check_mat3_identity()
	assert mat3a_identity == m3_identity()
}

// tests/mat3.rs:81
fn check_mat3_accessors() {
	mut m := m3_zero()
	m.x_axis = v3(f32(1), f32(2), f32(3))
	m.y_axis = v3(f32(4), f32(5), f32(6))
	m.z_axis = v3(f32(7), f32(8), f32(9))
	assert m3_from_2d(mat3_array3x3) == m
	assert m.x_axis == v3(f32(1), f32(2), f32(3))
	assert m.y_axis == v3(f32(4), f32(5), f32(6))
	assert m.z_axis == v3(f32(7), f32(8), f32(9))

	assert m.col(0) == v3(f32(1), f32(2), f32(3))
	assert m.col(1) == v3(f32(4), f32(5), f32(6))
	assert m.col(2) == v3(f32(7), f32(8), f32(9))

	assert m.row(0) == v3(f32(1), f32(4), f32(7))
	assert m.row(1) == v3(f32(2), f32(5), f32(8))
	assert m.row(2) == v3(f32(3), f32(6), f32(9))

	// glam's `zyx` swizzle, which Bevy does not use (spec §3.2)
	for i in 0 .. 3 {
		c := m.col(i)
		mut p := m.col_mut(i)
		unsafe {
			*p = v3(c.z, c.y, c.x)
		}
	}
	assert m.col(0) == v3(f32(3), f32(2), f32(1))
	assert m.col(1) == v3(f32(6), f32(5), f32(4))
	assert m.col(2) == v3(f32(9), f32(8), f32(7))
}

fn test_mat3_accessors() {
	check_mat3_accessors()
}

// tests/mat3.rs:114
fn check_mat3_rows() {
	row_major := a9([1.0, 4.0, 7.0, 2.0, 5.0, 8.0, 3.0, 6.0, 9.0]!)
	m := mat3a_from_cols_array(a9(mat3_array1x9))

	assert m.to_rows_array() == row_major
	assert m == mat3a_from_rows_array(row_major)
	assert m == mat3a_from_rows_slice(row_major[..])
	assert m == mat3a_from_rows(m.row(0), m.row(1), m.row(2))

	// rows are just the columns of the transpose
	assert m.to_rows_array() == m.transpose().to_cols_array()
	assert mat3a_from_rows_array(a9(mat3_array1x9)) == mat3a_from_cols_array(a9(mat3_array1x9)).transpose()

	mut m2 := m3_zero()
	m2.set_row(0, m.row(0))
	m2.set_row(1, m.row(1))
	m2.set_row(2, m.row(2))
	assert m == m2

	m0 := mat3a_from_rows(v3(f32(1), f32(4), f32(7)), v3(f32(2), f32(5), f32(8)), v3(f32(3), f32(6),
		f32(9)))
	m1 := mat3a_from_rows_array(row_major)
	m3 := mat3a_from_rows_slice(row_major[..])
	assert m0.to_cols_array() == a9(mat3_array1x9)
	assert m1.to_cols_array() == a9(mat3_array1x9)
	assert m3.to_cols_array() == a9(mat3_array1x9)
	assert m0.to_rows_array() == row_major
}

fn test_mat3_rows() {
	check_mat3_rows()
}

// tests/mat3.rs:159
fn check_mat3_from_axes() {
	a := m3_from_2d(mat3_array3x3)
	assert a.to_cols_array_2d() == a3x3(mat3_array3x3)
	b := mat3a_from_cols(v3(f32(1), f32(2), f32(3)), v3(f32(4), f32(5), f32(6)), v3(f32(7), f32(8),
		f32(9)))
	assert a == b
	d := b.to_cols_array()
	f := mat3a_from_cols_array(d)
	assert b == f
}

fn test_mat3_from_axes() {
	check_mat3_from_axes()
}

// tests/mat3.rs:179
fn check_from_rotation() {
	eps := glam_eps()
	rot_x1 := mat3a_from_rotation_x(deg(f32(180)))
	rot_x2 := mat3a_from_axis_angle(v3(f32(1), f32(0), f32(0)).to_vec3(), deg(f32(180)))
	assert rot_x1.abs_diff_eq(rot_x2, eps)

	rot_y1 := mat3a_from_rotation_y(deg(f32(180)))
	rot_y2 := mat3a_from_axis_angle(v3(f32(0), f32(1), f32(0)).to_vec3(), deg(f32(180)))
	assert rot_y1.abs_diff_eq(rot_y2, eps)

	rot_z1 := mat3a_from_rotation_z(deg(f32(180)))
	rot_z2 := mat3a_from_axis_angle(v3(f32(0), f32(0), f32(1)).to_vec3(), deg(f32(180)))
	assert rot_z1.abs_diff_eq(rot_z2, eps)

	rot_x3 := mat3a_from_quat(quat_from_rotation_x(deg(f32(180))))
	assert rot_x1.abs_diff_eq(rot_x3, eps)
	rot_y3 := mat3a_from_quat(quat_from_rotation_y(deg(f32(180))))
	assert rot_y1.abs_diff_eq(rot_y3, eps)
	rot_z3 := mat3a_from_quat(quat_from_rotation_z(deg(f32(180))))
	assert rot_z1.abs_diff_eq(rot_z3, eps)
}

fn test_from_rotation() {
	check_from_rotation()
}

// tests/mat3.rs:202
fn check_diagonal() {
	m := mat3a_from_cols_array(a9(mat3_array1x9))
	assert m.diagonal() == v3(f32(1), f32(5), f32(9))
}

fn test_diagonal() {
	check_diagonal()
}

// tests/mat3.rs:207
fn check_mat3_mul_vec3() {
	m := mat3a_from_axis_angle(v3(f32(0), f32(0), f32(1)).to_vec3(), deg(f32(90)))
	neg_x := v3(f32(-1), f32(0), f32(0))
	assert neg_x.abs_diff_eq(m.mul_vec3a(v3(f32(0), f32(1), f32(0))), glam_eps())
}

fn test_mat3_mul_vec3() {
	check_mat3_mul_vec3()
}

// tests/mat3.rs:217
fn check_mat3_mul_transpose_vec3() {
	v := v3(f32(1), f32(2), f32(3))
	m := mat3a_from_cols_array(a9(mat3_array1x9))
	assert m.transpose().mul_vec3a(v) == m.mul_transpose_vec3a(v)
}

fn test_mat3_mul_transpose_vec3() {
	check_mat3_mul_transpose_vec3()
}

// tests/mat3.rs:223
fn check_mat3_mul_diagonal() {
	v := v3(f32(1), f32(2), f32(3))
	assert m3_identity() * mat3a_from_diagonal(v.to_vec3()) == m3_identity().mul_diagonal_scale(v.to_vec3())
}

fn test_mat3_mul_diagonal() {
	check_mat3_mul_diagonal()
}

// tests/mat3.rs:231
fn check_mat3_transform2d() {
	zero := Vec2{}
	x := v2(f32(1), f32(0))
	y := v2(f32(0), f32(1))
	mut m := mat3a_from_translation(v2(f32(2), f32(4)))
	assert m.transform_vector2(zero) == zero
	assert m.transform_point2(zero) == v2(f32(2), f32(4))
	assert m.transform_point2(v2(f32(-2), f32(-4))) == zero

	m = mat3a_from_angle(deg(f32(90)))
	assert y.abs_diff_eq(m.transform_vector2(x), f32(1e-7))
	assert y.abs_diff_eq(m.transform_point2(x), f32(1e-7))

	m = mat3a_from_scale(v2(f32(2), f32(4)))
	assert m.transform_vector2(x) == v2(f32(2), f32(0))
	assert m.transform_vector2(y) == v2(f32(0), f32(4))
	assert m.transform_point2(x) == v2(f32(2), f32(0))
	assert m.transform_point2(y) == v2(f32(0), f32(4))

	m = mat3a_from_scale_angle_translation(v2(f32(0.5), f32(1.5)), deg(f32(90)), v2(f32(1),
		f32(2)))
	result2 := m.transform_vector2(y)
	assert v2(f32(-1.5), f32(0)).abs_diff_eq(result2, f32(1.0e-6))
	assert result2.abs_diff_eq(m.mul_vec3a(y.extend(f32(0)).to_vec3a()).truncate(), glam_eps())

	result3 := m.transform_point2(y)
	assert v2(f32(-0.5), f32(2)).abs_diff_eq(result3, f32(1.0e-6))
	assert result3.abs_diff_eq(m.mul_vec3a(y.extend(f32(1)).to_vec3a()).truncate(), glam_eps())
}

fn test_mat3_transform2d() {
	check_mat3_transform2d()
}

// tests/mat3.rs:265
fn check_from_ypr() {
	eps := glam_eps()
	zero := deg(f32(0))
	yaw := deg(f32(30))
	pitch := deg(f32(60))
	roll := deg(f32(90))
	y0 := mat3a_from_rotation_y(yaw)
	y1 := mat3a_from_euler(.yxz, yaw, zero, zero)
	assert y0.abs_diff_eq(y1, eps)

	x0 := mat3a_from_rotation_x(pitch)
	x1 := mat3a_from_euler(.yxz, zero, pitch, zero)
	assert x0.abs_diff_eq(x1, eps)

	z0 := mat3a_from_rotation_z(roll)
	z1 := mat3a_from_euler(.yxz, zero, zero, roll)
	assert z0.abs_diff_eq(z1, eps)

	yx0 := y0 * x0
	yx1 := mat3a_from_euler(.yxz, yaw, pitch, zero)
	assert yx0.abs_diff_eq(yx1, f32(1e-6))

	yxz0 := y0 * x0 * z0
	yxz1 := mat3a_from_euler(.yxz, yaw, pitch, roll)
	assert yxz0.abs_diff_eq(yxz1, f32(1e-6))
}

fn test_from_ypr() {
	check_from_ypr()
}

// tests/mat3.rs:292
fn check_from_diagonal() {
	m := mat3a_from_diagonal(v3(f32(2), f32(4), f32(8)).to_vec3())
	eps := glam_eps()
	assert m.mul_vec3a(v3(f32(1), f32(1), f32(1))).abs_diff_eq(v3(f32(2), f32(4), f32(8)), eps)
	assert v3(f32(2), f32(0), f32(0)).abs_diff_eq(m.x_axis, eps)
	assert v3(f32(0), f32(4), f32(0)).abs_diff_eq(m.y_axis, eps)
	assert v3(f32(0), f32(0), f32(8)).abs_diff_eq(m.z_axis, eps)
}

fn test_from_diagonal() {
	check_from_diagonal()
}

// tests/mat3.rs:300
fn check_from_mat2() {
	m2 := mat2_from_cols_array_2d([[f32(1), f32(2)]!, [f32(3), f32(4)]!]!)
	m3 := mat3a_from_mat2(m2)
	assert m3_from_2d([[1.0, 2.0, 0.0]!, [3.0, 4.0, 0.0]!, [0.0, 0.0, 1.0]!]!) == m3
}

fn test_from_mat2() {
	check_from_mat2()
}

// tests/mat3.rs:309
fn check_from_mat4() {
	m4 := m4_from_2d()
	m3 := mat3a_from_mat4(m4)
	assert m3_from_2d([[1.0, 2.0, 3.0]!, [5.0, 6.0, 7.0]!, [9.0, 10.0, 11.0]!]!) == m3
}

fn test_from_mat4() {
	check_from_mat4()
}

// m4_from_2d is tests/mat3.rs's `ARRAY4X4` as a Mat4T.
fn m4_from_2d() Mat4 {
	mut m := [16]f32{}
	for i in 0 .. 16 {
		m[i] = f32(i + 1)
	}
	return mat4_from_cols_array(m)
}

// tests/mat3.rs:318 (`test_matrix_minor!`, tests/support/macros.rs:555)
fn check_from_mat4_minor() {
	m4 := m4_from_2d()
	for i in 0 .. 4 {
		for j in 0 .. 4 {
			m3 := mat3a_from_mat4_minor(m4, i, j)
			mut yy := 0
			for y in 0 .. 4 {
				if y != j {
					mut xx := 0
					for x in 0 .. 4 {
						if x != i {
							assert m3.col(xx).get(yy) == m4.col(x).get(y)
							xx++
						}
					}
					yy++
				}
			}
		}
	}
}

fn test_from_mat4_minor() {
	check_from_mat4_minor()
}

// tests/mat3.rs:330
fn check_mat3_transpose() {
	m := mat3a_from_cols(v3(f32(1), f32(2), f32(3)), v3(f32(4), f32(5), f32(6)), v3(f32(7), f32(8),
		f32(9)))
	mt := m.transpose()
	assert mt.x_axis == v3(f32(1), f32(4), f32(7))
	assert mt.y_axis == v3(f32(2), f32(5), f32(8))
	assert mt.z_axis == v3(f32(3), f32(6), f32(9))
}

fn test_mat3_transpose() {
	check_mat3_transpose()
}

// tests/mat3.rs:342
fn check_mat3_det() {
	assert m3_zero().determinant() == f32(0)
	assert m3_identity().determinant() == f32(1)
	assert mat3a_from_rotation_x(deg(f32(90))).determinant() == f32(1)
	assert mat3a_from_rotation_y(deg(f32(180))).determinant() == f32(1)
	assert mat3a_from_rotation_z(deg(f32(270))).determinant() == f32(1)
	assert mat3a_from_diagonal(v3(f32(2), f32(2), f32(2)).to_vec3()).determinant() == f32(2) * f32(2) * f32(2)
}

fn test_mat3_det() {
	check_mat3_det()
}

// tests/mat3.rs:354
fn check_mat3_inverse() {
	eps := glam_eps()
	identity := m3_identity()
	assert m3_zero().try_inverse() == none
	assert m3_zero().inverse_or_zero() == m3_zero()
	assert identity.try_inverse() or { m3_zero() } == identity
	assert identity.inverse_or_zero() == identity
	assert identity.inverse() == identity

	rotz := mat3a_from_rotation_z(deg(f32(90)))
	assert rotz.try_inverse() != none
	rotz_inv := rotz.inverse()
	assert identity.abs_diff_eq(rotz * rotz_inv, eps)
	assert identity.abs_diff_eq(rotz_inv * rotz, eps)

	scale := mat3a_from_diagonal(v3(f32(4), f32(5), f32(6)).to_vec3())
	assert scale.try_inverse() != none
	scale_inv := scale.inverse()
	assert identity.abs_diff_eq(scale * scale_inv, eps)
	assert identity.abs_diff_eq(scale_inv * scale, eps)

	m := scale * rotz
	assert m.try_inverse() != none
	m_inv := m.inverse()
	assert identity.abs_diff_eq(m * m_inv, eps)
	assert identity.abs_diff_eq(m_inv * m, eps)
	assert m_inv.abs_diff_eq(rotz_inv * scale_inv, eps)
}

fn test_mat3_inverse() {
	check_mat3_inverse()
}

// tests/mat3.rs:386
fn check_mat3_ops() {
	m0 := m3_from_2d(mat3_array3x3)
	m0x2 := m3_from_2d([[2.0, 4.0, 6.0]!, [8.0, 10.0, 12.0]!, [14.0, 16.0, 18.0]!]!)
	m0_neg := m3_from_2d([[-1.0, -2.0, -3.0]!, [-4.0, -5.0, -6.0]!, [-7.0, -8.0, -9.0]!]!)
	m0_recip := mat3a_from_cols_array_2d([
		[f32(1) / f32(1), f32(1) / f32(2), f32(1) / f32(3)]!,
		[f32(1) / f32(4), f32(1) / f32(5), f32(1) / f32(6)]!,
		[f32(1) / f32(7), f32(1) / f32(8), f32(1) / f32(9)]!,
	]!)

	assert m0.mul_scalar(f32(2)) == m0x2
	assert m0x2.div_scalar(f32(2)) == m0
	assert m0.recip() == m0_recip
	assert m0.rdiv_scalar(f32(1)) == m0_recip
	assert m0.add_mat3(m0) == m0x2
	assert m0 + m0 == m0x2
	assert m0.sub_mat3(m0) == m3_zero()
	assert m0 - m0 == m3_zero()
	assert m0.neg() == m0_neg
	identity := m3_identity()
	assert m0.abs_diff_eq(m0.mul_mat3(identity), glam_eps())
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
	assert m1 == m3_zero()
	m1 = identity
	m1 *= m0
	assert m1 == m0
}

fn test_mat3_ops() {
	check_mat3_ops()
}

// tests/mat3.rs:489
fn check_mat3_abs() {
	a := m3_from_2d(mat3_array3x3)
	b := a.neg()
	assert b.abs() == a
}

fn test_mat3_abs() {
	check_mat3_abs()
}

// tests/mat3.rs:509
fn check_mat3_to_from_slice() {
	m := mat3a_from_cols_slice(a9(mat3_array1x9)[..])
	assert m == mat3a_from_cols_array(a9(mat3_array1x9))
	mut out := []f32{len: 9}
	m.write_cols_to_slice(mut out)
	assert out == a9(mat3_array1x9)[..]
}

fn test_mat3_to_from_slice() {
	check_mat3_to_from_slice()
}

// tests/mat3.rs:520
fn check_sum() {
	id := m3_identity()
	mut ms := []Mat3A{}
	ms << id
	ms << id
	assert mat3a_sum(ms) == id + id
}

fn test_sum() {
	check_sum()
}

// tests/mat3.rs:526
fn check_product() {
	two := m3_identity() + m3_identity()
	mut ms := []Mat3A{}
	ms << two
	ms << two
	assert mat3a_product(ms) == two * two
}

fn test_product() {
	check_product()
}

// tests/mat3.rs:532
fn check_mat3_is_finite() {
	identity := m3_identity()
	assert identity.is_finite()
	assert !identity.mul_scalar(inf_of()).is_finite()
	assert !identity.mul_scalar(-inf_of()).is_finite()
	assert !identity.mul_scalar(nan_of()).is_finite()
}

fn test_mat3_is_finite() {
	check_mat3_is_finite()
}

// Not in glam's tests (its `camera` tests cover them, T3b): the deprecated
// `look_to_*` / `look_at_*` rotations are orthonormal, map the view direction
// to -z (right-handed) or +z (left-handed), and agree with each other.
fn check_look() {
	eps := f32(1e-6)
	eye := v3(f32(1), f32(2), f32(3))
	center := v3(f32(4), f32(-2), f32(3))
	up := v3(f32(0), f32(1), f32(0))
	dir := (center - eye).normalize()
	rh := mat3a_look_at_rh(eye.to_vec3(), center.to_vec3(), up.to_vec3())
	assert rh.abs_diff_eq(mat3a_look_to_rh(dir.to_vec3(), up.to_vec3()), eps)
	assert rh.mul_vec3a(dir).abs_diff_eq(v3(f32(0), f32(0), f32(-1)), eps)
	assert (rh * rh.transpose()).abs_diff_eq(m3_identity(), eps)
	lh := mat3a_look_at_lh(eye.to_vec3(), center.to_vec3(), up.to_vec3())
	assert lh.abs_diff_eq(mat3a_look_to_lh(dir.to_vec3(), up.to_vec3()), eps)
	assert lh.mul_vec3a(dir).abs_diff_eq(v3(f32(0), f32(0), f32(1)), eps)
}

fn test_look() {
	check_look()
}

// --- Mat3A specifics (tests/mat3.rs:588 `mod mat3a`) ------------------------------

struct AlignProbeM3A {
	b u8
	m Mat3A
}

// tests/mat3.rs:592
fn test_align() {
	assert sizeof(Mat3A) == 48
	assert __offsetof(AlignProbeM3A, m) == 16
	assert __offsetof(Mat3A, y_axis) == 16
	assert __offsetof(Mat3A, z_axis) == 32
}

// tests/mat3.rs:598
fn test_mul_vec3a() {
	mat_a := mat3a_from_axis_angle(vec3_z, deg(f32(90)))
	assert vec3a(-1, 0, 0).abs_diff_eq(mat_a.mul_vec3a(vec3a_y), glam_eps())
	assert vec3(-1, 0, 0).abs_diff_eq(mat_a.mul_vec3(vec3_y), glam_eps())
}

// tests/mat3.rs:604
fn test_mul_transpose_vec3a() {
	v := vec3a(1, 2, 3)
	m := mat3a_from_cols_array([f32(1), 2, 3, 4, 5, 6, 7, 8, 9]!)
	assert m.transpose().mul_vec3a(v) == m.mul_transpose_vec3a(v)
	assert m.transpose().mul_vec3(v.to_vec3()) == m.mul_transpose_vec3(v.to_vec3())
}

// tests/mat3.rs:611
fn test_as() {
	assert dmat3_from_cols_array([1.0, 2, 3, 4, 5, 6, 7, 8, 9]!) == mat3a_from_cols_array([
		f32(1),
		2,
		3,
		4,
		5,
		6,
		7,
		8,
		9,
	]!).as_dmat3()
}

// The constants, `mat3a(…)`, Display, and the bridges to Mat3 (glam's
// `From<Mat3> for Mat3A` and back) and to `Mat3::mul_vec3a` (tests/mat3.rs:565).
fn test_mat3a_constants_and_conversions() {
	assert mat3a_identity == m3_identity()
	assert Mat3A{} == mat3a_zero
	assert mat3a_nan.is_nan()
	assert !mat3a_nan.is_finite()
	assert mat3a(vec3a(1, 2, 3), vec3a(4, 5, 6), vec3a(7, 8, 9)) == mat3a_from_cols_array([
		f32(1),
		2,
		3,
		4,
		5,
		6,
		7,
		8,
		9,
	]!)
	m := mat3a_from_cols_array([f32(1), 2, 3, 4, 5, 6, 7, 8, 9]!)
	assert '${m}' == '[[1, 2, 3], [4, 5, 6], [7, 8, 9]]'
	assert m.str_prec(1) == '[[1.0, 2.0, 3.0], [4.0, 5.0, 6.0], [7.0, 8.0, 9.0]]'
	assert m.to_mat3().to_mat3a() == m
	assert m.to_mat3() == mat3_from_cols_array([f32(1), 2, 3, 4, 5, 6, 7, 8, 9]!)
	assert mat3a_sum([m, m]) == m + m
	assert mat3a_product([m, mat3a_identity]) == m
	// tests/mat3.rs:565 (`mod mat3`): Mat3 * Vec3A
	mat_a := mat3_from_axis_angle(vec3_z, deg(f32(90)))
	assert vec3a(-1, 0, 0).abs_diff_eq(mat_a.mul_vec3a(vec3a_y), glam_eps())
	// Euler conversions forward to Mat3's (euler_test.v runs glam's
	// tests/euler.rs:281 `mod mat3a` round trips for Mat3A)
	for order in [EulerRot.xyz, .zyx, .yxz, .zxz, .xyz_ex, .zyx_ex] {
		r := mat3a_from_euler(order, f32(0.1), f32(0.2), f32(0.3))
		assert r == mat3_from_euler(order, f32(0.1), f32(0.2), f32(0.3)).to_mat3a()
		a, b, c := r.to_euler(order)
		a3, b3, c3 := r.to_mat3().to_euler(order)
		assert a == a3 && b == b3 && c == c3
		// the angles rebuild the same rotation
		assert mat3a_from_euler(order, a, b, c).abs_diff_eq(r, 1e-6)
	}
	mut c := m
	mut col := c.col_mut(0)
	unsafe {
		*col = vec3a_zero
	}
	assert c.x_axis == vec3a_zero
	c.set_row(2, vec3a(9, 9, 9))
	assert c.row(2) == vec3a(9, 9, 9)
	assert c.diagonal() == vec3a(0, 5, 9)
}
