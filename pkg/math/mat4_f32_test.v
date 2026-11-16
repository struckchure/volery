// Ports of glam 0.33.12's tests/mat4.rs for the SIMD-layout f32 Mat4: `mod
// mat4` (:819: test_align, test_from_mat3a, test_transform_vec3a, test_as and
// `impl_mat4_tests!(f32, mat4, vec4, vec3, Mat4, Mat3, Quat, Vec4, Vec3)`).
// The macro's helpers are mat4_test.v's generic `check_*[T]` rewritten for
// Mat4 by script (Mat4T[T] -> Mat4, Vec4T[T] -> Vec4, QuatT[T] -> Quat,
// T -> f32; README, T4b), with the same values and line citations. Not
// ported: as for mat4_test.v.
//
// V compiles each `_test.v` file on its own, so the helpers are repeated.
module math

import volery.pkg.math.libm

const mat4_identity_4x4 = [[1.0, 0.0, 0.0, 0.0]!, [0.0, 1.0, 0.0, 0.0]!, [0.0, 0.0, 1.0, 0.0]!,
	[0.0, 0.0, 0.0, 1.0]!]!
const mat4_array4x4 = [[1.0, 2.0, 3.0, 4.0]!, [5.0, 6.0, 7.0, 8.0]!, [9.0, 10.0, 11.0, 12.0]!,
	[13.0, 14.0, 15.0, 16.0]!]!
const mat4_array1x16 = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 13.0, 14.0,
	15.0, 16.0]!
const mat4_array3x3 = [[1.0, 2.0, 3.0]!, [4.0, 5.0, 6.0]!, [7.0, 8.0, 9.0]!]!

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

fn v3(x f32, y f32, z f32) Vec3 {
	return Vec3{x, y, z}
}

fn v4(x f32, y f32, z f32, w f32) Vec4 {
	return Vec4{x, y, z, w}
}

fn a16(a [16]f64) [16]f32 {
	mut r := [16]f32{}
	for i in 0 .. 16 {
		r[i] = f32(a[i])
	}
	return r
}

fn a4x4(a [4][4]f64) [4][4]f32 {
	mut r := [4][4]f32{}
	for i in 0 .. 4 {
		for j in 0 .. 4 {
			r[i][j] = f32(a[i][j])
		}
	}
	return r
}

fn m4_from_2d(a [4][4]f64) Mat4 {
	return mat4_from_cols_array_2d(a4x4(a))
}

fn m3_from_2d(a [3][3]f64) Mat3 {
	return Mat3{v3(f32(a[0][0]), f32(a[0][1]), f32(a[0][2])), v3(f32(a[1][0]), f32(a[1][1]),
		f32(a[1][2])), v3(f32(a[2][0]), f32(a[2][1]), f32(a[2][2]))}
}

fn m4_identity() Mat4 {
	return mat4_from_diagonal(v4(f32(1), f32(1), f32(1), f32(1)))
}

fn m4_zero() Mat4 {
	return Mat4{}
}

// wzyx is glam's `wzyx` swizzle, which Bevy does not use (spec §3.2).
fn wzyx(v Vec4) Vec4 {
	return v4(v.w, v.z, v.y, v.x)
}

// tests/mat4.rs:23
fn check_inverse_tiny_entries() {
	t := min_positive_of() / f32(8)
	m := mat4_from_diagonal(v4(t, f32(1), f32(1), f32(1)))
	assert m.try_inverse() == none
	assert m.inverse_or_zero() == m4_zero()
}

fn test_inverse_tiny_entries() {
	check_inverse_tiny_entries()
}

// tests/mat4.rs:33
fn check_inverse_cofactor_overflow() {
	a := s_sqrt(max_of()) * f32(2)
	m := mat4_from_diagonal(v4(a, a, f32(1) / a, f32(1)))
	assert s_is_finite(m.determinant())
	assert s_is_finite(f32(1) / m.determinant())
	assert m.try_inverse() == none
	assert m.inverse_or_zero() == m4_zero()
}

fn test_inverse_cofactor_overflow() {
	check_inverse_cofactor_overflow()
}

// tests/mat4.rs:45
fn check_const() {
	m0 := mat4_from_cols(v4(f32(1), f32(2), f32(3), f32(4)), v4(f32(5), f32(6), f32(7), f32(8)),
		v4(f32(9), f32(10), f32(11), f32(12)), v4(f32(13), f32(14), f32(15), f32(16)))
	m1 := mat4_from_cols_array(a16(mat4_array1x16))
	m2 := m4_from_2d(mat4_array4x4)
	assert m0.to_cols_array() == a16(mat4_array1x16)
	assert m1.to_cols_array() == a16(mat4_array1x16)
	assert m2.to_cols_array() == a16(mat4_array1x16)
}

fn test_const() {
	check_const()
}

// tests/mat4.rs:60
fn check_mat4_identity() {
	identity := m4_identity()
	assert identity == mat4_from_cols_array(a16([1.0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0,
		1]!))
	assert identity.to_cols_array_2d() == a4x4(mat4_identity_4x4)
	assert m4_from_2d(mat4_identity_4x4) == identity
	assert identity * identity == identity
	assert mat4_from_diagonal(v4(f32(1), f32(1), f32(1), f32(1))) == identity
}

fn test_mat4_identity() {
	check_mat4_identity()
}

// tests/mat4.rs:95
fn check_mat4_accessors() {
	mut m := m4_zero()
	m.x_axis = v4(f32(1), f32(2), f32(3), f32(4))
	m.y_axis = v4(f32(5), f32(6), f32(7), f32(8))
	m.z_axis = v4(f32(9), f32(10), f32(11), f32(12))
	m.w_axis = v4(f32(13), f32(14), f32(15), f32(16))
	assert m4_from_2d(mat4_array4x4) == m
	assert m.x_axis == v4(f32(1), f32(2), f32(3), f32(4))
	assert m.y_axis == v4(f32(5), f32(6), f32(7), f32(8))
	assert m.z_axis == v4(f32(9), f32(10), f32(11), f32(12))
	assert m.w_axis == v4(f32(13), f32(14), f32(15), f32(16))

	assert m.col(0) == v4(f32(1), f32(2), f32(3), f32(4))
	assert m.col(1) == v4(f32(5), f32(6), f32(7), f32(8))
	assert m.col(2) == v4(f32(9), f32(10), f32(11), f32(12))
	assert m.col(3) == v4(f32(13), f32(14), f32(15), f32(16))

	assert m.row(0) == v4(f32(1), f32(5), f32(9), f32(13))
	assert m.row(1) == v4(f32(2), f32(6), f32(10), f32(14))
	assert m.row(2) == v4(f32(3), f32(7), f32(11), f32(15))
	assert m.row(3) == v4(f32(4), f32(8), f32(12), f32(16))

	for i in 0 .. 4 {
		c := m.col(i)
		mut p := m.col_mut(i)
		unsafe {
			*p = wzyx(c)
		}
	}
	assert m.col(0) == v4(f32(4), f32(3), f32(2), f32(1))
	assert m.col(1) == v4(f32(8), f32(7), f32(6), f32(5))
	assert m.col(2) == v4(f32(12), f32(11), f32(10), f32(9))
	assert m.col(3) == v4(f32(16), f32(15), f32(14), f32(13))
}

fn test_mat4_accessors() {
	check_mat4_accessors()
}

// tests/mat4.rs:134
fn check_mat4_rows() {
	row_major := a16([1.0, 5.0, 9.0, 13.0, 2.0, 6.0, 10.0, 14.0, 3.0, 7.0, 11.0, 15.0, 4.0, 8.0,
		12.0, 16.0]!)
	m := mat4_from_cols_array(a16(mat4_array1x16))

	assert m.to_rows_array() == row_major
	assert m == mat4_from_rows_array(row_major)
	assert m == mat4_from_rows_slice(row_major[..])
	assert m == mat4_from_rows(m.row(0), m.row(1), m.row(2), m.row(3))

	// rows are just the columns of the transpose
	assert m.to_rows_array() == m.transpose().to_cols_array()
	assert mat4_from_rows_array(a16(mat4_array1x16)) == mat4_from_cols_array(a16(mat4_array1x16)).transpose()

	mut m2 := m4_zero()
	m2.set_row(0, m.row(0))
	m2.set_row(1, m.row(1))
	m2.set_row(2, m.row(2))
	m2.set_row(3, m.row(3))
	assert m == m2

	m0 := mat4_from_rows(v4(f32(1), f32(5), f32(9), f32(13)), v4(f32(2), f32(6), f32(10), f32(14)),
		v4(f32(3), f32(7), f32(11), f32(15)), v4(f32(4), f32(8), f32(12), f32(16)))
	m1 := mat4_from_rows_array(row_major)
	m3 := mat4_from_rows_slice(row_major[..])
	assert m0.to_cols_array() == a16(mat4_array1x16)
	assert m1.to_cols_array() == a16(mat4_array1x16)
	assert m3.to_cols_array() == a16(mat4_array1x16)
	assert m0.to_rows_array() == row_major
}

fn test_mat4_rows() {
	check_mat4_rows()
}

// tests/mat4.rs:186
fn check_mat4_from_axes() {
	a := m4_from_2d(mat4_array4x4)
	assert a.to_cols_array_2d() == a4x4(mat4_array4x4)
	b := mat4_from_cols(v4(f32(1), f32(2), f32(3), f32(4)), v4(f32(5), f32(6), f32(7), f32(8)), v4(f32(9),
		f32(10), f32(11), f32(12)), v4(f32(13), f32(14), f32(15), f32(16)))
	assert a == b
	d := b.to_cols_array()
	f := mat4_from_cols_array(d)
	assert b == f
}

fn test_mat4_from_axes() {
	check_mat4_from_axes()
}

// tests/mat4.rs:213
fn check_mat4_translation() {
	translate := mat4_from_translation(v3(f32(1), f32(2), f32(3)))
	assert mat4_from_cols(v4(f32(1), f32(0), f32(0), f32(0)), v4(f32(0), f32(1), f32(0), f32(0)),
		v4(f32(0), f32(0), f32(1), f32(0)), v4(f32(1), f32(2), f32(3), f32(1))) == translate
}

fn test_mat4_translation() {
	check_mat4_translation()
}

// tests/mat4.rs:226
fn check_from_rotation() {
	eps := glam_eps()
	rot_x1 := mat4_from_rotation_x(deg(f32(180)))
	rot_x2 := mat4_from_axis_angle(v3(f32(1), f32(0), f32(0)), deg(f32(180)))
	assert rot_x1.abs_diff_eq(rot_x2, eps)
	rot_y1 := mat4_from_rotation_y(deg(f32(180)))
	rot_y2 := mat4_from_axis_angle(v3(f32(0), f32(1), f32(0)), deg(f32(180)))
	assert rot_y1.abs_diff_eq(rot_y2, eps)
	rot_z1 := mat4_from_rotation_z(deg(f32(180)))
	rot_z2 := mat4_from_axis_angle(v3(f32(0), f32(0), f32(1)), deg(f32(180)))
	assert rot_z1.abs_diff_eq(rot_z2, eps)

	assert m4_identity().abs_diff_eq(mat4_from_quat(quat_identity), eps)
}

fn test_from_rotation() {
	check_from_rotation()
}

// tests/mat4.rs:243
fn check_from_mat3() {
	m3 := m3_from_2d(mat4_array3x3)
	m4 := mat4_from_mat3(m3)
	assert m4_from_2d([[1.0, 2.0, 3.0, 0.0]!, [4.0, 5.0, 6.0, 0.0]!, [7.0, 8.0, 9.0, 0.0]!,
		[0.0, 0.0, 0.0, 1.0]!]!) == m4

	t := v3(f32(10), f32(11), f32(12))
	m4t := mat4_from_mat3_translation(m3, t)
	assert m4_from_2d([[1.0, 2.0, 3.0, 0.0]!, [4.0, 5.0, 6.0, 0.0]!, [7.0, 8.0, 9.0, 0.0]!,
		[10.0, 11.0, 12.0, 1.0]!]!) == m4t
}

fn test_from_mat3() {
	check_from_mat3()
}

// tests/mat4.rs:268
fn check_diagonal() {
	m := mat4_from_cols_array(a16(mat4_array1x16))
	assert m.diagonal() == v4(f32(1), f32(6), f32(11), f32(16))
}

fn test_diagonal() {
	check_diagonal()
}

// tests/mat4.rs:273
fn check_mat4_mul_vec4() {
	m := mat4_from_axis_angle(v3(f32(0), f32(0), f32(1)), deg(f32(90)))
	neg_x := v4(f32(-1), f32(0), f32(0), f32(0))
	assert neg_x.abs_diff_eq(m.mul_vec4(v4(f32(0), f32(1), f32(0), f32(0))), glam_eps())
}

fn test_mat4_mul_vec4() {
	check_mat4_mul_vec4()
}

// tests/mat4.rs:283
fn check_mat4_mul_transpose_vec4() {
	v := v4(f32(1), f32(2), f32(3), f32(4))
	m := mat4_from_cols_array(a16(mat4_array1x16))
	assert m.transpose().mul_vec4(v) == m.mul_transpose_vec4(v)
}

fn test_mat4_mul_transpose_vec4() {
	check_mat4_mul_transpose_vec4()
}

// tests/mat4.rs:289
fn check_mat4_mul_diagonal() {
	v := v4(f32(1), f32(2), f32(3), f32(4))
	assert m4_identity() * mat4_from_diagonal(v) == m4_identity().mul_diagonal_scale(v)
}

fn test_mat4_mul_diagonal() {
	check_mat4_mul_diagonal()
}

// tests/mat4.rs:294 (the `from_scale_rotation_translation` half came with
// `QuatT` in T3c)
fn check_mat4_transform3d() {
	eps := glam_eps()
	y3 := v3(f32(0), f32(1), f32(0))
	y4 := v4(f32(0), f32(1), f32(0), f32(0))
	m := mat4_from_axis_angle(v3(f32(0), f32(0), f32(1)), deg(f32(90)))
	result3 := m.transform_vector3(y3)
	assert v3(f32(-1), f32(0), f32(0)).abs_diff_eq(result3, eps)
	assert result3.abs_diff_eq(m.mul_vec4(y3.extend(f32(0)).as_vec4()).truncate(), eps)
	result4 := m.mul_vec4(y4)
	assert v4(f32(-1), f32(0), f32(0), f32(0)).abs_diff_eq(result4, eps)
	assert result4.abs_diff_eq(m.mul_vec4(y4), eps)

	m2 := mat4_from_scale_rotation_translation(v3(f32(0.5), f32(1.5), f32(2)), quat_from_rotation_x(deg(f32(90))),
		v3(f32(1), f32(2), f32(3)))
	mut r3 := m2.transform_vector3(y3)
	assert v3(f32(0), f32(0), f32(1.5)).abs_diff_eq(r3, f32(1.0e-6))
	assert r3.abs_diff_eq(m2.mul_vec4(y3.extend(f32(0)).as_vec4()).truncate(), eps)
	r3 = m2.transform_point3(y3)
	assert v3(f32(1), f32(2), f32(4.5)).abs_diff_eq(r3, f32(1.0e-6))
	assert r3.abs_diff_eq(m2.mul_vec4(y3.extend(f32(1)).as_vec4()).truncate(), eps)

	p := mat4_from_cols(v4(f32(8), f32(0), f32(0), f32(0)), v4(f32(0), f32(4), f32(0), f32(0)), v4(f32(0),
		f32(0), f32(2), f32(2)), v4(f32(0), f32(0), f32(0), f32(0)))
	assert v3(f32(4), f32(2), f32(1)).abs_diff_eq(p.project_point3(v3(f32(2), f32(2), f32(2))), eps)
}

fn test_mat4_transform3d() {
	check_mat4_transform3d()
}

// tests/mat4.rs:331
fn check_from_ypr() {
	eps := glam_eps()
	zero := deg(f32(0))
	yaw := deg(f32(30))
	pitch := deg(f32(60))
	roll := deg(f32(90))
	y0 := mat4_from_rotation_y(yaw)
	y1 := mat4_from_euler(.yxz, yaw, zero, zero)
	assert y0.abs_diff_eq(y1, eps)

	x0 := mat4_from_rotation_x(pitch)
	x1 := mat4_from_euler(.yxz, zero, pitch, zero)
	assert x0.abs_diff_eq(x1, eps)

	z0 := mat4_from_rotation_z(roll)
	z1 := mat4_from_euler(.yxz, zero, zero, roll)
	assert z0.abs_diff_eq(z1, eps)

	yx0 := y0 * x0
	yx1 := mat4_from_euler(.yxz, yaw, pitch, zero)
	assert yx0.abs_diff_eq(yx1, f32(1e-6))

	yxz0 := y0 * x0 * z0
	yxz1 := mat4_from_euler(.yxz, yaw, pitch, roll)
	assert yxz0.abs_diff_eq(yxz1, f32(1e-6))
}

fn test_from_ypr() {
	check_from_ypr()
}

// tests/mat4.rs:358
fn check_from_scale() {
	eps := glam_eps()
	m := mat4_from_scale(v3(f32(2), f32(4), f32(8)))
	assert v4(f32(2), f32(0), f32(0), f32(0)).abs_diff_eq(m.x_axis, eps)
	assert v4(f32(0), f32(4), f32(0), f32(0)).abs_diff_eq(m.y_axis, eps)
	assert v4(f32(0), f32(0), f32(8), f32(0)).abs_diff_eq(m.z_axis, eps)
	assert v4(f32(0), f32(0), f32(0), f32(1)).abs_diff_eq(m.w_axis, eps)
	assert m.transform_point3(v3(f32(1), f32(1), f32(1))).abs_diff_eq(v3(f32(2), f32(4), f32(8)), eps)
}

fn test_from_scale() {
	check_from_scale()
}

// tests/mat4.rs:372
fn check_mat4_transpose() {
	m := mat4_from_cols(v4(f32(1), f32(2), f32(3), f32(4)), v4(f32(5), f32(6), f32(7), f32(8)), v4(f32(9),
		f32(10), f32(11), f32(12)), v4(f32(13), f32(14), f32(15), f32(16)))
	mt := m.transpose()
	assert mt.x_axis == v4(f32(1), f32(5), f32(9), f32(13))
	assert mt.y_axis == v4(f32(2), f32(6), f32(10), f32(14))
	assert mt.z_axis == v4(f32(3), f32(7), f32(11), f32(15))
	assert mt.w_axis == v4(f32(4), f32(8), f32(12), f32(16))
}

fn test_mat4_transpose() {
	check_mat4_transpose()
}

// tests/mat4.rs:386
fn check_mat4_det() {
	assert m4_zero().determinant() == f32(0)
	assert m4_identity().determinant() == f32(1)
	assert mat4_from_rotation_x(deg(f32(90))).determinant() == f32(1)
	assert mat4_from_rotation_y(deg(f32(180))).determinant() == f32(1)
	assert mat4_from_rotation_z(deg(f32(270))).determinant() == f32(1)
	assert mat4_from_scale(v3(f32(2), f32(2), f32(2))).determinant() == f32(2) * f32(2) * f32(2)
	assert mat4_from_cols(v4(f32(0), f32(0), f32(0), f32(1)), v4(f32(1), f32(0), f32(0), f32(0)), v4(f32(0),
		f32(0), f32(1), f32(0)), v4(f32(0), f32(1), f32(0), f32(0))).determinant() == f32(1)
}

fn test_mat4_det() {
	check_mat4_det()
}

// tests/mat4.rs:408
fn check_mat4_inverse() {
	eps := glam_eps()
	identity := m4_identity()
	assert m4_zero().try_inverse() == none
	assert m4_zero().inverse_or_zero() == m4_zero()
	assert identity.try_inverse() or { m4_zero() } == identity
	assert identity.inverse_or_zero() == identity
	assert identity.inverse() == identity

	rotz := mat4_from_rotation_z(deg(f32(90)))
	assert rotz.try_inverse() != none
	rotz_inv := rotz.inverse()
	assert identity.abs_diff_eq(rotz * rotz_inv, eps)
	assert identity.abs_diff_eq(rotz_inv * rotz, eps)

	trans := mat4_from_translation(v3(f32(1), f32(2), f32(3)))
	assert trans.try_inverse() != none
	trans_inv := trans.inverse()
	assert identity.abs_diff_eq(trans * trans_inv, eps)
	assert identity.abs_diff_eq(trans_inv * trans, eps)

	scale := mat4_from_scale(v3(f32(4), f32(5), f32(6)))
	assert scale.try_inverse() != none
	scale_inv := scale.inverse()
	assert identity.abs_diff_eq(scale * scale_inv, eps)
	assert identity.abs_diff_eq(scale_inv * scale, eps)

	m := scale * rotz * trans
	assert m.try_inverse() != none
	m_inv := m.inverse()
	assert identity.abs_diff_eq(m * m_inv, f32(1.0e-5))
	assert identity.abs_diff_eq(m_inv * m, f32(1.0e-5))
	assert m_inv.abs_diff_eq(trans_inv * rotz_inv * scale_inv, f32(1.0e-6))

	// Make sure we can invert a "random" matrix:
	r := mat4_from_cols(v4(f32(1), f32(-0.3), f32(1), f32(1)), v4(f32(0.5), f32(0.6), f32(0.7), f32(0.8)),
		v4(f32(-0.9), f32(-0.3), f32(0), f32(12)), v4(f32(0.13), f32(0.14), f32(0.15), f32(0.16)))
	r_inv := r.inverse()
	assert identity.abs_diff_eq(r * r_inv, f32(1.0e-5))
	assert identity.abs_diff_eq(r_inv * r, f32(1.0e-5))
}

fn test_mat4_inverse() {
	check_mat4_inverse()
}

// same_bits reports whether two floats have the same bit pattern
// (`to_bits` equality: -0.0 and 0.0 differ).
fn same_bits(a f32, b f32) bool {
	return libm.f32_to_bits(a) == libm.f32_to_bits(b)
}

fn smallest_subnormal_cbrt() f32 {
	return libm.cbrtf(libm.f32_from_bits(1))
}

// tests/mat4.rs:458
fn check_mat4_decompose_reflections() {
	for i in 0 .. 32 {
		rotation := quat_from_euler(.xyz, (f32(i) - f32(16)) * f32(0.13), (f32(i) - f32(7)) * f32(0.29),
			(f32(i) - f32(23)) * f32(0.37))
		for signs in 0 .. 8 {
			for magnitude in [f32(1.0e-9), f32(1), f32(1.0e9)] {
				scale := v3(if signs & 1 == 0 { magnitude } else { -magnitude }, if signs & 2 == 0 {
					f32(2)
				} else {
					f32(-2)
				}, if signs & 4 == 0 { f32(1) / magnitude } else { f32(-1) / magnitude })
				translation := v3(-f32(0), f32(i), f32(-1.0e10))
				matrix := mat4_from_scale_rotation_translation(scale, rotation, translation)
				s, r, t := matrix.to_scale_rotation_translation()
				assert s_signum(s.x) == s_signum(matrix.determinant())
				assert s_signum(s.x) == s_signum(scale.x * scale.y * scale.z)
				assert s.y > 0 && s.z > 0
				assert r.is_normalized()
				assert same_bits(t.x, translation.x) && same_bits(t.y, translation.y)
					&& same_bits(t.z, translation.z)
				rebuilt := mat4_from_scale_rotation_translation(s, r, t)
				for column in 0 .. 3 {
					tolerance := f32(32) * s_epsilon[f32]() * s_abs(scale.get(column))
					assert rebuilt.col(column).abs_diff_eq(matrix.col(column), tolerance)
				}
			}
		}
	}
}

fn test_mat4_decompose_reflections() {
	check_mat4_decompose_reflections()
}

// tests/mat4.rs:491
fn check_mat4_decompose_small_determinant() {
	small := smallest_subnormal_cbrt()
	scale := v3(small, small, small)
	mut checked := 0
	for i in 0 .. 64 {
		rotation := quat_from_euler(.xyz, f32(i) * f32(0.13), f32(i) * f32(0.29), f32(i) * f32(0.37))
		matrix := mat4_from_scale_rotation_translation(scale, rotation, Vec3{})
		// inputs accepted by the 3×3 determinant, even near underflow
		if mat3_from_mat4(matrix).determinant() != 0 {
			s, r, t := matrix.to_scale_rotation_translation()
			assert s.abs_diff_eq(scale, f32(32) * s_epsilon[f32]() * small)
			assert r.is_normalized()
			assert t == Vec3{}
			checked++
		}
	}
	assert checked > 0
}

fn test_mat4_decompose_small_determinant() {
	check_mat4_decompose_small_determinant()
}

// tests/mat4.rs:531
fn check_mat4_decompose() {
	eps := glam_eps()
	// identity
	mut out_scale, mut out_rotation, mut out_translation := m4_identity().to_scale_rotation_translation()
	assert v3(f32(1), f32(1), f32(1)).abs_diff_eq(out_scale, eps)
	assert out_rotation.is_near_identity()
	assert Vec3{}.abs_diff_eq(out_translation, eps)

	// no scale
	mut in_scale := v3(f32(1), f32(1), f32(1))
	in_translation := v3(f32(-2), f32(4), f32(-0.125))
	in_rotation := quat_from_euler(.yxz, deg(f32(-45)), deg(f32(180)), deg(f32(270)))
	mut in_mat := mat4_from_scale_rotation_translation(in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_rotation_translation()
	assert in_scale.abs_diff_eq(out_scale, f32(1e-6))
	// out_rotation is different but produces the same matrix
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(mat4_from_scale_rotation_translation(out_scale, out_rotation,
		out_translation), f32(1e-6))

	// positive scale
	in_scale = v3(f32(1), f32(2), f32(4))
	in_mat = mat4_from_scale_rotation_translation(in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_rotation_translation()
	assert in_scale.abs_diff_eq(out_scale, f32(1e-6))
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(mat4_from_scale_rotation_translation(out_scale, out_rotation,
		out_translation), f32(1e-5))

	// negative scale
	in_scale = v3(f32(-4), f32(1), f32(2))
	in_mat = mat4_from_scale_rotation_translation(in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_rotation_translation()
	assert in_scale.abs_diff_eq(out_scale, f32(1e-6))
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(mat4_from_scale_rotation_translation(out_scale, out_rotation,
		out_translation), f32(1e-5))

	// negative scale: out_scale and out_rotation differ but produce the same matrix
	in_scale = v3(f32(4), f32(-1), f32(-2))
	in_mat = mat4_from_scale_rotation_translation(in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_rotation_translation()
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(mat4_from_scale_rotation_translation(out_scale, out_rotation,
		out_translation), f32(1e-6))
}

fn test_mat4_decompose() {
	check_mat4_decompose()
}

// tests/mat4.rs:627
fn check_mat4_ops() {
	m0 := m4_from_2d(mat4_array4x4)
	m0x2 := m4_from_2d([[2.0, 4.0, 6.0, 8.0]!, [10.0, 12.0, 14.0, 16.0]!, [18.0, 20.0, 22.0, 24.0]!,
		[26.0, 28.0, 30.0, 32.0]!]!)
	m0_neg := m4_from_2d([[-1.0, -2.0, -3.0, -4.0]!, [-5.0, -6.0, -7.0, -8.0]!, [-9.0, -10.0, -11.0,
		-12.0]!, [-13.0, -14.0, -15.0, -16.0]!]!)
	mut recip := [4][4]f32{}
	for i in 0 .. 4 {
		for j in 0 .. 4 {
			recip[i][j] = f32(1) / f32(i * 4 + j + 1)
		}
	}
	m0_recip := mat4_from_cols_array_2d(recip)

	assert m0.mul_scalar(f32(2)) == m0x2
	assert m0x2.div_scalar(f32(2)) == m0
	assert m0.recip() == m0_recip
	assert m0.rdiv_scalar(f32(1)) == m0_recip
	assert m0.add_mat4(m0) == m0x2
	assert m0 + m0 == m0x2
	assert m0.sub_mat4(m0) == m4_zero()
	assert m0 - m0 == m4_zero()
	assert m0.neg() == m0_neg
	identity := m4_identity()
	assert m0.abs_diff_eq(m0.mul_mat4(identity), glam_eps())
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
	assert m1 == m4_zero()
	m1 = identity
	m1 *= m0
	assert m1 == m0
}

fn test_mat4_ops() {
	check_mat4_ops()
}

// tests/mat4.rs:751
fn check_mat4_to_from_slice() {
	m := mat4_from_cols_slice(a16(mat4_array1x16)[..])
	assert m == mat4_from_cols_array(a16(mat4_array1x16))
	mut out := []f32{len: 16}
	m.write_cols_to_slice(mut out)
	assert out == a16(mat4_array1x16)[..]
}

fn test_mat4_to_from_slice() {
	check_mat4_to_from_slice()
}

// tests/mat4.rs:762
fn check_sum() {
	id := m4_identity()
	mut ms := []Mat4{}
	ms << id
	ms << id
	assert mat4_sum(ms) == id + id
}

fn test_sum() {
	check_sum()
}

// tests/mat4.rs:768
fn check_product() {
	two := m4_identity() + m4_identity()
	mut ms := []Mat4{}
	ms << two
	ms << two
	assert mat4_product(ms) == two * two
}

fn test_product() {
	check_product()
}

// tests/mat4.rs:774
fn check_mat4_is_finite() {
	identity := m4_identity()
	assert identity.is_finite()
	assert !identity.mul_scalar(inf_of()).is_finite()
	assert !identity.mul_scalar(-inf_of()).is_finite()
	assert !identity.mul_scalar(nan_of()).is_finite()
}

fn test_mat4_is_finite() {
	check_mat4_is_finite()
}

// tests/mat4.rs:781
fn check_mat4_abs() {
	neg := m4_identity().mul_scalar(f32(-1))
	assert neg.abs() == m4_identity()
	partial_neg := m4_from_2d([[1.0, -2.0, 3.0, -4.0]!, [-5.0, 6.0, -7.0, 8.0]!, [-9.0, 10.0, 11.0,
		-12.0]!, [13.0, -14.0, -15.0, 16.0]!]!)
	assert partial_neg.abs() == m4_from_2d(mat4_array4x4)
}

fn test_mat4_abs() {
	check_mat4_abs()
}

// --- SIMD-layout Mat4 specifics (tests/mat4.rs:819 `mod mat4`) ------------------

struct AlignProbeM4 {
	b u8
	m Mat4
}

// tests/mat4.rs:823
fn test_align() {
	assert sizeof(Mat4) == 64
	assert __offsetof(AlignProbeM4, m) == 16
	assert __offsetof(Mat4, y_axis) == 16
	assert __offsetof(Mat4, z_axis) == 32
	assert __offsetof(Mat4, w_axis) == 48
}

// tests/mat4.rs:829
fn test_from_mat3a() {
	m3 := mat3a_from_cols_array_2d([[f32(1), 2, 3]!, [f32(4), 5, 6]!, [f32(7), 8, 9]!]!)
	m4 := mat4_from_mat3a(m3)
	assert mat4_from_cols_array_2d([[f32(1), 2, 3, 0]!, [f32(4), 5, 6, 0]!, [f32(7), 8, 9, 0]!,
		[f32(0), 0, 0, 1]!]!) == m4
}

// tests/mat4.rs:844
fn test_transform_vec3a() {
	m := mat4_from_axis_angle(vec3_z, deg(f32(90)))
	mut result3 := m.transform_vector3a(vec3a_y)
	assert vec3a(-1, 0, 0).abs_diff_eq(result3, glam_eps())

	m2 := mat4_from_scale_rotation_translation(vec3(0.5, 1.5, 2.0), quat_from_rotation_x(deg(f32(90))),
		vec3(1, 2, 3))
	result3 = m2.transform_vector3a(vec3a_y)
	assert vec3a(0, 0, 1.5).abs_diff_eq(result3, 1.0e-6)
	result3 = m2.transform_point3a(vec3a_y)
	assert vec3a(1, 2, 4.5).abs_diff_eq(result3, 1.0e-6)

	p := mat4_from_cols(vec4(8, 0, 0, 0), vec4(0, 4, 0, 0), vec4(0, 0, 2, 2), vec4(0, 0, 0, 0))
	assert vec3a(4, 2, 1).abs_diff_eq(p.project_point3a(vec3a(2, 2, 2)), glam_eps())
}

// tests/mat4.rs:877
fn test_as() {
	assert m4_from_2d(mat4_array4x4).as_dmat4() == dmat4_from_cols_array_2d(mat4_array4x4)
	assert dmat4_from_cols_array_2d(mat4_array4x4).as_mat4() == m4_from_2d(mat4_array4x4)
}

// The f32 constants, `mat4(…)`, Display, and the conversions to and from the
// generic `Mat4T[f32]` (mat4_test.v's test_mat4_identity, test_mat4_zero,
// test_mat4_nan, test_mat4_from_axes, test_from_mat3 and test_mat4_fmt, for
// the f32 parts).
fn test_mat4_simd_constants_and_conversions() {
	assert mat4_identity == m4_identity()
	assert Mat4{} == mat4_zero
	assert mat4_zero == mat4_from_cols_array([16]f32{})
	assert mat4_nan.is_nan()
	assert !mat4_nan.is_finite()
	assert mat4(vec4(1, 2, 3, 4), vec4(5, 6, 7, 8), vec4(9, 10, 11, 12), vec4(13, 14, 15,
		16)) == m4_from_2d(mat4_array4x4)
	m3 := mat3_from_cols_array_2d([[f32(1), 2, 3]!, [f32(4), 5, 6]!, [f32(7), 8, 9]!]!)
	assert mat4_from_mat3(m3) == mat4t_from_mat3[f32](m3).as_mat4()
	b := m4_from_2d(mat4_array4x4)
	assert b.str() == '[[1, 2, 3, 4], [5, 6, 7, 8], [9, 10, 11, 12], [13, 14, 15, 16]]'
	assert '${b}' == b.str()
	assert b.str_prec(1) == '[[1.0, 2.0, 3.0, 4.0], [5.0, 6.0, 7.0, 8.0], [9.0, 10.0, 11.0, 12.0], [13.0, 14.0, 15.0, 16.0]]'
	assert b.to_mat4t().as_mat4() == b
	assert b.to_mat4t() == mat4t_from_cols_array_2d[f32](a4x4(mat4_array4x4))
	// mat4_sum / mat4_product, and the affine and quaternion bridges
	assert mat4_sum([b, b]) == b + b
	assert mat4_product([b, mat4_identity]) == b
	q := quat_from_rotation_y(f32(0.5))
	assert mat3_from_quat(q) == mat3t_from_quat[f32](q.to_quatt())
	assert mat3_from_mat4(b) == mat3t_from_mat4[f32](b.to_mat4t())
	assert mat3_from_mat4_minor(b, 1, 2) == mat3t_from_mat4_minor[f32](b.to_mat4t(), 1, 2)
	af := affine3_from_mat4(mat4_from_rotation_translation(q, vec3(1, 2, 3)))
	assert mat4_from_affine3(af).abs_diff_eq(mat4_from_rotation_translation(q, vec3(1, 2, 3)),
		1e-6)
	assert b.mul_affine3(af) == (b.to_mat4t().mul_affine3(af)).as_mat4()
	mut c := b
	mut col := c.col_mut(2)
	unsafe {
		*col = vec4(0, 0, 0, 0)
	}
	assert c.z_axis == vec4_zero
	c.set_row(1, vec4(9, 9, 9, 9))
	assert c.row(1) == vec4(9, 9, 9, 9)
}
