// Ports of glam 0.33.12's tests/affine3.rs for the SIMD-layout Affine3A:
// `mod affine3a` (:389: test_from_affine3a, test_align, test_affine3_mul_vec3a,
// test_as and `impl_affine3_tests!(f32, Affine3A, Quat, Vec3, Mat3, Mat4)`),
// plus `mod daffine3`'s `DAffine3::as_affine3a` half of test_as (:447). The
// macro's helpers are affine3_test.v's generic `check_*[T]` rewritten for
// Affine3A by script (Affine3T[T] -> Affine3A, QuatT[T] -> Quat, Mat4T[T] ->
// Mat4, T -> f32; README, T4c), with the same values and line citations;
// glam's `Affine3A` API takes the packed `Vec3` for points, scales and
// translations, as here, and its columns are `Vec3A`. Not ported: as for
// affine3_test.v.
//
// V compiles each `_test.v` file on its own, so the helpers are repeated.
module math

const affine3_matrix1d = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0]!
const affine3_matrix2d = [[1.0, 2.0, 3.0]!, [4.0, 5.0, 6.0]!, [7.0, 8.0, 9.0]!, [10.0, 11.0, 12.0]!]!

fn glam_eps() f32 {
	return f32(f32_epsilon)
}

fn nan_of() f32 {
	return f32_nan
}

fn neg_inf_of() f32 {
	return f32_neg_infinity
}

// deg is tests/support.rs's `deg`: Rust's `to_radians` (`x * (π / 180)`,
// with π / 180 in f32's precision).
fn deg(x f32) f32 {
	return x * (f32(3.14159265358979323846264338327950288) / f32(180))
}

fn v3(x f32, y f32, z f32) Vec3 {
	return Vec3{x, y, z}
}

fn vx() Vec3 {
	return Vec3{f32(1), f32(0), f32(0)}
}

fn vy() Vec3 {
	return Vec3{f32(0), f32(1), f32(0)}
}

fn vz() Vec3 {
	return Vec3{f32(0), f32(0), f32(1)}
}

fn a12(a [12]f64) [12]f32 {
	mut r := [12]f32{}
	for i in 0 .. 12 {
		r[i] = f32(a[i])
	}
	return r
}

fn a4x3(a [4][3]f64) [4][3]f32 {
	mut r := [4][3]f32{}
	for i in 0 .. 4 {
		for j in 0 .. 3 {
			r[i][j] = f32(a[i][j])
		}
	}
	return r
}

fn arr3(a [3]f32) Vec3 {
	return Vec3{a[0], a[1], a[2]}
}

fn arr3a(a [3]f32) Vec3A {
	return Vec3A{a[0], a[1], a[2], 0}
}

fn af3_identity() Affine3A {
	return affine3a_identity
}

fn af3_zero() Affine3A {
	return Affine3A{}
}

fn af3_nan() Affine3A {
	n := nan_of()
	nv := vec3a(n, n, n)
	return affine3a_from_cols(nv, nv, nv, nv)
}

// --- impl_affine3_tests (tests/affine3.rs:4) ---------------------------------------

// tests/affine3.rs:16
fn check_affine3_identity() {
	assert af3_identity() == af3_identity() * af3_identity()
}

fn test_affine3_identity() {
	check_affine3_identity()
	assert affine3a_identity == affine3a_from_t(affine3t_identity[f32]())
}

// tests/affine3.rs:21
fn check_affine3_zero() {
	assert af3_zero().transform_point3(v3(f32(1), f32(2), f32(3))) == Vec3{}
}

fn test_affine3_zero() {
	check_affine3_zero()
	assert affine3a_zero == Affine3A{}
}

// tests/affine3.rs:28
fn check_affine3_nan() {
	assert af3_nan().is_nan()
	assert !af3_nan().is_finite()
}

fn test_affine3_nan() {
	check_affine3_nan()
	assert affine3a_nan.is_nan() && !affine3a_nan.is_finite()
}

// tests/affine3.rs:33
fn check_affine3_from_cols() {
	m2d := a4x3(affine3_matrix2d)
	m1d := a12(affine3_matrix1d)
	mut a := affine3a_from_cols(arr3a(m2d[0]), arr3a(m2d[1]), arr3a(m2d[2]), arr3a(m2d[3]))
	assert a.to_cols_array_2d() == m2d
	a = affine3a_from_cols_array(m1d)
	assert a.to_cols_array() == m1d
	a = affine3a_from_cols_array_2d(m2d)
	assert a.to_cols_array_2d() == m2d
}

fn test_affine3_from_cols() {
	check_affine3_from_cols()
}

// tests/affine3.rs:49 (glam reads the columns through `Deref`; here the
// accessors read and `matrix3` / `translation` are written)
fn check_affine3_deref() {
	m2d := a4x3(affine3_matrix2d)
	a := affine3a_from_cols_array_2d(m2d)
	assert a.x_axis().to_array() == m2d[0]
	assert a.y_axis().to_array() == m2d[1]
	assert a.z_axis().to_array() == m2d[2]
	assert a.w_axis().to_array() == m2d[3]

	mut b := a
	b.matrix3.x_axis = b.x_axis().mul_scalar(f32(0))
	b.matrix3.y_axis = b.y_axis().mul_scalar(f32(0))
	b.matrix3.z_axis = b.z_axis().mul_scalar(f32(0))
	b.translation = b.w_axis().mul_scalar(f32(0))
	assert b == af3_zero()
}

fn test_affine3_deref() {
	check_affine3_deref()
}

// tests/affine3.rs:64
fn check_affine3_from_mat3() {
	m2d := a4x3(affine3_matrix2d)
	m := mat3_from_cols_array_2d([m2d[0], m2d[1], m2d[2]]!)
	mut a := affine3a_from_mat3(m)
	assert a.matrix3 == m.to_mat3a()
	assert a.translation == Vec3A{}

	t := arr3(m2d[3])
	a = affine3a_from_mat3_translation(m, t)
	assert a.to_cols_array_2d() == m2d
}

fn test_affine3_from_mat3() {
	check_affine3_from_mat3()
}

// tests/affine3.rs:75 (glam's name: `test_affine2_from_mat4`)
fn check_affine2_from_mat4() {
	m := mat4_from_cols_array_2d([[f32(1), f32(2), f32(3), f32(0)]!, [f32(4), f32(5), f32(6), f32(0)]!,
		[f32(7), f32(8), f32(9), f32(0)]!, [f32(10), f32(11), f32(12), f32(1)]!]!)
	a := affine3a_from_mat4(m)
	assert a.to_cols_array_2d() == a4x3(affine3_matrix2d)
	assert m == mat4_from_affine3a(a)
}

fn test_affine2_from_mat4() {
	check_affine2_from_mat4()
}

// tests/affine3.rs:88
fn check_affine3_translation() {
	translate := affine3a_from_translation(v3(f32(1), f32(2), f32(3)))
	assert translate.translation == vec3a(1, 2, 3)
	assert translate.transform_point3(v3(f32(2), f32(3), f32(4))) == v3(f32(3), f32(5), f32(7))
}

fn test_affine3_translation() {
	check_affine3_translation()
}

// tests/affine3.rs:97
fn check_from_rotation() {
	eps := f32(2) * glam_eps()
	rot_x1 := affine3a_from_rotation_x(deg(f32(180)))
	rot_x2 := affine3a_from_axis_angle(vx(), deg(f32(180)))
	assert rot_x1.abs_diff_eq(rot_x2, eps)
	rot_y1 := affine3a_from_rotation_y(deg(f32(180)))
	rot_y2 := affine3a_from_axis_angle(vy(), deg(f32(180)))
	assert rot_y1.abs_diff_eq(rot_y2, eps)
	rot_z1 := affine3a_from_rotation_z(deg(f32(180)))
	rot_z2 := affine3a_from_axis_angle(vz(), deg(f32(180)))
	assert rot_z1.abs_diff_eq(rot_z2, eps)

	assert affine3a_from_rotation_x(deg(f32(180))).abs_diff_eq(affine3a_from_quat(quat_from_rotation_x(deg(f32(180)))),
		glam_eps())

	// glam: `Quat::from_affine3(&Affine3A::from_rotation_x(..).into())`
	assert quat_from_affine3(affine3a_from_rotation_x(deg(f32(180))).to_affine3()).abs_diff_eq(quat_from_rotation_x(deg(f32(180))),
		glam_eps())

	m := affine3a_from_rotation_translation(quat_from_rotation_x(deg(f32(90))),
		v3(f32(1), f32(2), f32(3)))
	result3 := m.transform_vector3(vy())
	assert v3(f32(0), f32(0), f32(1)).abs_diff_eq(result3, f32(1.0e-6))
}

fn test_from_rotation() {
	check_from_rotation()
}

// tests/affine3.rs:145
fn check_affine3_mul() {
	mut m := affine3a_from_axis_angle(vz(), deg(f32(90)))
	mut result3 := m.transform_vector3(vy())
	assert v3(f32(-1), f32(0), f32(0)).abs_diff_eq(result3, glam_eps())

	m = affine3a_from_scale_rotation_translation(v3(f32(0.5), f32(1.5), f32(2)), quat_from_rotation_x(deg(f32(90))),
		v3(f32(1), f32(2), f32(3)))
	result3 = m.transform_vector3(vy())
	assert v3(f32(0), f32(0), f32(1.5)).abs_diff_eq(result3, f32(1.0e-6))

	result3 = m.transform_point3(vy())
	assert v3(f32(1), f32(2), f32(4.5)).abs_diff_eq(result3, f32(1.0e-6))
}

fn test_affine3_mul() {
	check_affine3_mul()
}

// tests/affine3.rs:162
fn check_from_scale() {
	m := affine3a_from_scale(v3(f32(2), f32(4), f32(8)))
	assert m.transform_point3(v3(f32(1), f32(1), f32(1))).abs_diff_eq(v3(f32(2), f32(4), f32(8)),
		glam_eps())
}

fn test_from_scale() {
	check_from_scale()
}

// tests/affine3.rs:170
fn check_affine3_inverse() {
	eps := glam_eps()
	id := af3_identity()
	inv := id.inverse()
	assert id.abs_diff_eq(inv, eps)

	rotz := affine3a_from_rotation_z(deg(f32(90)))
	rotz_inv := rotz.inverse()
	assert id.abs_diff_eq(rotz * rotz_inv, eps)
	assert id.abs_diff_eq(rotz_inv * rotz, eps)

	trans := affine3a_from_translation(v3(f32(1), f32(2), f32(3)))
	trans_inv := trans.inverse()
	assert id.abs_diff_eq(trans * trans_inv, eps)
	assert id.abs_diff_eq(trans_inv * trans, eps)

	scale := affine3a_from_scale(v3(f32(4), f32(5), f32(6)))
	scale_inv := scale.inverse()
	assert id.abs_diff_eq(scale * scale_inv, eps)
	assert id.abs_diff_eq(scale_inv * scale, eps)

	mut m := scale * rotz * trans
	mut m_inv := m.inverse()
	assert id.abs_diff_eq(m * m_inv, f32(1.0e-5))
	assert id.abs_diff_eq(m_inv * m, f32(1.0e-5))
	assert m_inv.abs_diff_eq(trans_inv * rotz_inv * scale_inv, f32(1.0e-6))

	// Make sure we can invert a shear matrix:
	m = affine3a_from_axis_angle(vx(), f32(0.5)) * affine3a_from_scale(v3(f32(1), f32(0.5),
		f32(2))) * affine3a_from_axis_angle(vx(), f32(-0.5))
	m_inv = m.inverse()
	assert id.abs_diff_eq(m * m_inv, f32(1.0e-5))
	assert id.abs_diff_eq(m_inv * m, f32(1.0e-5))
}

fn test_affine3_inverse() {
	check_affine3_inverse()
}

// tests/affine3.rs:206
fn check_affine3_decompose() {
	eps := glam_eps()
	// identity
	mut out_scale, mut out_rotation, mut out_translation := af3_identity().to_scale_rotation_translation()
	assert v3(f32(1), f32(1), f32(1)).abs_diff_eq(out_scale, eps)
	assert out_rotation.is_near_identity()
	assert Vec3{}.abs_diff_eq(out_translation, eps)

	// no scale (out_rotation differs from in_rotation but gives the same matrix)
	mut in_scale := v3(f32(1), f32(1), f32(1))
	in_translation := v3(f32(-2), f32(4), f32(-0.125))
	in_rotation := quat_from_euler(.yxz, deg(f32(-45)), deg(f32(180)), deg(f32(270)))
	mut in_mat := affine3a_from_scale_rotation_translation(in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_rotation_translation()
	assert in_scale.abs_diff_eq(out_scale, f32(1e-6))
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(affine3a_from_scale_rotation_translation(out_scale, out_rotation,
		out_translation), f32(1e-6))

	// positive scale
	in_scale = v3(f32(1), f32(2), f32(4))
	in_mat = affine3a_from_scale_rotation_translation(in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_rotation_translation()
	assert in_scale.abs_diff_eq(out_scale, f32(1e-6))
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(affine3a_from_scale_rotation_translation(out_scale, out_rotation,
		out_translation), f32(1e-5))

	// negative scale
	in_scale = v3(f32(-4), f32(1), f32(2))
	in_mat = affine3a_from_scale_rotation_translation(in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_rotation_translation()
	assert in_scale.abs_diff_eq(out_scale, f32(1e-6))
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(affine3a_from_scale_rotation_translation(out_scale, out_rotation,
		out_translation), f32(1e-5))

	// negative scale: out_scale and out_rotation differ but give the same matrix
	in_scale = v3(f32(4), f32(-1), f32(-2))
	in_mat = affine3a_from_scale_rotation_translation(in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_rotation_translation()
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(affine3a_from_scale_rotation_translation(out_scale, out_rotation,
		out_translation), f32(1e-6))
}

fn test_affine3_decompose() {
	check_affine3_decompose()
}

// tests/affine3.rs:291
fn check_affine3_ops() {
	eps := glam_eps()
	id := af3_identity()
	m0 := affine3a_from_cols_array_2d(a4x3(affine3_matrix2d))
	assert m0.abs_diff_eq(m0 * id, eps)
	assert m0.abs_diff_eq(id * m0, eps)

	mut m1 := m0
	m1 *= id
	assert m1.abs_diff_eq(m0, eps)

	mat4 := mat4_from_affine3a(m0)
	assert mat4.abs_diff_eq(id.mul_mat4(mat4), eps)
	assert mat4.abs_diff_eq(mat4.mul_affine3a(id), eps)

	mut n := mat4
	n = n.mul_affine3a(id)
	assert mat4.abs_diff_eq(n, eps)
}

fn test_affine3_ops() {
	check_affine3_ops()
}

// tests/affine3.rs:328
fn check_affine3_fmt() {
	a := affine3a_from_cols_array_2d(a4x3(affine3_matrix2d))
	assert a.str() == '[[1, 2, 3], [4, 5, 6], [7, 8, 9], [10, 11, 12]]'
	assert a.str_prec(1) == '[[1.0, 2.0, 3.0], [4.0, 5.0, 6.0], [7.0, 8.0, 9.0], [10.0, 11.0, 12.0]]'
}

fn test_affine3_fmt() {
	check_affine3_fmt()
}

// tests/affine3.rs:340
fn check_affine3_to_from_slice() {
	m1d := a12(affine3_matrix1d)
	m2d := a4x3(affine3_matrix2d)
	m := affine3a_from_cols_slice(m1d[..])
	assert affine3a_from_cols_array(m1d) == m
	assert m.to_cols_array() == m1d
	assert m.to_cols_array_2d() == m2d
	mut out := []f32{len: 12}
	m.write_cols_to_slice(mut out)
	assert out == m1d[..]
	assert m == affine3a_from_cols(arr3a(m2d[0]), arr3a(m2d[1]), arr3a(m2d[2]), arr3a(m2d[3]))
}

fn test_affine3_to_from_slice() {
	check_affine3_to_from_slice()
}

// tests/affine3.rs:362
fn check_product() {
	ident := af3_identity()
	assert affine3a_product([ident, ident]) == ident * ident
}

fn test_product() {
	check_product()
}

// tests/affine3.rs:367
fn check_affine3_is_finite() {
	assert affine3a_from_scale(v3(f32(1), f32(1), f32(1))).is_finite()
	assert affine3a_from_scale(v3(f32(0), f32(1), f32(1))).is_finite()
	assert !affine3a_from_scale(v3(f32(1), nan_of(), f32(1))).is_finite()
	assert !affine3a_from_scale(v3(f32(1), f32(1), neg_inf_of())).is_finite()
}

fn test_affine3_is_finite() {
	check_affine3_is_finite()
}

// --- SIMD-layout Affine3A specifics (tests/affine3.rs:389 `mod affine3a`) --------

// tests/affine3.rs:393
fn test_from_affine3a() {
	assert quat_from_affine3(affine3a_from_rotation_x(deg(180)).to_affine3()).abs_diff_eq(quat_from_rotation_x(deg(180)),
		glam_eps())
}

struct AlignProbeA3A {
	b u8
	a Affine3A
}

// tests/affine3.rs:400
fn test_align() {
	assert sizeof(Affine3A) == 64
	assert __offsetof(AlignProbeA3A, a) == 16
	assert __offsetof(Affine3A, translation) == 48
}

// tests/affine3.rs:406
fn test_affine3_mul_vec3a() {
	mut m := affine3a_from_axis_angle(vec3_z, deg(90))
	mut result3 := m.transform_vector3a(vec3a_y)
	assert vec3a(-1, 0, 0).abs_diff_eq(result3, glam_eps())

	m = affine3a_from_scale_rotation_translation(vec3(0.5, 1.5, 2), quat_from_rotation_x(deg(90)),
		vec3(1, 2, 3))
	result3 = m.transform_vector3a(vec3a_y)
	assert vec3a(0, 0, 1.5).abs_diff_eq(result3, 1.0e-6)

	result3 = m.transform_point3a(vec3a_y)
	assert vec3a(1, 2, 4.5).abs_diff_eq(result3, 1.0e-6)
}

// tests/affine3.rs:425, and `mod daffine3`'s `as_affine3a` half (:447)
fn test_as() {
	assert daffine3_from_cols_array(affine3_matrix1d) == affine3a_from_cols_array(a12(affine3_matrix1d)).as_daffine3()
	assert affine3a_from_cols_array(a12(affine3_matrix1d)) == daffine3_from_cols_array(affine3_matrix1d).as_affine3a()
}

// --- added beyond glam ------------------------------------------------------------

// The constants, the bridges to Affine3 and the generic f32 instance, and the
// wrappers agree with the generic constructors.
fn test_affine3a_constants_and_bridges() {
	s := vec3(2, 3, 4)
	t := vec3(-1, 4, 0.5)
	q := quat_from_axis_angle(vec3(0, 0.6, 0.8), 0.5)
	m := mat3_from_cols(vec3(1, 2, 3), vec3(4, 5, 6), vec3(7, 8, 10))
	a := affine3a_from_scale_rotation_translation(s, q, t)
	assert a.to_affine3() == affine3t_from_scale_rotation_translation[f32](s, q.to_quatt(),
		t)
	assert a.to_affine3().to_affine3a() == a
	assert a.to_affine3().as_affine3a() == a
	assert affine3a_from_scale(s).to_affine3() == affine3t_from_scale[f32](s)
	assert affine3a_from_quat(q).to_affine3() == affine3t_from_quat[f32](q.to_quatt())
	assert affine3a_from_axis_angle(vec3(0, 0.6, 0.8), 0.5).to_affine3() == affine3t_from_axis_angle[f32](vec3(0,
		0.6, 0.8), 0.5)
	assert affine3a_from_rotation_y(0.5).to_affine3() == affine3t_from_rotation_y[f32](0.5)
	assert affine3a_from_rotation_z(0.5).to_affine3() == affine3t_from_rotation_z[f32](0.5)
	assert affine3a_from_translation(t).to_affine3() == affine3t_from_translation[f32](t)
	assert affine3a_from_mat3_translation(m, t).to_affine3() == affine3t_from_mat3_translation[f32](m,
		t)
	assert affine3a_from_rotation_translation(q, t).to_affine3() == affine3t_from_rotation_translation[f32](q.to_quatt(),
		t)
	assert affine3a_from_cols_slice(a12(affine3_matrix1d)[..]) == affine3a_from_cols_array(a12(affine3_matrix1d))
	mm := mat4_from_affine3a(a)
	assert affine3a_from_mat4(mm).abs_diff_eq(a, 1e-6)
	assert mm == mat4_from_affine3(a.to_affine3())
	assert a.mul_mat4(mm) == mm * mm
	assert mm.mul_affine3a(a) == mm * mm
	sc, rot, tr := a.to_scale_rotation_translation()
	assert sc.abs_diff_eq(s, 1e-5) && tr == t && rot.abs_diff_eq(q, 1e-5)
	p := vec3(0.25, -2, 1)
	assert a.transform_point3(p) == a.to_affine3().transform_point3(p)
	assert a.transform_point3a(p.to_vec3a()).to_vec3() == a.transform_point3(p)
	assert a.transform_vector3a(p.to_vec3a()).to_vec3() == a.transform_vector3(p)
	assert a.inverse().to_affine3() == a.to_affine3().inverse()
	assert a.x_axis() == a.matrix3.x_axis && a.w_axis() == a.translation
	assert '${a}' == a.to_affine3().str()
	eye := vec3(1, 2, -5)
	center := vec3(0, 0.5, 0)
	up := vec3(0, 1, 0)
	assert affine3a_look_at_rh(eye, center, up).to_affine3() == affine3t_look_at_rh[f32](eye,
		center, up)
	assert affine3a_look_at_lh(eye, center, up).to_affine3() == affine3t_look_at_lh[f32](eye,
		center, up)
	dir := (center - eye).normalize()
	assert affine3a_look_to_rh(eye, dir, up).to_affine3() == affine3t_look_to_rh[f32](eye,
		dir, up)
	assert affine3a_look_to_lh(eye, dir, up).to_affine3() == affine3t_look_to_lh[f32](eye,
		dir, up)
}
