// Ports of glam 0.33.12's tests/affine3.rs for Affine3 and DAffine3. Each
// test in glam's `impl_affine3_tests` macro is a generic helper here, run for
// f32 and f64; the f32 run uses `QuatT[f32]` and `Mat4T[f32]` where glam uses
// the SIMD-layout `Quat` and `Mat4`. `assert_approx_eq!` without a tolerance
// is glam's `f32::EPSILON` for both types (`glam_eps`).
//
// Not ported: Rust reference forms (`&a * b`, `m *= &a`), `should_panic!` /
// `should_glam_assert!` cases (V tests cannot catch a panic), and
// `assert_eq!(IDENTITY, default())` (a V zero value is the zero transform;
// `affine3t_identity` is glam's `Default`). `mod affine3a`
// (`test_from_affine3a`, `test_affine3_mul_vec3a`, its `test_as` and its run
// of `impl_affine3_tests`) and `DAffine3::as_affine3a` run against the
// SIMD-layout `Affine3A` in affine3a_test.v (T4c).
//
// V compiles each `_test.v` file on its own, so the small helpers shared with
// the other test files are repeated here.
module math

const affine3_matrix1d = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0]!
const affine3_matrix2d = [[1.0, 2.0, 3.0]!, [4.0, 5.0, 6.0]!, [7.0, 8.0, 9.0]!, [10.0, 11.0, 12.0]!]!

fn glam_eps[T]() T {
	return T(f32_epsilon)
}

fn nan_of[T]() T {
	$if T is f32 {
		return f32_nan
	} $else {
		return f64_nan
	}
}

fn neg_inf_of[T]() T {
	$if T is f32 {
		return f32_neg_infinity
	} $else {
		return f64_neg_infinity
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

fn vx[T]() Vec3T[T] {
	return Vec3T[T]{T(1), T(0), T(0)}
}

fn vy[T]() Vec3T[T] {
	return Vec3T[T]{T(0), T(1), T(0)}
}

fn vz[T]() Vec3T[T] {
	return Vec3T[T]{T(0), T(0), T(1)}
}

fn a12[T](a [12]f64) [12]T {
	mut r := [12]T{}
	for i in 0 .. 12 {
		r[i] = T(a[i])
	}
	return r
}

fn a4x3[T](a [4][3]f64) [4][3]T {
	mut r := [4][3]T{}
	for i in 0 .. 4 {
		for j in 0 .. 3 {
			r[i][j] = T(a[i][j])
		}
	}
	return r
}

fn arr3[T](a [3]T) Vec3T[T] {
	return Vec3T[T]{a[0], a[1], a[2]}
}

fn af3_identity[T]() Affine3T[T] {
	return affine3t_identity[T]()
}

fn af3_zero[T]() Affine3T[T] {
	return Affine3T[T]{}
}

fn af3_nan[T]() Affine3T[T] {
	n := nan_of[T]()
	nv := v3(n, n, n)
	return affine3t_from_cols[T](nv, nv, nv, nv)
}

// --- impl_affine3_tests (tests/affine3.rs:4) ---------------------------------------

// tests/affine3.rs:16
fn check_affine3_identity[T]() {
	assert af3_identity[T]() == af3_identity[T]() * af3_identity[T]()
}

fn test_affine3_identity() {
	check_affine3_identity[f32]()
	check_affine3_identity[f64]()
	assert affine3_identity == affine3t_identity[f32]()
	assert daffine3_identity == affine3t_identity[f64]()
}

// tests/affine3.rs:21
fn check_affine3_zero[T]() {
	assert af3_zero[T]().transform_point3(v3(T(1), T(2), T(3))) == Vec3T[T]{}
}

fn test_affine3_zero() {
	check_affine3_zero[f32]()
	check_affine3_zero[f64]()
	assert affine3_zero == af3_zero[f32]()
	assert daffine3_zero == af3_zero[f64]()
}

// tests/affine3.rs:28
fn check_affine3_nan[T]() {
	assert af3_nan[T]().is_nan()
	assert !af3_nan[T]().is_finite()
}

fn test_affine3_nan() {
	check_affine3_nan[f32]()
	check_affine3_nan[f64]()
	assert affine3_nan.is_nan() && !affine3_nan.is_finite()
	assert daffine3_nan.is_nan() && !daffine3_nan.is_finite()
}

// tests/affine3.rs:33
fn check_affine3_from_cols[T]() {
	m2d := a4x3[T](affine3_matrix2d)
	m1d := a12[T](affine3_matrix1d)
	mut a := affine3t_from_cols[T](arr3[T](m2d[0]), arr3[T](m2d[1]), arr3[T](m2d[2]),
		arr3[T](m2d[3]))
	assert a.to_cols_array_2d() == m2d
	a = affine3t_from_cols_array[T](m1d)
	assert a.to_cols_array() == m1d
	a = affine3t_from_cols_array_2d[T](m2d)
	assert a.to_cols_array_2d() == m2d
}

fn test_affine3_from_cols() {
	check_affine3_from_cols[f32]()
	check_affine3_from_cols[f64]()
}

// tests/affine3.rs:49 (glam reads the columns through `Deref`; here the
// accessors read and `matrix3` / `translation` are written)
fn check_affine3_deref[T]() {
	m2d := a4x3[T](affine3_matrix2d)
	a := affine3t_from_cols_array_2d[T](m2d)
	assert a.x_axis().to_array() == m2d[0]
	assert a.y_axis().to_array() == m2d[1]
	assert a.z_axis().to_array() == m2d[2]
	assert a.w_axis().to_array() == m2d[3]

	mut b := a
	b.matrix3.x_axis = b.x_axis().mul_scalar(T(0))
	b.matrix3.y_axis = b.y_axis().mul_scalar(T(0))
	b.matrix3.z_axis = b.z_axis().mul_scalar(T(0))
	b.translation = b.w_axis().mul_scalar(T(0))
	assert b == af3_zero[T]()
}

fn test_affine3_deref() {
	check_affine3_deref[f32]()
	check_affine3_deref[f64]()
}

// tests/affine3.rs:64
fn check_affine3_from_mat3[T]() {
	m2d := a4x3[T](affine3_matrix2d)
	m := mat3t_from_cols_array_2d[T]([m2d[0], m2d[1], m2d[2]]!)
	mut a := affine3t_from_mat3[T](m)
	assert a.matrix3 == m
	assert a.translation == Vec3T[T]{}

	t := arr3[T](m2d[3])
	a = affine3t_from_mat3_translation[T](m, t)
	assert a.to_cols_array_2d() == m2d
}

fn test_affine3_from_mat3() {
	check_affine3_from_mat3[f32]()
	check_affine3_from_mat3[f64]()
}

// tests/affine3.rs:75 (glam's name: `test_affine2_from_mat4`)
fn check_affine2_from_mat4[T]() {
	m := mat4t_from_cols_array_2d[T]([[T(1), T(2), T(3), T(0)]!, [T(4), T(5), T(6), T(0)]!,
		[T(7), T(8), T(9), T(0)]!, [T(10), T(11), T(12), T(1)]!]!)
	a := affine3t_from_mat4[T](m)
	assert a.to_cols_array_2d() == a4x3[T](affine3_matrix2d)
	assert m == mat4t_from_affine3[T](a)
}

fn test_affine2_from_mat4() {
	check_affine2_from_mat4[f32]()
	check_affine2_from_mat4[f64]()
	m := dmat4_from_affine3(daffine3_from_cols_array_2d(affine3_matrix2d))
	assert daffine3_from_mat4(m) == daffine3_from_cols_array_2d(affine3_matrix2d)
}

// tests/affine3.rs:88
fn check_affine3_translation[T]() {
	translate := affine3t_from_translation[T](v3(T(1), T(2), T(3)))
	assert translate.translation == v3(T(1), T(2), T(3))
	assert translate.transform_point3(v3(T(2), T(3), T(4))) == v3(T(3), T(5), T(7))
}

fn test_affine3_translation() {
	check_affine3_translation[f32]()
	check_affine3_translation[f64]()
}

// tests/affine3.rs:97
fn check_from_rotation[T]() {
	eps := T(2) * glam_eps[T]()
	rot_x1 := affine3t_from_rotation_x[T](deg(T(180)))
	rot_x2 := affine3t_from_axis_angle[T](vx[T](), deg(T(180)))
	assert rot_x1.abs_diff_eq(rot_x2, eps)
	rot_y1 := affine3t_from_rotation_y[T](deg(T(180)))
	rot_y2 := affine3t_from_axis_angle[T](vy[T](), deg(T(180)))
	assert rot_y1.abs_diff_eq(rot_y2, eps)
	rot_z1 := affine3t_from_rotation_z[T](deg(T(180)))
	rot_z2 := affine3t_from_axis_angle[T](vz[T](), deg(T(180)))
	assert rot_z1.abs_diff_eq(rot_z2, eps)

	assert affine3t_from_rotation_x[T](deg(T(180))).abs_diff_eq(affine3t_from_quat[T](quatt_from_rotation_x[T](deg(T(180)))),
		glam_eps[T]())

	assert quatt_from_affine3[T](affine3t_from_rotation_x[T](deg(T(180)))).abs_diff_eq(quatt_from_rotation_x[T](deg(T(180))),
		glam_eps[T]())

	m := affine3t_from_rotation_translation[T](quatt_from_rotation_x[T](deg(T(90))),
		v3(T(1), T(2), T(3)))
	result3 := m.transform_vector3(vy[T]())
	assert v3(T(0), T(0), T(1)).abs_diff_eq(result3, T(1.0e-6))
}

fn test_from_rotation() {
	check_from_rotation[f32]()
	check_from_rotation[f64]()
}

// tests/affine3.rs:145
fn check_affine3_mul[T]() {
	mut m := affine3t_from_axis_angle[T](vz[T](), deg(T(90)))
	mut result3 := m.transform_vector3(vy[T]())
	assert v3(T(-1), T(0), T(0)).abs_diff_eq(result3, glam_eps[T]())

	m = affine3t_from_scale_rotation_translation[T](v3(T(0.5), T(1.5), T(2)), quatt_from_rotation_x[T](deg(T(90))),
		v3(T(1), T(2), T(3)))
	result3 = m.transform_vector3(vy[T]())
	assert v3(T(0), T(0), T(1.5)).abs_diff_eq(result3, T(1.0e-6))

	result3 = m.transform_point3(vy[T]())
	assert v3(T(1), T(2), T(4.5)).abs_diff_eq(result3, T(1.0e-6))
}

fn test_affine3_mul() {
	check_affine3_mul[f32]()
	check_affine3_mul[f64]()
}

// tests/affine3.rs:162
fn check_from_scale[T]() {
	m := affine3t_from_scale[T](v3(T(2), T(4), T(8)))
	assert m.transform_point3(v3(T(1), T(1), T(1))).abs_diff_eq(v3(T(2), T(4), T(8)),
		glam_eps[T]())
}

fn test_from_scale() {
	check_from_scale[f32]()
	check_from_scale[f64]()
}

// tests/affine3.rs:170
fn check_affine3_inverse[T]() {
	eps := glam_eps[T]()
	id := af3_identity[T]()
	inv := id.inverse()
	assert id.abs_diff_eq(inv, eps)

	rotz := affine3t_from_rotation_z[T](deg(T(90)))
	rotz_inv := rotz.inverse()
	assert id.abs_diff_eq(rotz * rotz_inv, eps)
	assert id.abs_diff_eq(rotz_inv * rotz, eps)

	trans := affine3t_from_translation[T](v3(T(1), T(2), T(3)))
	trans_inv := trans.inverse()
	assert id.abs_diff_eq(trans * trans_inv, eps)
	assert id.abs_diff_eq(trans_inv * trans, eps)

	scale := affine3t_from_scale[T](v3(T(4), T(5), T(6)))
	scale_inv := scale.inverse()
	assert id.abs_diff_eq(scale * scale_inv, eps)
	assert id.abs_diff_eq(scale_inv * scale, eps)

	mut m := scale * rotz * trans
	mut m_inv := m.inverse()
	assert id.abs_diff_eq(m * m_inv, T(1.0e-5))
	assert id.abs_diff_eq(m_inv * m, T(1.0e-5))
	assert m_inv.abs_diff_eq(trans_inv * rotz_inv * scale_inv, T(1.0e-6))

	// Make sure we can invert a shear matrix:
	m = affine3t_from_axis_angle[T](vx[T](), T(0.5)) * affine3t_from_scale[T](v3(T(1), T(0.5),
		T(2))) * affine3t_from_axis_angle[T](vx[T](), T(-0.5))
	m_inv = m.inverse()
	assert id.abs_diff_eq(m * m_inv, T(1.0e-5))
	assert id.abs_diff_eq(m_inv * m, T(1.0e-5))
}

fn test_affine3_inverse() {
	check_affine3_inverse[f32]()
	check_affine3_inverse[f64]()
}

// tests/affine3.rs:206
fn check_affine3_decompose[T]() {
	eps := glam_eps[T]()
	// identity
	mut out_scale, mut out_rotation, mut out_translation := af3_identity[T]().to_scale_rotation_translation()
	assert v3(T(1), T(1), T(1)).abs_diff_eq(out_scale, eps)
	assert out_rotation.is_near_identity()
	assert Vec3T[T]{}.abs_diff_eq(out_translation, eps)

	// no scale (out_rotation differs from in_rotation but gives the same matrix)
	mut in_scale := v3(T(1), T(1), T(1))
	in_translation := v3(T(-2), T(4), T(-0.125))
	in_rotation := quatt_from_euler[T](.yxz, deg(T(-45)), deg(T(180)), deg(T(270)))
	mut in_mat := affine3t_from_scale_rotation_translation[T](in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_rotation_translation()
	assert in_scale.abs_diff_eq(out_scale, T(1e-6))
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(affine3t_from_scale_rotation_translation[T](out_scale, out_rotation,
		out_translation), T(1e-6))

	// positive scale
	in_scale = v3(T(1), T(2), T(4))
	in_mat = affine3t_from_scale_rotation_translation[T](in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_rotation_translation()
	assert in_scale.abs_diff_eq(out_scale, T(1e-6))
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(affine3t_from_scale_rotation_translation[T](out_scale, out_rotation,
		out_translation), T(1e-5))

	// negative scale
	in_scale = v3(T(-4), T(1), T(2))
	in_mat = affine3t_from_scale_rotation_translation[T](in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_rotation_translation()
	assert in_scale.abs_diff_eq(out_scale, T(1e-6))
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(affine3t_from_scale_rotation_translation[T](out_scale, out_rotation,
		out_translation), T(1e-5))

	// negative scale: out_scale and out_rotation differ but give the same matrix
	in_scale = v3(T(4), T(-1), T(-2))
	in_mat = affine3t_from_scale_rotation_translation[T](in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_rotation_translation()
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(affine3t_from_scale_rotation_translation[T](out_scale, out_rotation,
		out_translation), T(1e-6))
}

fn test_affine3_decompose() {
	check_affine3_decompose[f32]()
	check_affine3_decompose[f64]()
}

// tests/affine3.rs:291
fn check_affine3_ops[T]() {
	eps := glam_eps[T]()
	id := af3_identity[T]()
	m0 := affine3t_from_cols_array_2d[T](a4x3[T](affine3_matrix2d))
	assert m0.abs_diff_eq(m0 * id, eps)
	assert m0.abs_diff_eq(id * m0, eps)

	mut m1 := m0
	m1 *= id
	assert m1.abs_diff_eq(m0, eps)

	mat4 := mat4t_from_affine3[T](m0)
	assert mat4.abs_diff_eq(id.mul_mat4(mat4), eps)
	assert mat4.abs_diff_eq(mat4.mul_affine3(id), eps)

	mut n := mat4
	n = n.mul_affine3(id)
	assert mat4.abs_diff_eq(n, eps)
}

fn test_affine3_ops() {
	check_affine3_ops[f32]()
	check_affine3_ops[f64]()
}

// tests/affine3.rs:328
fn check_affine3_fmt[T]() {
	a := affine3t_from_cols_array_2d[T](a4x3[T](affine3_matrix2d))
	assert a.str() == '[[1, 2, 3], [4, 5, 6], [7, 8, 9], [10, 11, 12]]'
	assert a.str_prec(1) == '[[1.0, 2.0, 3.0], [4.0, 5.0, 6.0], [7.0, 8.0, 9.0], [10.0, 11.0, 12.0]]'
}

fn test_affine3_fmt() {
	check_affine3_fmt[f32]()
	check_affine3_fmt[f64]()
	assert '${affine3_from_cols_array_2d(a4x3[f32](affine3_matrix2d))}' == '[[1, 2, 3], [4, 5, 6], [7, 8, 9], [10, 11, 12]]'
	assert '${daffine3_from_cols_array_2d(affine3_matrix2d)}' == '[[1, 2, 3], [4, 5, 6], [7, 8, 9], [10, 11, 12]]'
}

// tests/affine3.rs:340
fn check_affine3_to_from_slice[T]() {
	m1d := a12[T](affine3_matrix1d)
	m2d := a4x3[T](affine3_matrix2d)
	m := affine3t_from_cols_slice[T](m1d[..])
	assert affine3t_from_cols_array[T](m1d) == m
	assert m.to_cols_array() == m1d
	assert m.to_cols_array_2d() == m2d
	mut out := []T{len: 12}
	m.write_cols_to_slice(mut out)
	assert out == m1d[..]
	assert m == affine3t_from_cols[T](arr3[T](m2d[0]), arr3[T](m2d[1]), arr3[T](m2d[2]),
		arr3[T](m2d[3]))
}

fn test_affine3_to_from_slice() {
	check_affine3_to_from_slice[f32]()
	check_affine3_to_from_slice[f64]()
}

// tests/affine3.rs:362
fn check_product[T]() {
	ident := af3_identity[T]()
	assert affine3t_product[T]([ident, ident]) == ident * ident
}

fn test_product() {
	check_product[f32]()
	check_product[f64]()
}

// tests/affine3.rs:367
fn check_affine3_is_finite[T]() {
	assert affine3t_from_scale[T](v3(T(1), T(1), T(1))).is_finite()
	assert affine3t_from_scale[T](v3(T(0), T(1), T(1))).is_finite()
	assert !affine3t_from_scale[T](v3(T(1), nan_of[T](), T(1))).is_finite()
	assert !affine3t_from_scale[T](v3(T(1), T(1), neg_inf_of[T]())).is_finite()
}

fn test_affine3_is_finite() {
	check_affine3_is_finite[f32]()
	check_affine3_is_finite[f64]()
}

// --- mod affine3 / mod daffine3 (tests/affine3.rs:376, :437) ----------------------

// tests/affine3.rs:380 and :441
fn test_align() {
	assert sizeof(Affine3) == 48
	assert sizeof(DAffine3) == 96
}

// tests/affine3.rs:447 (the `as_affine3a` half is in affine3a_test.v)
fn test_as() {
	assert affine3_from_cols_array(a12[f32](affine3_matrix1d)) == daffine3_from_cols_array(affine3_matrix1d).as_affine3()
	assert daffine3_from_cols_array(affine3_matrix1d) == affine3_from_cols_array(a12[f32](affine3_matrix1d)).as_daffine3()
}

// --- added beyond glam ------------------------------------------------------------

// The wrappers forward to the generic constructors.
fn test_affine3_wrappers() {
	s := dvec3(2, 3, 4)
	t := dvec3(-1, 4, 0.5)
	q := dquat_from_axis_angle(dvec3(0, 0.6, 0.8), 0.5)
	m := dmat3_from_cols(dvec3(1, 2, 3), dvec3(4, 5, 6), dvec3(7, 8, 10))
	assert daffine3_from_scale(s) == affine3t_from_scale[f64](s)
	assert daffine3_from_quat(q) == affine3t_from_quat[f64](q)
	assert daffine3_from_axis_angle(dvec3(0, 0.6, 0.8), 0.5) == affine3t_from_axis_angle[f64](dvec3(0,
		0.6, 0.8), 0.5)
	assert daffine3_from_rotation_x(0.5) == affine3t_from_rotation_x[f64](0.5)
	assert daffine3_from_rotation_y(0.5) == affine3t_from_rotation_y[f64](0.5)
	assert daffine3_from_rotation_z(0.5) == affine3t_from_rotation_z[f64](0.5)
	assert daffine3_from_translation(t) == affine3t_from_translation[f64](t)
	assert daffine3_from_mat3(m) == affine3t_from_mat3[f64](m)
	assert daffine3_from_mat3_translation(m, t) == affine3t_from_mat3_translation[f64](m, t)
	assert daffine3_from_scale_rotation_translation(s, q, t) == affine3t_from_scale_rotation_translation[f64](s,
		q, t)
	assert daffine3_from_rotation_translation(q, t) == affine3t_from_rotation_translation[f64](q,
		t)
	assert daffine3_from_cols_slice(affine3_matrix1d[..]) == daffine3_from_cols_array(affine3_matrix1d)
	assert dquat_from_affine3(daffine3_from_quat(q)).abs_diff_eq(q, 1e-12)
	assert affine3_from_scale(vec3(2, 3, 4)) == affine3t_from_scale[f32](vec3(2, 3, 4))
	assert affine3_from_rotation_z(0.5) == affine3t_from_rotation_z[f32](0.5)
	assert affine3_from_translation(vec3(1, 2, 3)) == affine3t_from_translation[f32](vec3(1,
		2, 3))
	assert affine3_from_mat3(m.as_mat3()) == affine3t_from_mat3[f32](m.as_mat3())
}

// The deprecated view constructors agree with the Mat4T ones (glam's own
// deprecated `Affine3::look_*` and `Mat4::look_*` share the arithmetic), and
// a transform applied as a matrix agrees with the affine path.
fn test_affine3_matches_mat4() {
	eye := dvec3(1, 2, -5)
	center := dvec3(0, 0.5, 0)
	up := dvec3(0, 1, 0)
	assert dmat4_from_affine3(daffine3_look_at_rh(eye, center, up)).abs_diff_eq(dmat4_look_at_rh(eye,
		center, up), 1e-12)
	assert dmat4_from_affine3(daffine3_look_at_lh(eye, center, up)).abs_diff_eq(dmat4_look_at_lh(eye,
		center, up), 1e-12)

	a := daffine3_from_scale_rotation_translation(dvec3(2, 0.5, 3), dquat_from_rotation_y(0.75),
		dvec3(3, -1, 2))
	mm := dmat4_from_affine3(a)
	p := dvec3(0.25, -2, 1)
	assert a.transform_point3(p).abs_diff_eq(mm.transform_point3(p), 1e-12)
	assert a.transform_vector3(p).abs_diff_eq(mm.transform_vector3(p), 1e-12)
	assert dmat4_from_affine3(a.inverse()).abs_diff_eq(mm.inverse(), 1e-12)
	assert a.mul_mat4(mm).abs_diff_eq(mm * mm, 1e-12)
}
