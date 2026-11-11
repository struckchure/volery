// Ports of glam 0.33.12's tests/mat3.rs for Mat3 and DMat3. Each test in
// glam's `impl_mat3_tests` macro is a generic helper here, run for f32 and
// f64. Not ported: Rust reference forms (`&m * v`, `&2.0 * m`, …),
// `should_panic!` / `should_glam_assert!` cases (V tests cannot catch a
// panic), `{:?}` Debug formatting, `as_ref` / `as_mut` (`impl_as_ref_tests`:
// no V equivalent; `to_cols_array` covers reading). Arriving with later
// tasks: `mod mat3a` and `test_mul_vec3a` (`Mat3A`, `Vec3A`: T4b).
//
// V compiles each `_test.v` file on its own, so the small helpers shared with
// the other test files (`min_positive_of`, `glam_eps`, …) are repeated here.
module math

const mat3_identity_3x3 = [[1.0, 0.0, 0.0]!, [0.0, 1.0, 0.0]!, [0.0, 0.0, 1.0]!]!
const mat3_array3x3 = [[1.0, 2.0, 3.0]!, [4.0, 5.0, 6.0]!, [7.0, 8.0, 9.0]!]!
const mat3_array1x9 = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0]!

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

fn v2[T](x T, y T) Vec2T[T] {
	return Vec2T[T]{x, y}
}

fn v3[T](x T, y T, z T) Vec3T[T] {
	return Vec3T[T]{x, y, z}
}

fn a9[T](a [9]f64) [9]T {
	return [T(a[0]), T(a[1]), T(a[2]), T(a[3]), T(a[4]), T(a[5]), T(a[6]), T(a[7]), T(a[8])]!
}

fn a3x3[T](a [3][3]f64) [3][3]T {
	return [[T(a[0][0]), T(a[0][1]), T(a[0][2])]!, [T(a[1][0]), T(a[1][1]), T(a[1][2])]!,
		[T(a[2][0]), T(a[2][1]), T(a[2][2])]!]!
}

fn m3_from_2d[T](a [3][3]f64) Mat3T[T] {
	return mat3t_from_cols_array_2d[T](a3x3[T](a))
}

fn m3_identity[T]() Mat3T[T] {
	return mat3t_from_diagonal[T](v3(T(1), T(1), T(1)))
}

fn m3_zero[T]() Mat3T[T] {
	return Mat3T[T]{}
}

// --- impl_mat3_tests (tests/mat3.rs:4) ----------------------------------------------

// tests/mat3.rs:16
fn check_inverse_tiny_entries[T]() {
	t := min_positive_of[T]() / T(8)
	m := mat3t_from_diagonal[T](v3(t, T(1), T(1)))
	assert m.try_inverse() == none
	assert m.inverse_or_zero() == m3_zero[T]()
}

fn test_inverse_tiny_entries() {
	check_inverse_tiny_entries[f32]()
	check_inverse_tiny_entries[f64]()
}

// tests/mat3.rs:26
fn check_inverse_cofactor_overflow[T]() {
	a := s_sqrt(max_of[T]()) * T(2)
	m := mat3t_from_diagonal[T](v3(a, a, T(1) / a))
	assert s_is_finite(m.determinant())
	assert s_is_finite(T(1) / m.determinant())
	assert m.try_inverse() == none
	assert m.inverse_or_zero() == m3_zero[T]()
}

fn test_inverse_cofactor_overflow() {
	check_inverse_cofactor_overflow[f32]()
	check_inverse_cofactor_overflow[f64]()
}

// tests/mat3.rs:38
fn check_const[T]() {
	m0 := mat3t_from_cols[T](v3(T(1), T(2), T(3)), v3(T(4), T(5), T(6)), v3(T(7), T(8),
		T(9)))
	m1 := mat3t_from_cols_array[T](a9[T](mat3_array1x9))
	m2 := m3_from_2d[T](mat3_array3x3)
	assert m0.to_cols_array() == a9[T](mat3_array1x9)
	assert m1.to_cols_array() == a9[T](mat3_array1x9)
	assert m2.to_cols_array() == a9[T](mat3_array1x9)
}

fn test_const() {
	check_const[f32]()
	check_const[f64]()
}

// tests/mat3.rs:52
fn check_mat3_identity[T]() {
	identity := m3_identity[T]()
	assert identity == mat3t_from_cols_array[T](a9[T]([1.0, 0, 0, 0, 1, 0, 0, 0, 1]!))
	assert identity.to_cols_array_2d() == a3x3[T](mat3_identity_3x3)
	assert m3_from_2d[T](mat3_identity_3x3) == identity
	assert identity * identity == identity
	assert mat3t_from_diagonal[T](v3(T(1), T(1), T(1))) == identity
}

fn test_mat3_identity() {
	check_mat3_identity[f32]()
	check_mat3_identity[f64]()
	assert mat3_identity == m3_identity[f32]()
	assert dmat3_identity == m3_identity[f64]()
	// glam's `Default` is the identity; a V zero value is the zero matrix.
	assert Mat3{} == mat3_zero
}

// tests/mat3.rs:69
fn test_mat3_zero() {
	assert mat3_zero == mat3_from_cols_array([f32(0), 0, 0, 0, 0, 0, 0, 0, 0]!)
	assert dmat3_zero == dmat3_from_cols_array([0.0, 0, 0, 0, 0, 0, 0, 0, 0]!)
}

// tests/mat3.rs:76
fn test_mat3_nan() {
	assert mat3_nan.is_nan()
	assert !mat3_nan.is_finite()
	assert dmat3_nan.is_nan()
	assert !dmat3_nan.is_finite()
}

// tests/mat3.rs:81
fn check_mat3_accessors[T]() {
	mut m := m3_zero[T]()
	m.x_axis = v3(T(1), T(2), T(3))
	m.y_axis = v3(T(4), T(5), T(6))
	m.z_axis = v3(T(7), T(8), T(9))
	assert m3_from_2d[T](mat3_array3x3) == m
	assert m.x_axis == v3(T(1), T(2), T(3))
	assert m.y_axis == v3(T(4), T(5), T(6))
	assert m.z_axis == v3(T(7), T(8), T(9))

	assert m.col(0) == v3(T(1), T(2), T(3))
	assert m.col(1) == v3(T(4), T(5), T(6))
	assert m.col(2) == v3(T(7), T(8), T(9))

	assert m.row(0) == v3(T(1), T(4), T(7))
	assert m.row(1) == v3(T(2), T(5), T(8))
	assert m.row(2) == v3(T(3), T(6), T(9))

	// glam's `zyx` swizzle, which Bevy does not use (spec §3.2)
	for i in 0 .. 3 {
		c := m.col(i)
		mut p := m.col_mut(i)
		unsafe {
			*p = v3(c.z, c.y, c.x)
		}
	}
	assert m.col(0) == v3(T(3), T(2), T(1))
	assert m.col(1) == v3(T(6), T(5), T(4))
	assert m.col(2) == v3(T(9), T(8), T(7))
}

fn test_mat3_accessors() {
	check_mat3_accessors[f32]()
	check_mat3_accessors[f64]()
}

// tests/mat3.rs:114
fn check_mat3_rows[T]() {
	row_major := a9[T]([1.0, 4.0, 7.0, 2.0, 5.0, 8.0, 3.0, 6.0, 9.0]!)
	m := mat3t_from_cols_array[T](a9[T](mat3_array1x9))

	assert m.to_rows_array() == row_major
	assert m == mat3t_from_rows_array[T](row_major)
	assert m == mat3t_from_rows_slice[T](row_major[..])
	assert m == mat3t_from_rows[T](m.row(0), m.row(1), m.row(2))

	// rows are just the columns of the transpose
	assert m.to_rows_array() == m.transpose().to_cols_array()
	assert mat3t_from_rows_array[T](a9[T](mat3_array1x9)) == mat3t_from_cols_array[T](a9[T](mat3_array1x9)).transpose()

	mut m2 := m3_zero[T]()
	m2.set_row(0, m.row(0))
	m2.set_row(1, m.row(1))
	m2.set_row(2, m.row(2))
	assert m == m2

	m0 := mat3t_from_rows[T](v3(T(1), T(4), T(7)), v3(T(2), T(5), T(8)), v3(T(3), T(6),
		T(9)))
	m1 := mat3t_from_rows_array[T](row_major)
	m3 := mat3t_from_rows_slice[T](row_major[..])
	assert m0.to_cols_array() == a9[T](mat3_array1x9)
	assert m1.to_cols_array() == a9[T](mat3_array1x9)
	assert m3.to_cols_array() == a9[T](mat3_array1x9)
	assert m0.to_rows_array() == row_major
}

fn test_mat3_rows() {
	check_mat3_rows[f32]()
	check_mat3_rows[f64]()
}

// tests/mat3.rs:159
fn check_mat3_from_axes[T]() {
	a := m3_from_2d[T](mat3_array3x3)
	assert a.to_cols_array_2d() == a3x3[T](mat3_array3x3)
	b := mat3t_from_cols[T](v3(T(1), T(2), T(3)), v3(T(4), T(5), T(6)), v3(T(7), T(8),
		T(9)))
	assert a == b
	d := b.to_cols_array()
	f := mat3t_from_cols_array[T](d)
	assert b == f
}

fn test_mat3_from_axes() {
	check_mat3_from_axes[f32]()
	check_mat3_from_axes[f64]()
	// glam's `mat3(…)` / `dmat3(…)` free functions
	assert mat3(vec3(1, 2, 3), vec3(4, 5, 6), vec3(7, 8, 9)) == m3_from_2d[f32](mat3_array3x3)
	assert dmat3(dvec3(1, 2, 3), dvec3(4, 5, 6), dvec3(7, 8, 9)) == dmat3_from_cols_array_2d(mat3_array3x3)
}

// tests/mat3.rs:179
fn check_from_rotation[T]() {
	eps := glam_eps[T]()
	rot_x1 := mat3t_from_rotation_x[T](deg(T(180)))
	rot_x2 := mat3t_from_axis_angle[T](v3(T(1), T(0), T(0)), deg(T(180)))
	assert rot_x1.abs_diff_eq(rot_x2, eps)

	rot_y1 := mat3t_from_rotation_y[T](deg(T(180)))
	rot_y2 := mat3t_from_axis_angle[T](v3(T(0), T(1), T(0)), deg(T(180)))
	assert rot_y1.abs_diff_eq(rot_y2, eps)

	rot_z1 := mat3t_from_rotation_z[T](deg(T(180)))
	rot_z2 := mat3t_from_axis_angle[T](v3(T(0), T(0), T(1)), deg(T(180)))
	assert rot_z1.abs_diff_eq(rot_z2, eps)

	rot_x3 := mat3t_from_quat[T](quatt_from_rotation_x[T](deg(T(180))))
	assert rot_x1.abs_diff_eq(rot_x3, eps)
	rot_y3 := mat3t_from_quat[T](quatt_from_rotation_y[T](deg(T(180))))
	assert rot_y1.abs_diff_eq(rot_y3, eps)
	rot_z3 := mat3t_from_quat[T](quatt_from_rotation_z[T](deg(T(180))))
	assert rot_z1.abs_diff_eq(rot_z3, eps)
}

fn test_from_rotation() {
	check_from_rotation[f32]()
	check_from_rotation[f64]()
	q := dquat_from_rotation_y(0.5)
	assert dmat3_from_quat(q) == mat3t_from_quat[f64](q)
}

// tests/mat3.rs:202
fn check_diagonal[T]() {
	m := mat3t_from_cols_array[T](a9[T](mat3_array1x9))
	assert m.diagonal() == v3(T(1), T(5), T(9))
}

fn test_diagonal() {
	check_diagonal[f32]()
	check_diagonal[f64]()
}

// tests/mat3.rs:207
fn check_mat3_mul_vec3[T]() {
	m := mat3t_from_axis_angle[T](v3(T(0), T(0), T(1)), deg(T(90)))
	neg_x := v3(T(-1), T(0), T(0))
	assert neg_x.abs_diff_eq(m.mul_vec3(v3(T(0), T(1), T(0))), glam_eps[T]())
}

fn test_mat3_mul_vec3() {
	check_mat3_mul_vec3[f32]()
	check_mat3_mul_vec3[f64]()
}

// tests/mat3.rs:217
fn check_mat3_mul_transpose_vec3[T]() {
	v := v3(T(1), T(2), T(3))
	m := mat3t_from_cols_array[T](a9[T](mat3_array1x9))
	assert m.transpose().mul_vec3(v) == m.mul_transpose_vec3(v)
}

fn test_mat3_mul_transpose_vec3() {
	check_mat3_mul_transpose_vec3[f32]()
	check_mat3_mul_transpose_vec3[f64]()
}

// tests/mat3.rs:223
fn check_mat3_mul_diagonal[T]() {
	v := v3(T(1), T(2), T(3))
	assert m3_identity[T]() * mat3t_from_diagonal[T](v) == m3_identity[T]().mul_diagonal_scale(v)
}

fn test_mat3_mul_diagonal() {
	check_mat3_mul_diagonal[f32]()
	check_mat3_mul_diagonal[f64]()
}

// tests/mat3.rs:231
fn check_mat3_transform2d[T]() {
	zero := Vec2T[T]{}
	x := v2(T(1), T(0))
	y := v2(T(0), T(1))
	mut m := mat3t_from_translation[T](v2(T(2), T(4)))
	assert m.transform_vector2(zero) == zero
	assert m.transform_point2(zero) == v2(T(2), T(4))
	assert m.transform_point2(v2(T(-2), T(-4))) == zero

	m = mat3t_from_angle[T](deg(T(90)))
	assert y.abs_diff_eq(m.transform_vector2(x), T(1e-7))
	assert y.abs_diff_eq(m.transform_point2(x), T(1e-7))

	m = mat3t_from_scale[T](v2(T(2), T(4)))
	assert m.transform_vector2(x) == v2(T(2), T(0))
	assert m.transform_vector2(y) == v2(T(0), T(4))
	assert m.transform_point2(x) == v2(T(2), T(0))
	assert m.transform_point2(y) == v2(T(0), T(4))

	m = mat3t_from_scale_angle_translation[T](v2(T(0.5), T(1.5)), deg(T(90)), v2(T(1),
		T(2)))
	result2 := m.transform_vector2(y)
	assert v2(T(-1.5), T(0)).abs_diff_eq(result2, T(1.0e-6))
	assert result2.abs_diff_eq(m.mul_vec3(y.extend(T(0))).truncate(), glam_eps[T]())

	result3 := m.transform_point2(y)
	assert v2(T(-0.5), T(2)).abs_diff_eq(result3, T(1.0e-6))
	assert result3.abs_diff_eq(m.mul_vec3(y.extend(T(1))).truncate(), glam_eps[T]())
}

fn test_mat3_transform2d() {
	check_mat3_transform2d[f32]()
	check_mat3_transform2d[f64]()
}

// tests/mat3.rs:265
fn check_from_ypr[T]() {
	eps := glam_eps[T]()
	zero := deg(T(0))
	yaw := deg(T(30))
	pitch := deg(T(60))
	roll := deg(T(90))
	y0 := mat3t_from_rotation_y[T](yaw)
	y1 := mat3t_from_euler[T](.yxz, yaw, zero, zero)
	assert y0.abs_diff_eq(y1, eps)

	x0 := mat3t_from_rotation_x[T](pitch)
	x1 := mat3t_from_euler[T](.yxz, zero, pitch, zero)
	assert x0.abs_diff_eq(x1, eps)

	z0 := mat3t_from_rotation_z[T](roll)
	z1 := mat3t_from_euler[T](.yxz, zero, zero, roll)
	assert z0.abs_diff_eq(z1, eps)

	yx0 := y0 * x0
	yx1 := mat3t_from_euler[T](.yxz, yaw, pitch, zero)
	assert yx0.abs_diff_eq(yx1, T(1e-6))

	yxz0 := y0 * x0 * z0
	yxz1 := mat3t_from_euler[T](.yxz, yaw, pitch, roll)
	assert yxz0.abs_diff_eq(yxz1, T(1e-6))
}

fn test_from_ypr() {
	check_from_ypr[f32]()
	check_from_ypr[f64]()
}

// tests/mat3.rs:292
fn check_from_diagonal[T]() {
	m := mat3t_from_diagonal[T](v3(T(2), T(4), T(8)))
	eps := glam_eps[T]()
	assert m.mul_vec3(v3(T(1), T(1), T(1))).abs_diff_eq(v3(T(2), T(4), T(8)), eps)
	assert v3(T(2), T(0), T(0)).abs_diff_eq(m.x_axis, eps)
	assert v3(T(0), T(4), T(0)).abs_diff_eq(m.y_axis, eps)
	assert v3(T(0), T(0), T(8)).abs_diff_eq(m.z_axis, eps)
}

fn test_from_diagonal() {
	check_from_diagonal[f32]()
	check_from_diagonal[f64]()
}

// tests/mat3.rs:300
fn check_from_mat2[T]() {
	m2 := mat2t_from_cols_array_2d[T]([[T(1), T(2)]!, [T(3), T(4)]!]!)
	m3 := mat3t_from_mat2[T](m2)
	assert m3_from_2d[T]([[1.0, 2.0, 0.0]!, [3.0, 4.0, 0.0]!, [0.0, 0.0, 1.0]!]!) == m3
}

fn test_from_mat2() {
	check_from_mat2[f32]()
	check_from_mat2[f64]()
	assert dmat3_from_mat2(dmat2_from_cols_array([1.0, 2, 3, 4]!)) == mat3t_from_mat2[f64](dmat2_from_cols_array([
		1.0,
		2,
		3,
		4,
	]!))
}

// tests/mat3.rs:309
fn check_from_mat4[T]() {
	m4 := m4_from_2d[T]()
	m3 := mat3t_from_mat4[T](m4)
	assert m3_from_2d[T]([[1.0, 2.0, 3.0]!, [5.0, 6.0, 7.0]!, [9.0, 10.0, 11.0]!]!) == m3
}

fn test_from_mat4() {
	check_from_mat4[f32]()
	check_from_mat4[f64]()
	assert dmat3_from_mat4(m4_from_2d[f64]()) == mat3t_from_mat4[f64](m4_from_2d[f64]())
}

// m4_from_2d is tests/mat3.rs's `ARRAY4X4` as a Mat4T.
fn m4_from_2d[T]() Mat4T[T] {
	mut m := [16]T{}
	for i in 0 .. 16 {
		m[i] = T(i + 1)
	}
	return mat4t_from_cols_array[T](m)
}

// tests/mat3.rs:318 (`test_matrix_minor!`, tests/support/macros.rs:555)
fn check_from_mat4_minor[T]() {
	m4 := m4_from_2d[T]()
	for i in 0 .. 4 {
		for j in 0 .. 4 {
			m3 := mat3t_from_mat4_minor[T](m4, i, j)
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
	check_from_mat4_minor[f32]()
	check_from_mat4_minor[f64]()
	assert dmat3_from_mat4_minor(m4_from_2d[f64](), 2, 1) == mat3t_from_mat4_minor[f64](m4_from_2d[f64](),
		2, 1)
}

// tests/mat3.rs:330
fn check_mat3_transpose[T]() {
	m := mat3t_from_cols[T](v3(T(1), T(2), T(3)), v3(T(4), T(5), T(6)), v3(T(7), T(8),
		T(9)))
	mt := m.transpose()
	assert mt.x_axis == v3(T(1), T(4), T(7))
	assert mt.y_axis == v3(T(2), T(5), T(8))
	assert mt.z_axis == v3(T(3), T(6), T(9))
}

fn test_mat3_transpose() {
	check_mat3_transpose[f32]()
	check_mat3_transpose[f64]()
}

// tests/mat3.rs:342
fn check_mat3_det[T]() {
	assert m3_zero[T]().determinant() == T(0)
	assert m3_identity[T]().determinant() == T(1)
	assert mat3t_from_rotation_x[T](deg(T(90))).determinant() == T(1)
	assert mat3t_from_rotation_y[T](deg(T(180))).determinant() == T(1)
	assert mat3t_from_rotation_z[T](deg(T(270))).determinant() == T(1)
	assert mat3t_from_diagonal[T](v3(T(2), T(2), T(2))).determinant() == T(2) * T(2) * T(2)
}

fn test_mat3_det() {
	check_mat3_det[f32]()
	check_mat3_det[f64]()
}

// tests/mat3.rs:354
fn check_mat3_inverse[T]() {
	eps := glam_eps[T]()
	identity := m3_identity[T]()
	assert m3_zero[T]().try_inverse() == none
	assert m3_zero[T]().inverse_or_zero() == m3_zero[T]()
	assert identity.try_inverse() or { m3_zero[T]() } == identity
	assert identity.inverse_or_zero() == identity
	assert identity.inverse() == identity

	rotz := mat3t_from_rotation_z[T](deg(T(90)))
	assert rotz.try_inverse() != none
	rotz_inv := rotz.inverse()
	assert identity.abs_diff_eq(rotz * rotz_inv, eps)
	assert identity.abs_diff_eq(rotz_inv * rotz, eps)

	scale := mat3t_from_diagonal[T](v3(T(4), T(5), T(6)))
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
	check_mat3_inverse[f32]()
	check_mat3_inverse[f64]()
}

// tests/mat3.rs:386
fn check_mat3_ops[T]() {
	m0 := m3_from_2d[T](mat3_array3x3)
	m0x2 := m3_from_2d[T]([[2.0, 4.0, 6.0]!, [8.0, 10.0, 12.0]!, [14.0, 16.0, 18.0]!]!)
	m0_neg := m3_from_2d[T]([[-1.0, -2.0, -3.0]!, [-4.0, -5.0, -6.0]!, [-7.0, -8.0, -9.0]!]!)
	m0_recip := mat3t_from_cols_array_2d[T]([[T(1) / T(1), T(1) / T(2), T(1) / T(3)]!,
		[T(1) / T(4), T(1) / T(5), T(1) / T(6)]!, [T(1) / T(7), T(1) / T(8), T(1) / T(9)]!]!)

	assert m0.mul_scalar(T(2)) == m0x2
	assert m0x2.div_scalar(T(2)) == m0
	assert m0.recip() == m0_recip
	assert m0.rdiv_scalar(T(1)) == m0_recip
	assert m0.add_mat3(m0) == m0x2
	assert m0 + m0 == m0x2
	assert m0.sub_mat3(m0) == m3_zero[T]()
	assert m0 - m0 == m3_zero[T]()
	assert m0.neg() == m0_neg
	identity := m3_identity[T]()
	assert m0.abs_diff_eq(m0.mul_mat3(identity), glam_eps[T]())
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
	assert m1 == m3_zero[T]()
	m1 = identity
	m1 *= m0
	assert m1 == m0
}

fn test_mat3_ops() {
	check_mat3_ops[f32]()
	check_mat3_ops[f64]()
}

// tests/mat3.rs:489
fn check_mat3_abs[T]() {
	a := m3_from_2d[T](mat3_array3x3)
	b := a.neg()
	assert b.abs() == a
}

fn test_mat3_abs() {
	check_mat3_abs[f32]()
	check_mat3_abs[f64]()
}

// tests/mat3.rs:495
fn test_mat3_fmt() {
	a := mat3_from_cols_array_2d(a3x3[f32](mat3_array3x3))
	assert '${a}' == '[[1, 2, 3], [4, 5, 6], [7, 8, 9]]'
	assert a.str_prec(1) == '[[1.0, 2.0, 3.0], [4.0, 5.0, 6.0], [7.0, 8.0, 9.0]]'
	b := dmat3_from_cols_array_2d(mat3_array3x3)
	assert '${b}' == '[[1, 2, 3], [4, 5, 6], [7, 8, 9]]'
	assert b.str_prec(1) == '[[1.0, 2.0, 3.0], [4.0, 5.0, 6.0], [7.0, 8.0, 9.0]]'
}

// tests/mat3.rs:509
fn check_mat3_to_from_slice[T]() {
	m := mat3t_from_cols_slice[T](a9[T](mat3_array1x9)[..])
	assert m == mat3t_from_cols_array[T](a9[T](mat3_array1x9))
	mut out := []T{len: 9}
	m.write_cols_to_slice(mut out)
	assert out == a9[T](mat3_array1x9)[..]
}

fn test_mat3_to_from_slice() {
	check_mat3_to_from_slice[f32]()
	check_mat3_to_from_slice[f64]()
}

// tests/mat3.rs:520
fn check_sum[T]() {
	id := m3_identity[T]()
	mut ms := []Mat3T[T]{}
	ms << id
	ms << id
	assert mat3t_sum[T](ms) == id + id
}

fn test_sum() {
	check_sum[f32]()
	check_sum[f64]()
}

// tests/mat3.rs:526
fn check_product[T]() {
	two := m3_identity[T]() + m3_identity[T]()
	mut ms := []Mat3T[T]{}
	ms << two
	ms << two
	assert mat3t_product[T](ms) == two * two
}

fn test_product() {
	check_product[f32]()
	check_product[f64]()
}

// tests/mat3.rs:532
fn check_mat3_is_finite[T]() {
	identity := m3_identity[T]()
	assert identity.is_finite()
	assert !identity.mul_scalar(inf_of[T]()).is_finite()
	assert !identity.mul_scalar(-inf_of[T]()).is_finite()
	assert !identity.mul_scalar(nan_of[T]()).is_finite()
}

fn test_mat3_is_finite() {
	check_mat3_is_finite[f32]()
	check_mat3_is_finite[f64]()
}

// --- mod mat3 / mod dmat3 (tests/mat3.rs:555, :623) ---------------------------------

// tests/mat3.rs:559, :627
fn test_align() {
	assert sizeof(Mat3) == 36
	assert sizeof(DMat3) == 72
}

// tests/mat3.rs:572
fn test_as() {
	assert mat3_from_cols_array([f32(1), 2, 3, 4, 5, 6, 7, 8, 9]!).as_dmat3() == dmat3_from_cols_array(mat3_array1x9)
	assert dmat3_from_cols_array(mat3_array1x9).as_mat3() == mat3_from_cols_array([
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
}

// Not in glam's tests (its `camera` tests cover them, T3b): the deprecated
// `look_to_*` / `look_at_*` rotations are orthonormal, map the view direction
// to -z (right-handed) or +z (left-handed), and agree with each other.
fn check_look[T]() {
	eps := T(1e-6)
	eye := v3(T(1), T(2), T(3))
	center := v3(T(4), T(-2), T(3))
	up := v3(T(0), T(1), T(0))
	dir := (center - eye).normalize()
	rh := mat3t_look_at_rh[T](eye, center, up)
	assert rh.abs_diff_eq(mat3t_look_to_rh[T](dir, up), eps)
	assert rh.mul_vec3(dir).abs_diff_eq(v3(T(0), T(0), T(-1)), eps)
	assert (rh * rh.transpose()).abs_diff_eq(m3_identity[T](), eps)
	lh := mat3t_look_at_lh[T](eye, center, up)
	assert lh.abs_diff_eq(mat3t_look_to_lh[T](dir, up), eps)
	assert lh.mul_vec3(dir).abs_diff_eq(v3(T(0), T(0), T(1)), eps)
}

fn test_look() {
	check_look[f32]()
	check_look[f64]()
	assert mat3_look_at_rh(vec3(1, 2, 3), vec3(4, -2, 3), vec3_y) == mat3t_look_at_rh[f32](vec3(1,
		2, 3), vec3(4, -2, 3), vec3_y)
}

// The Mat3 and DMat3 wrappers forward to the generic constructors.
fn test_mat3_constructors() {
	assert mat3_from_rotation_x(0.5) == mat3t_from_rotation_x[f32](0.5)
	assert dmat3_from_rotation_y(0.5) == mat3t_from_rotation_y[f64](0.5)
	assert mat3_from_rotation_z(0.5) == mat3t_from_rotation_z[f32](0.5)
	assert dmat3_from_axis_angle(dvec3_z, 0.5) == mat3t_from_axis_angle[f64](dvec3_z, 0.5)
	assert mat3_from_translation(vec2(1, 2)) == mat3t_from_translation[f32](vec2(1, 2))
	assert dmat3_from_angle(0.5) == mat3t_from_angle[f64](0.5)
	assert mat3_from_scale(vec2(2, 3)) == mat3_from_diagonal(vec3(2, 3, 1))
	assert dmat3_from_rows(dvec3(1, 4, 7), dvec3(2, 5, 8), dvec3(3, 6, 9)) == dmat3_from_cols_array(mat3_array1x9)
	assert dmat3_from_rows_array([1.0, 4, 7, 2, 5, 8, 3, 6, 9]!) == dmat3_from_cols_array(mat3_array1x9)
	assert dmat3_from_cols_slice(mat3_array1x9[..]) == dmat3_from_rows_slice([1.0, 4, 7, 2, 5,
		8, 3, 6, 9])
}
