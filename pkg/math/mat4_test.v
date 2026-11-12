// Ports of glam 0.33.12's tests/mat4.rs for DMat4 and Mat4T[f32] (the scalar
// base of the SIMD-layout f32 `Mat4`; mat4_f32_test.v runs them on `Mat4`). Each test in glam's
// `impl_mat4_tests` macro is a generic helper here, run for f32 and f64.
// `assert_approx_eq!` without a tolerance is glam's `f32::EPSILON` for both
// (`glam_eps`). Not ported: Rust reference forms (`&m * v`, `&2.0 * m`, …),
// `should_panic!` / `should_glam_assert!` cases (V tests cannot catch a
// panic), `{:?}` Debug formatting, `as_ref` / `as_mut` (`impl_as_ref_tests`:
// no V equivalent; `to_cols_array` covers reading), `test_mat4_decompose_singular`
// (glam-assert only). `test_from_mat3a`, `test_transform_vec3a`, the
// `as_mat4` half of `test_as` and the f32 `Mat4` layout run in
// mat4_f32_test.v (T4b).
//
// V compiles each `_test.v` file on its own, so the small helpers shared with
// the other test files (`min_positive_of`, `glam_eps`, …) are repeated here.
module math

import volery.pkg.math.libm

const mat4_identity_4x4 = [[1.0, 0.0, 0.0, 0.0]!, [0.0, 1.0, 0.0, 0.0]!, [0.0, 0.0, 1.0, 0.0]!,
	[0.0, 0.0, 0.0, 1.0]!]!
const mat4_array4x4 = [[1.0, 2.0, 3.0, 4.0]!, [5.0, 6.0, 7.0, 8.0]!, [9.0, 10.0, 11.0, 12.0]!,
	[13.0, 14.0, 15.0, 16.0]!]!
const mat4_array1x16 = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 13.0, 14.0,
	15.0, 16.0]!
const mat4_array3x3 = [[1.0, 2.0, 3.0]!, [4.0, 5.0, 6.0]!, [7.0, 8.0, 9.0]!]!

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

fn max_of[T]() T {
	$if T is f32 {
		return f32_max
	} $else {
		return f64_max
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

fn v3[T](x T, y T, z T) Vec3T[T] {
	return Vec3T[T]{x, y, z}
}

fn v4[T](x T, y T, z T, w T) Vec4T[T] {
	return Vec4T[T]{x, y, z, w}
}

fn a16[T](a [16]f64) [16]T {
	mut r := [16]T{}
	for i in 0 .. 16 {
		r[i] = T(a[i])
	}
	return r
}

fn a4x4[T](a [4][4]f64) [4][4]T {
	mut r := [4][4]T{}
	for i in 0 .. 4 {
		for j in 0 .. 4 {
			r[i][j] = T(a[i][j])
		}
	}
	return r
}

fn m4_from_2d[T](a [4][4]f64) Mat4T[T] {
	return mat4t_from_cols_array_2d[T](a4x4[T](a))
}

fn m3_from_2d[T](a [3][3]f64) Mat3T[T] {
	return Mat3T[T]{v3(T(a[0][0]), T(a[0][1]), T(a[0][2])), v3(T(a[1][0]), T(a[1][1]),
		T(a[1][2])), v3(T(a[2][0]), T(a[2][1]), T(a[2][2]))}
}

fn m4_identity[T]() Mat4T[T] {
	return mat4t_from_diagonal[T](v4(T(1), T(1), T(1), T(1)))
}

fn m4_zero[T]() Mat4T[T] {
	return Mat4T[T]{}
}

// wzyx is glam's `wzyx` swizzle, which Bevy does not use (spec §3.2).
fn wzyx[T](v Vec4T[T]) Vec4T[T] {
	return v4(v.w, v.z, v.y, v.x)
}

// --- impl_mat4_tests (tests/mat4.rs:4) ----------------------------------------------

// tests/mat4.rs:23
fn check_inverse_tiny_entries[T]() {
	t := min_positive_of[T]() / T(8)
	m := mat4t_from_diagonal[T](v4(t, T(1), T(1), T(1)))
	assert m.try_inverse() == none
	assert m.inverse_or_zero() == m4_zero[T]()
}

fn test_inverse_tiny_entries() {
	check_inverse_tiny_entries[f32]()
	check_inverse_tiny_entries[f64]()
}

// tests/mat4.rs:33
fn check_inverse_cofactor_overflow[T]() {
	a := s_sqrt(max_of[T]()) * T(2)
	m := mat4t_from_diagonal[T](v4(a, a, T(1) / a, T(1)))
	assert s_is_finite(m.determinant())
	assert s_is_finite(T(1) / m.determinant())
	assert m.try_inverse() == none
	assert m.inverse_or_zero() == m4_zero[T]()
}

fn test_inverse_cofactor_overflow() {
	check_inverse_cofactor_overflow[f32]()
	check_inverse_cofactor_overflow[f64]()
}

// tests/mat4.rs:45
fn check_const[T]() {
	m0 := mat4t_from_cols[T](v4(T(1), T(2), T(3), T(4)), v4(T(5), T(6), T(7), T(8)),
		v4(T(9), T(10), T(11), T(12)), v4(T(13), T(14), T(15), T(16)))
	m1 := mat4t_from_cols_array[T](a16[T](mat4_array1x16))
	m2 := m4_from_2d[T](mat4_array4x4)
	assert m0.to_cols_array() == a16[T](mat4_array1x16)
	assert m1.to_cols_array() == a16[T](mat4_array1x16)
	assert m2.to_cols_array() == a16[T](mat4_array1x16)
}

fn test_const() {
	check_const[f32]()
	check_const[f64]()
}

// tests/mat4.rs:60
fn check_mat4_identity[T]() {
	identity := m4_identity[T]()
	assert identity == mat4t_from_cols_array[T](a16[T]([1.0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0,
		0, 0, 1]!))
	assert identity.to_cols_array_2d() == a4x4[T](mat4_identity_4x4)
	assert m4_from_2d[T](mat4_identity_4x4) == identity
	assert identity * identity == identity
	assert mat4t_from_diagonal[T](v4(T(1), T(1), T(1), T(1))) == identity
}

fn test_mat4_identity() {
	check_mat4_identity[f32]()
	check_mat4_identity[f64]()
	assert dmat4_identity == m4_identity[f64]()
	// glam's `Default` is the identity; a V zero value is the zero matrix.
	assert DMat4{} == dmat4_zero
}

// tests/mat4.rs:78
fn test_mat4_zero() {
	assert dmat4_zero == dmat4_from_cols_array([0.0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
		0]!)
	assert Mat4T[f32]{} == mat4t_from_cols_array[f32]([16]f32{})
}

// tests/mat4.rs:90
fn test_mat4_nan() {
	assert dmat4_nan.is_nan()
	assert !dmat4_nan.is_finite()
	f32_nan_mat := Mat4T[f32]{Vec4T[f32]{f32_nan, f32_nan, f32_nan, f32_nan}, Vec4T[f32]{f32_nan, f32_nan, f32_nan, f32_nan}, Vec4T[f32]{f32_nan, f32_nan, f32_nan, f32_nan}, Vec4T[f32]{f32_nan, f32_nan, f32_nan, f32_nan}}
	assert f32_nan_mat.is_nan()
	assert !f32_nan_mat.is_finite()
}

// tests/mat4.rs:95
fn check_mat4_accessors[T]() {
	mut m := m4_zero[T]()
	m.x_axis = v4(T(1), T(2), T(3), T(4))
	m.y_axis = v4(T(5), T(6), T(7), T(8))
	m.z_axis = v4(T(9), T(10), T(11), T(12))
	m.w_axis = v4(T(13), T(14), T(15), T(16))
	assert m4_from_2d[T](mat4_array4x4) == m
	assert m.x_axis == v4(T(1), T(2), T(3), T(4))
	assert m.y_axis == v4(T(5), T(6), T(7), T(8))
	assert m.z_axis == v4(T(9), T(10), T(11), T(12))
	assert m.w_axis == v4(T(13), T(14), T(15), T(16))

	assert m.col(0) == v4(T(1), T(2), T(3), T(4))
	assert m.col(1) == v4(T(5), T(6), T(7), T(8))
	assert m.col(2) == v4(T(9), T(10), T(11), T(12))
	assert m.col(3) == v4(T(13), T(14), T(15), T(16))

	assert m.row(0) == v4(T(1), T(5), T(9), T(13))
	assert m.row(1) == v4(T(2), T(6), T(10), T(14))
	assert m.row(2) == v4(T(3), T(7), T(11), T(15))
	assert m.row(3) == v4(T(4), T(8), T(12), T(16))

	for i in 0 .. 4 {
		c := m.col(i)
		mut p := m.col_mut(i)
		unsafe {
			*p = wzyx(c)
		}
	}
	assert m.col(0) == v4(T(4), T(3), T(2), T(1))
	assert m.col(1) == v4(T(8), T(7), T(6), T(5))
	assert m.col(2) == v4(T(12), T(11), T(10), T(9))
	assert m.col(3) == v4(T(16), T(15), T(14), T(13))
}

fn test_mat4_accessors() {
	check_mat4_accessors[f32]()
	check_mat4_accessors[f64]()
}

// tests/mat4.rs:134
fn check_mat4_rows[T]() {
	row_major := a16[T]([1.0, 5.0, 9.0, 13.0, 2.0, 6.0, 10.0, 14.0, 3.0, 7.0, 11.0, 15.0, 4.0,
		8.0, 12.0, 16.0]!)
	m := mat4t_from_cols_array[T](a16[T](mat4_array1x16))

	assert m.to_rows_array() == row_major
	assert m == mat4t_from_rows_array[T](row_major)
	assert m == mat4t_from_rows_slice[T](row_major[..])
	assert m == mat4t_from_rows[T](m.row(0), m.row(1), m.row(2), m.row(3))

	// rows are just the columns of the transpose
	assert m.to_rows_array() == m.transpose().to_cols_array()
	assert mat4t_from_rows_array[T](a16[T](mat4_array1x16)) == mat4t_from_cols_array[T](a16[T](mat4_array1x16)).transpose()

	mut m2 := m4_zero[T]()
	m2.set_row(0, m.row(0))
	m2.set_row(1, m.row(1))
	m2.set_row(2, m.row(2))
	m2.set_row(3, m.row(3))
	assert m == m2

	m0 := mat4t_from_rows[T](v4(T(1), T(5), T(9), T(13)), v4(T(2), T(6), T(10), T(14)),
		v4(T(3), T(7), T(11), T(15)), v4(T(4), T(8), T(12), T(16)))
	m1 := mat4t_from_rows_array[T](row_major)
	m3 := mat4t_from_rows_slice[T](row_major[..])
	assert m0.to_cols_array() == a16[T](mat4_array1x16)
	assert m1.to_cols_array() == a16[T](mat4_array1x16)
	assert m3.to_cols_array() == a16[T](mat4_array1x16)
	assert m0.to_rows_array() == row_major
}

fn test_mat4_rows() {
	check_mat4_rows[f32]()
	check_mat4_rows[f64]()
}

// tests/mat4.rs:186
fn check_mat4_from_axes[T]() {
	a := m4_from_2d[T](mat4_array4x4)
	assert a.to_cols_array_2d() == a4x4[T](mat4_array4x4)
	b := mat4t_from_cols[T](v4(T(1), T(2), T(3), T(4)), v4(T(5), T(6), T(7), T(8)), v4(T(9),
		T(10), T(11), T(12)), v4(T(13), T(14), T(15), T(16)))
	assert a == b
	d := b.to_cols_array()
	f := mat4t_from_cols_array[T](d)
	assert b == f
}

fn test_mat4_from_axes() {
	check_mat4_from_axes[f32]()
	check_mat4_from_axes[f64]()
	// glam's `dmat4(…)` free function
	assert dmat4(dvec4(1, 2, 3, 4), dvec4(5, 6, 7, 8), dvec4(9, 10, 11, 12), dvec4(13, 14,
		15, 16)) == dmat4_from_cols_array_2d(mat4_array4x4)
}

// tests/mat4.rs:213
fn check_mat4_translation[T]() {
	translate := mat4t_from_translation[T](v3(T(1), T(2), T(3)))
	assert mat4t_from_cols[T](v4(T(1), T(0), T(0), T(0)), v4(T(0), T(1), T(0), T(0)),
		v4(T(0), T(0), T(1), T(0)), v4(T(1), T(2), T(3), T(1))) == translate
}

fn test_mat4_translation() {
	check_mat4_translation[f32]()
	check_mat4_translation[f64]()
}

// tests/mat4.rs:226
fn check_from_rotation[T]() {
	eps := glam_eps[T]()
	rot_x1 := mat4t_from_rotation_x[T](deg(T(180)))
	rot_x2 := mat4t_from_axis_angle[T](v3(T(1), T(0), T(0)), deg(T(180)))
	assert rot_x1.abs_diff_eq(rot_x2, eps)
	rot_y1 := mat4t_from_rotation_y[T](deg(T(180)))
	rot_y2 := mat4t_from_axis_angle[T](v3(T(0), T(1), T(0)), deg(T(180)))
	assert rot_y1.abs_diff_eq(rot_y2, eps)
	rot_z1 := mat4t_from_rotation_z[T](deg(T(180)))
	rot_z2 := mat4t_from_axis_angle[T](v3(T(0), T(0), T(1)), deg(T(180)))
	assert rot_z1.abs_diff_eq(rot_z2, eps)

	assert m4_identity[T]().abs_diff_eq(mat4t_from_quat[T](quatt_identity[T]()), eps)
}

fn test_from_rotation() {
	check_from_rotation[f32]()
	check_from_rotation[f64]()
}

// tests/mat4.rs:243
fn check_from_mat3[T]() {
	m3 := m3_from_2d[T](mat4_array3x3)
	m4 := mat4t_from_mat3[T](m3)
	assert m4_from_2d[T]([[1.0, 2.0, 3.0, 0.0]!, [4.0, 5.0, 6.0, 0.0]!, [7.0, 8.0, 9.0, 0.0]!,
		[0.0, 0.0, 0.0, 1.0]!]!) == m4

	t := v3(T(10), T(11), T(12))
	m4t := mat4t_from_mat3_translation[T](m3, t)
	assert m4_from_2d[T]([[1.0, 2.0, 3.0, 0.0]!, [4.0, 5.0, 6.0, 0.0]!, [7.0, 8.0, 9.0, 0.0]!,
		[10.0, 11.0, 12.0, 1.0]!]!) == m4t
}

fn test_from_mat3() {
	check_from_mat3[f32]()
	check_from_mat3[f64]()
	m3 := dmat3_from_cols_array_2d(mat4_array3x3)
	assert dmat4_from_mat3(m3) == mat4t_from_mat3[f64](m3)
	assert dmat4_from_mat3_translation(m3, dvec3(10, 11, 12)) == mat4t_from_mat3_translation[f64](m3,
		dvec3(10, 11, 12))
}

// tests/mat4.rs:268
fn check_diagonal[T]() {
	m := mat4t_from_cols_array[T](a16[T](mat4_array1x16))
	assert m.diagonal() == v4(T(1), T(6), T(11), T(16))
}

fn test_diagonal() {
	check_diagonal[f32]()
	check_diagonal[f64]()
}

// tests/mat4.rs:273
fn check_mat4_mul_vec4[T]() {
	m := mat4t_from_axis_angle[T](v3(T(0), T(0), T(1)), deg(T(90)))
	neg_x := v4(T(-1), T(0), T(0), T(0))
	assert neg_x.abs_diff_eq(m.mul_vec4(v4(T(0), T(1), T(0), T(0))), glam_eps[T]())
}

fn test_mat4_mul_vec4() {
	check_mat4_mul_vec4[f32]()
	check_mat4_mul_vec4[f64]()
}

// tests/mat4.rs:283
fn check_mat4_mul_transpose_vec4[T]() {
	v := v4(T(1), T(2), T(3), T(4))
	m := mat4t_from_cols_array[T](a16[T](mat4_array1x16))
	assert m.transpose().mul_vec4(v) == m.mul_transpose_vec4(v)
}

fn test_mat4_mul_transpose_vec4() {
	check_mat4_mul_transpose_vec4[f32]()
	check_mat4_mul_transpose_vec4[f64]()
}

// tests/mat4.rs:289
fn check_mat4_mul_diagonal[T]() {
	v := v4(T(1), T(2), T(3), T(4))
	assert m4_identity[T]() * mat4t_from_diagonal[T](v) == m4_identity[T]().mul_diagonal_scale(v)
}

fn test_mat4_mul_diagonal() {
	check_mat4_mul_diagonal[f32]()
	check_mat4_mul_diagonal[f64]()
}

// tests/mat4.rs:294 (the `from_scale_rotation_translation` half came with
// `QuatT` in T3c)
fn check_mat4_transform3d[T]() {
	eps := glam_eps[T]()
	y3 := v3(T(0), T(1), T(0))
	y4 := v4(T(0), T(1), T(0), T(0))
	m := mat4t_from_axis_angle[T](v3(T(0), T(0), T(1)), deg(T(90)))
	result3 := m.transform_vector3(y3)
	assert v3(T(-1), T(0), T(0)).abs_diff_eq(result3, eps)
	assert result3.abs_diff_eq(m.mul_vec4(y3.extend(T(0))).truncate(), eps)
	result4 := m.mul_vec4(y4)
	assert v4(T(-1), T(0), T(0), T(0)).abs_diff_eq(result4, eps)
	assert result4.abs_diff_eq(m.mul_vec4(y4), eps)

	m2 := mat4t_from_scale_rotation_translation[T](v3(T(0.5), T(1.5), T(2)), quatt_from_rotation_x[T](deg(T(90))),
		v3(T(1), T(2), T(3)))
	mut r3 := m2.transform_vector3(y3)
	assert v3(T(0), T(0), T(1.5)).abs_diff_eq(r3, T(1.0e-6))
	assert r3.abs_diff_eq(m2.mul_vec4(y3.extend(T(0))).truncate(), eps)
	r3 = m2.transform_point3(y3)
	assert v3(T(1), T(2), T(4.5)).abs_diff_eq(r3, T(1.0e-6))
	assert r3.abs_diff_eq(m2.mul_vec4(y3.extend(T(1))).truncate(), eps)

	p := mat4t_from_cols[T](v4(T(8), T(0), T(0), T(0)), v4(T(0), T(4), T(0), T(0)), v4(T(0),
		T(0), T(2), T(2)), v4(T(0), T(0), T(0), T(0)))
	assert v3(T(4), T(2), T(1)).abs_diff_eq(p.project_point3(v3(T(2), T(2), T(2))), eps)
}

fn test_mat4_transform3d() {
	check_mat4_transform3d[f32]()
	check_mat4_transform3d[f64]()
}

// tests/mat4.rs:331
fn check_from_ypr[T]() {
	eps := glam_eps[T]()
	zero := deg(T(0))
	yaw := deg(T(30))
	pitch := deg(T(60))
	roll := deg(T(90))
	y0 := mat4t_from_rotation_y[T](yaw)
	y1 := mat4t_from_euler[T](.yxz, yaw, zero, zero)
	assert y0.abs_diff_eq(y1, eps)

	x0 := mat4t_from_rotation_x[T](pitch)
	x1 := mat4t_from_euler[T](.yxz, zero, pitch, zero)
	assert x0.abs_diff_eq(x1, eps)

	z0 := mat4t_from_rotation_z[T](roll)
	z1 := mat4t_from_euler[T](.yxz, zero, zero, roll)
	assert z0.abs_diff_eq(z1, eps)

	yx0 := y0 * x0
	yx1 := mat4t_from_euler[T](.yxz, yaw, pitch, zero)
	assert yx0.abs_diff_eq(yx1, T(1e-6))

	yxz0 := y0 * x0 * z0
	yxz1 := mat4t_from_euler[T](.yxz, yaw, pitch, roll)
	assert yxz0.abs_diff_eq(yxz1, T(1e-6))
}

fn test_from_ypr() {
	check_from_ypr[f32]()
	check_from_ypr[f64]()
}

// tests/mat4.rs:358
fn check_from_scale[T]() {
	eps := glam_eps[T]()
	m := mat4t_from_scale[T](v3(T(2), T(4), T(8)))
	assert v4(T(2), T(0), T(0), T(0)).abs_diff_eq(m.x_axis, eps)
	assert v4(T(0), T(4), T(0), T(0)).abs_diff_eq(m.y_axis, eps)
	assert v4(T(0), T(0), T(8), T(0)).abs_diff_eq(m.z_axis, eps)
	assert v4(T(0), T(0), T(0), T(1)).abs_diff_eq(m.w_axis, eps)
	assert m.transform_point3(v3(T(1), T(1), T(1))).abs_diff_eq(v3(T(2), T(4), T(8)), eps)
}

fn test_from_scale() {
	check_from_scale[f32]()
	check_from_scale[f64]()
}

// tests/mat4.rs:372
fn check_mat4_transpose[T]() {
	m := mat4t_from_cols[T](v4(T(1), T(2), T(3), T(4)), v4(T(5), T(6), T(7), T(8)), v4(T(9),
		T(10), T(11), T(12)), v4(T(13), T(14), T(15), T(16)))
	mt := m.transpose()
	assert mt.x_axis == v4(T(1), T(5), T(9), T(13))
	assert mt.y_axis == v4(T(2), T(6), T(10), T(14))
	assert mt.z_axis == v4(T(3), T(7), T(11), T(15))
	assert mt.w_axis == v4(T(4), T(8), T(12), T(16))
}

fn test_mat4_transpose() {
	check_mat4_transpose[f32]()
	check_mat4_transpose[f64]()
}

// tests/mat4.rs:386
fn check_mat4_det[T]() {
	assert m4_zero[T]().determinant() == T(0)
	assert m4_identity[T]().determinant() == T(1)
	assert mat4t_from_rotation_x[T](deg(T(90))).determinant() == T(1)
	assert mat4t_from_rotation_y[T](deg(T(180))).determinant() == T(1)
	assert mat4t_from_rotation_z[T](deg(T(270))).determinant() == T(1)
	assert mat4t_from_scale[T](v3(T(2), T(2), T(2))).determinant() == T(2) * T(2) * T(2)
	assert mat4t_from_cols[T](v4(T(0), T(0), T(0), T(1)), v4(T(1), T(0), T(0), T(0)), v4(T(0),
		T(0), T(1), T(0)), v4(T(0), T(1), T(0), T(0))).determinant() == T(1)
}

fn test_mat4_det() {
	check_mat4_det[f32]()
	check_mat4_det[f64]()
}

// tests/mat4.rs:408
fn check_mat4_inverse[T]() {
	eps := glam_eps[T]()
	identity := m4_identity[T]()
	assert m4_zero[T]().try_inverse() == none
	assert m4_zero[T]().inverse_or_zero() == m4_zero[T]()
	assert identity.try_inverse() or { m4_zero[T]() } == identity
	assert identity.inverse_or_zero() == identity
	assert identity.inverse() == identity

	rotz := mat4t_from_rotation_z[T](deg(T(90)))
	assert rotz.try_inverse() != none
	rotz_inv := rotz.inverse()
	assert identity.abs_diff_eq(rotz * rotz_inv, eps)
	assert identity.abs_diff_eq(rotz_inv * rotz, eps)

	trans := mat4t_from_translation[T](v3(T(1), T(2), T(3)))
	assert trans.try_inverse() != none
	trans_inv := trans.inverse()
	assert identity.abs_diff_eq(trans * trans_inv, eps)
	assert identity.abs_diff_eq(trans_inv * trans, eps)

	scale := mat4t_from_scale[T](v3(T(4), T(5), T(6)))
	assert scale.try_inverse() != none
	scale_inv := scale.inverse()
	assert identity.abs_diff_eq(scale * scale_inv, eps)
	assert identity.abs_diff_eq(scale_inv * scale, eps)

	m := scale * rotz * trans
	assert m.try_inverse() != none
	m_inv := m.inverse()
	assert identity.abs_diff_eq(m * m_inv, T(1.0e-5))
	assert identity.abs_diff_eq(m_inv * m, T(1.0e-5))
	assert m_inv.abs_diff_eq(trans_inv * rotz_inv * scale_inv, T(1.0e-6))

	// Make sure we can invert a "random" matrix:
	r := mat4t_from_cols[T](v4(T(1), T(-0.3), T(1), T(1)), v4(T(0.5), T(0.6), T(0.7), T(0.8)),
		v4(T(-0.9), T(-0.3), T(0), T(12)), v4(T(0.13), T(0.14), T(0.15), T(0.16)))
	r_inv := r.inverse()
	assert identity.abs_diff_eq(r * r_inv, T(1.0e-5))
	assert identity.abs_diff_eq(r_inv * r, T(1.0e-5))
}

fn test_mat4_inverse() {
	check_mat4_inverse[f32]()
	check_mat4_inverse[f64]()
}

// same_bits reports whether two floats have the same bit pattern
// (`to_bits` equality: -0.0 and 0.0 differ).
fn same_bits[T](a T, b T) bool {
	$if T is f32 {
		return libm.f32_to_bits(a) == libm.f32_to_bits(b)
	} $else {
		return libm.f64_to_bits(a) == libm.f64_to_bits(b)
	}
}

fn smallest_subnormal_cbrt[T]() T {
	$if T is f32 {
		return libm.cbrtf(libm.f32_from_bits(1))
	} $else {
		return libm.cbrt(libm.f64_from_bits(1))
	}
}

// tests/mat4.rs:458
fn check_mat4_decompose_reflections[T]() {
	for i in 0 .. 32 {
		rotation := quatt_from_euler[T](.xyz, (T(i) - T(16)) * T(0.13), (T(i) - T(7)) * T(0.29),
			(T(i) - T(23)) * T(0.37))
		for signs in 0 .. 8 {
			for magnitude in [T(1.0e-9), T(1), T(1.0e9)] {
				scale := v3(if signs & 1 == 0 { magnitude } else { -magnitude }, if signs & 2 == 0 {
					T(2)
				} else {
					T(-2)
				}, if signs & 4 == 0 { T(1) / magnitude } else { T(-1) / magnitude })
				translation := v3(-T(0), T(i), T(-1.0e10))
				matrix := mat4t_from_scale_rotation_translation[T](scale, rotation, translation)
				s, r, t := matrix.to_scale_rotation_translation()
				assert s_signum(s.x) == s_signum(matrix.determinant())
				assert s_signum(s.x) == s_signum(scale.x * scale.y * scale.z)
				assert s.y > 0 && s.z > 0
				assert r.is_normalized()
				assert same_bits(t.x, translation.x) && same_bits(t.y, translation.y)
					&& same_bits(t.z, translation.z)
				rebuilt := mat4t_from_scale_rotation_translation[T](s, r, t)
				for column in 0 .. 3 {
					tolerance := T(32) * s_epsilon[T]() * s_abs(scale.get(column))
					assert rebuilt.col(column).abs_diff_eq(matrix.col(column), tolerance)
				}
			}
		}
	}
}

fn test_mat4_decompose_reflections() {
	check_mat4_decompose_reflections[f32]()
	check_mat4_decompose_reflections[f64]()
}

// tests/mat4.rs:491
fn check_mat4_decompose_small_determinant[T]() {
	small := smallest_subnormal_cbrt[T]()
	scale := v3(small, small, small)
	mut checked := 0
	for i in 0 .. 64 {
		rotation := quatt_from_euler[T](.xyz, T(i) * T(0.13), T(i) * T(0.29), T(i) * T(0.37))
		matrix := mat4t_from_scale_rotation_translation[T](scale, rotation, Vec3T[T]{})
		// inputs accepted by the 3×3 determinant, even near underflow
		if mat3t_from_mat4[T](matrix).determinant() != 0 {
			s, r, t := matrix.to_scale_rotation_translation()
			assert s.abs_diff_eq(scale, T(32) * s_epsilon[T]() * small)
			assert r.is_normalized()
			assert t == Vec3T[T]{}
			checked++
		}
	}
	assert checked > 0
}

fn test_mat4_decompose_small_determinant() {
	check_mat4_decompose_small_determinant[f32]()
	check_mat4_decompose_small_determinant[f64]()
}

// tests/mat4.rs:531
fn check_mat4_decompose[T]() {
	eps := glam_eps[T]()
	// identity
	mut out_scale, mut out_rotation, mut out_translation := m4_identity[T]().to_scale_rotation_translation()
	assert v3(T(1), T(1), T(1)).abs_diff_eq(out_scale, eps)
	assert out_rotation.is_near_identity()
	assert Vec3T[T]{}.abs_diff_eq(out_translation, eps)

	// no scale
	mut in_scale := v3(T(1), T(1), T(1))
	in_translation := v3(T(-2), T(4), T(-0.125))
	in_rotation := quatt_from_euler[T](.yxz, deg(T(-45)), deg(T(180)), deg(T(270)))
	mut in_mat := mat4t_from_scale_rotation_translation[T](in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_rotation_translation()
	assert in_scale.abs_diff_eq(out_scale, T(1e-6))
	// out_rotation is different but produces the same matrix
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(mat4t_from_scale_rotation_translation[T](out_scale, out_rotation,
		out_translation), T(1e-6))

	// positive scale
	in_scale = v3(T(1), T(2), T(4))
	in_mat = mat4t_from_scale_rotation_translation[T](in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_rotation_translation()
	assert in_scale.abs_diff_eq(out_scale, T(1e-6))
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(mat4t_from_scale_rotation_translation[T](out_scale, out_rotation,
		out_translation), T(1e-5))

	// negative scale
	in_scale = v3(T(-4), T(1), T(2))
	in_mat = mat4t_from_scale_rotation_translation[T](in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_rotation_translation()
	assert in_scale.abs_diff_eq(out_scale, T(1e-6))
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(mat4t_from_scale_rotation_translation[T](out_scale, out_rotation,
		out_translation), T(1e-5))

	// negative scale: out_scale and out_rotation differ but produce the same matrix
	in_scale = v3(T(4), T(-1), T(-2))
	in_mat = mat4t_from_scale_rotation_translation[T](in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_rotation_translation()
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(mat4t_from_scale_rotation_translation[T](out_scale, out_rotation,
		out_translation), T(1e-6))
}

fn test_mat4_decompose() {
	check_mat4_decompose[f32]()
	check_mat4_decompose[f64]()
}

// tests/mat4.rs:627
fn check_mat4_ops[T]() {
	m0 := m4_from_2d[T](mat4_array4x4)
	m0x2 := m4_from_2d[T]([[2.0, 4.0, 6.0, 8.0]!, [10.0, 12.0, 14.0, 16.0]!, [18.0, 20.0, 22.0,
		24.0]!, [26.0, 28.0, 30.0, 32.0]!]!)
	m0_neg := m4_from_2d[T]([[-1.0, -2.0, -3.0, -4.0]!, [-5.0, -6.0, -7.0, -8.0]!, [-9.0, -10.0,
		-11.0, -12.0]!, [-13.0, -14.0, -15.0, -16.0]!]!)
	mut recip := [4][4]T{}
	for i in 0 .. 4 {
		for j in 0 .. 4 {
			recip[i][j] = T(1) / T(i * 4 + j + 1)
		}
	}
	m0_recip := mat4t_from_cols_array_2d[T](recip)

	assert m0.mul_scalar(T(2)) == m0x2
	assert m0x2.div_scalar(T(2)) == m0
	assert m0.recip() == m0_recip
	assert m0.rdiv_scalar(T(1)) == m0_recip
	assert m0.add_mat4(m0) == m0x2
	assert m0 + m0 == m0x2
	assert m0.sub_mat4(m0) == m4_zero[T]()
	assert m0 - m0 == m4_zero[T]()
	assert m0.neg() == m0_neg
	identity := m4_identity[T]()
	assert m0.abs_diff_eq(m0.mul_mat4(identity), glam_eps[T]())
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
	assert m1 == m4_zero[T]()
	m1 = identity
	m1 *= m0
	assert m1 == m0
}

fn test_mat4_ops() {
	check_mat4_ops[f32]()
	check_mat4_ops[f64]()
}

// tests/mat4.rs:733
fn test_mat4_fmt() {
	a := dmat4_from_cols_array_2d(mat4_array4x4)
	assert '${a}' == '[[1, 2, 3, 4], [5, 6, 7, 8], [9, 10, 11, 12], [13, 14, 15, 16]]'
	assert a.str_prec(1) == '[[1.0, 2.0, 3.0, 4.0], [5.0, 6.0, 7.0, 8.0], [9.0, 10.0, 11.0, 12.0], [13.0, 14.0, 15.0, 16.0]]'
	b := m4_from_2d[f32](mat4_array4x4)
	assert b.str() == '[[1, 2, 3, 4], [5, 6, 7, 8], [9, 10, 11, 12], [13, 14, 15, 16]]'
	assert b.str_prec(1) == '[[1.0, 2.0, 3.0, 4.0], [5.0, 6.0, 7.0, 8.0], [9.0, 10.0, 11.0, 12.0], [13.0, 14.0, 15.0, 16.0]]'
}

// tests/mat4.rs:751
fn check_mat4_to_from_slice[T]() {
	m := mat4t_from_cols_slice[T](a16[T](mat4_array1x16)[..])
	assert m == mat4t_from_cols_array[T](a16[T](mat4_array1x16))
	mut out := []T{len: 16}
	m.write_cols_to_slice(mut out)
	assert out == a16[T](mat4_array1x16)[..]
}

fn test_mat4_to_from_slice() {
	check_mat4_to_from_slice[f32]()
	check_mat4_to_from_slice[f64]()
}

// tests/mat4.rs:762
fn check_sum[T]() {
	id := m4_identity[T]()
	mut ms := []Mat4T[T]{}
	ms << id
	ms << id
	assert mat4t_sum[T](ms) == id + id
}

fn test_sum() {
	check_sum[f32]()
	check_sum[f64]()
}

// tests/mat4.rs:768
fn check_product[T]() {
	two := m4_identity[T]() + m4_identity[T]()
	mut ms := []Mat4T[T]{}
	ms << two
	ms << two
	assert mat4t_product[T](ms) == two * two
}

fn test_product() {
	check_product[f32]()
	check_product[f64]()
}

// tests/mat4.rs:774
fn check_mat4_is_finite[T]() {
	identity := m4_identity[T]()
	assert identity.is_finite()
	assert !identity.mul_scalar(inf_of[T]()).is_finite()
	assert !identity.mul_scalar(-inf_of[T]()).is_finite()
	assert !identity.mul_scalar(nan_of[T]()).is_finite()
}

fn test_mat4_is_finite() {
	check_mat4_is_finite[f32]()
	check_mat4_is_finite[f64]()
}

// tests/mat4.rs:781
fn check_mat4_abs[T]() {
	neg := m4_identity[T]().mul_scalar(T(-1))
	assert neg.abs() == m4_identity[T]()
	partial_neg := m4_from_2d[T]([[1.0, -2.0, 3.0, -4.0]!, [-5.0, 6.0, -7.0, 8.0]!, [-9.0, 10.0,
		11.0, -12.0]!, [13.0, -14.0, -15.0, 16.0]!]!)
	assert partial_neg.abs() == m4_from_2d[T](mat4_array4x4)
}

fn test_mat4_abs() {
	check_mat4_abs[f32]()
	check_mat4_abs[f64]()
}

// --- mod mat4 / mod dmat4 (tests/mat4.rs:819, :916) ---------------------------------

// tests/mat4.rs:823, :920 (the f32 SIMD-layout `Mat4`'s alignment is pinned in mat4_f32_test.v)
fn test_align() {
	assert sizeof(Mat4T[f32]) == 64
	assert sizeof(DMat4) == 128
}

// tests/mat4.rs:877 (`DMat4.as_mat4`, to the SIMD-layout `Mat4`, is tested in mat4_f32_test.v)
fn test_as() {
	assert m4_from_2d[f32](mat4_array4x4).as_dmat4() == dmat4_from_cols_array_2d(mat4_array4x4)
	assert dmat4_from_cols_array_2d(mat4_array4x4).as_dmat4() == dmat4_from_cols_array_2d(mat4_array4x4)
}

// The DMat4 wrappers forward to the generic constructors.
fn test_dmat4_constructors() {
	q := dquat_from_rotation_y(0.5)
	assert dmat4_from_quat(q) == mat4t_from_quat[f64](q)
	assert dmat4_from_rotation_translation(q, dvec3(1, 2, 3)) == mat4t_from_rotation_translation[f64](q,
		dvec3(1, 2, 3))
	assert dmat4_from_scale_rotation_translation(dvec3(2, 3, 4), q, dvec3(1, 2, 3)) == mat4t_from_scale_rotation_translation[f64](dvec3(2,
		3, 4), q, dvec3(1, 2, 3))
	assert mat4t_from_rotation_translation[f64](q, dvec3(1, 2, 3)) == mat4t_from_scale_rotation_translation[f64](dvec3(1,
		1, 1), q, dvec3(1, 2, 3))
	assert dmat4_from_rotation_x(0.5) == mat4t_from_rotation_x[f64](0.5)
	assert dmat4_from_rotation_y(0.5) == mat4t_from_rotation_y[f64](0.5)
	assert dmat4_from_rotation_z(0.5) == mat4t_from_rotation_z[f64](0.5)
	assert dmat4_from_axis_angle(dvec3_z, 0.5) == mat4t_from_axis_angle[f64](dvec3_z, 0.5)
	assert dmat4_from_translation(dvec3(1, 2, 3)) == mat4t_from_translation[f64](dvec3(1, 2,
		3))
	assert dmat4_from_scale(dvec3(2, 3, 4)) == dmat4_from_diagonal(dvec4(2, 3, 4, 1))
	assert dmat4_from_rows(dvec4(1, 5, 9, 13), dvec4(2, 6, 10, 14), dvec4(3, 7, 11, 15),
		dvec4(4, 8, 12, 16)) == dmat4_from_cols_array(mat4_array1x16)
	assert dmat4_from_rows_array([1.0, 5, 9, 13, 2, 6, 10, 14, 3, 7, 11, 15, 4, 8, 12, 16]!) == dmat4_from_cols_array(mat4_array1x16)
	assert dmat4_from_cols_slice(mat4_array1x16[..]) == dmat4_from_rows_slice([1.0, 5, 9, 13, 2,
		6, 10, 14, 3, 7, 11, 15, 4, 8, 12, 16])
	eye, center, up := dvec3(1, 2, 3), dvec3(4, -2, 3), dvec3_y
	dir := (center - eye).normalize()
	assert dmat4_look_at_rh(eye, center, up) == mat4t_look_at_rh[f64](eye, center, up)
	assert dmat4_look_at_lh(eye, center, up) == mat4t_look_at_lh[f64](eye, center, up)
	assert dmat4_look_to_rh(eye, dir, up) == mat4t_look_to_rh[f64](eye, dir, up)
	assert dmat4_look_to_lh(eye, dir, up) == mat4t_look_to_lh[f64](eye, dir, up)
	assert dmat4_perspective_rh(1.0, 1.5, 0.1, 100) == mat4t_perspective_rh[f64](1.0, 1.5,
		0.1, 100)
	assert dmat4_perspective_lh(1.0, 1.5, 0.1, 100) == mat4t_perspective_lh[f64](1.0, 1.5,
		0.1, 100)
	assert dmat4_perspective_rh_gl(1.0, 1.5, 0.1, 100) == mat4t_perspective_rh_gl[f64](1.0,
		1.5, 0.1, 100)
	assert dmat4_perspective_infinite_rh(1.0, 1.5, 0.1) == mat4t_perspective_infinite_rh[f64](1.0,
		1.5, 0.1)
	assert dmat4_perspective_infinite_lh(1.0, 1.5, 0.1) == mat4t_perspective_infinite_lh[f64](1.0,
		1.5, 0.1)
	assert dmat4_perspective_infinite_reverse_rh(1.0, 1.5, 0.1) == mat4t_perspective_infinite_reverse_rh[f64](1.0,
		1.5, 0.1)
	assert dmat4_perspective_infinite_reverse_lh(1.0, 1.5, 0.1) == mat4t_perspective_infinite_reverse_lh[f64](1.0,
		1.5, 0.1)
	assert dmat4_orthographic_rh(-1, 1, -2, 2, 0.5, 10) == mat4t_orthographic_rh[f64](-1, 1,
		-2, 2, 0.5, 10)
	assert dmat4_orthographic_lh(-1, 1, -2, 2, 0.5, 10) == mat4t_orthographic_lh[f64](-1, 1,
		-2, 2, 0.5, 10)
	assert dmat4_orthographic_rh_gl(-1, 1, -2, 2, 0.5, 10) == mat4t_orthographic_rh_gl[f64](-1,
		1, -2, 2, 0.5, 10)
	assert dmat4_frustum_rh(-1, 1, -2, 2, 0.5, 10) == mat4t_frustum_rh[f64](-1, 1, -2, 2,
		0.5, 10)
	assert dmat4_frustum_lh(-1, 1, -2, 2, 0.5, 10) == mat4t_frustum_lh[f64](-1, 1, -2, 2,
		0.5, 10)
	assert dmat4_frustum_rh_gl(-1, 1, -2, 2, 0.5, 10) == mat4t_frustum_rh_gl[f64](-1, 1, -2,
		2, 0.5, 10)
}
