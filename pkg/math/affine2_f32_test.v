// Ports of glam 0.33.12's tests/affine2.rs for the SIMD-layout f32 Affine2:
// `mod affine2` (:302: test_align, test_affine2_from_mat3a,
// test_affine2_mul_mat3a, test_as and `impl_affine2_tests!(f32, Affine2,
// Vec2, Mat2, Mat3)`), plus `mod daffine2`'s `DAffine2::as_affine2` half of
// test_as (:396). The macro's helpers are affine2_test.v's generic
// `check_*[T]` rewritten for Affine2 by script (Affine2T[T] -> Affine2,
// Mat2T[T] -> Mat2, T -> f32; README, T4c), with the same values and line
// citations. Not ported: as for affine2_test.v.
//
// V compiles each `_test.v` file on its own, so the helpers are repeated.
module math

const affine2_matrix1d = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]!
const affine2_matrix2d = [[1.0, 2.0]!, [3.0, 4.0]!, [5.0, 6.0]!]!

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

fn approx(a f32, b f32, eps f32) bool {
	return s_abs(a - b) <= eps
}

fn v2(x f32, y f32) Vec2 {
	return Vec2{x, y}
}

fn a6(a [6]f64) [6]f32 {
	return [f32(a[0]), f32(a[1]), f32(a[2]), f32(a[3]), f32(a[4]), f32(a[5])]!
}

fn a3x2(a [3][2]f64) [3][2]f32 {
	return [[f32(a[0][0]), f32(a[0][1])]!, [f32(a[1][0]), f32(a[1][1])]!,
		[f32(a[2][0]), f32(a[2][1])]!]!
}

fn af2_identity() Affine2 {
	return affine2_identity
}

fn af2_zero() Affine2 {
	return Affine2{}
}

fn af2_nan() Affine2 {
	n := nan_of()
	return affine2_from_cols(v2(n, n), v2(n, n), v2(n, n))
}

// --- impl_affine2_tests (tests/affine2.rs:4) ---------------------------------------

// tests/affine2.rs:9
fn check_affine2_identity() {
	assert af2_identity() == af2_identity() * af2_identity()
}

fn test_affine2_identity() {
	check_affine2_identity()
	assert affine2_identity == affine2_from_t(affine2t_identity[f32]())
}

// tests/affine2.rs:14
fn check_affine2_zero() {
	assert af2_zero().transform_point2(v2(f32(1), f32(2))) == Vec2{}
}

fn test_affine2_zero() {
	check_affine2_zero()
}

// tests/affine2.rs:21
fn check_affine2_nan() {
	assert af2_nan().is_nan()
	assert !af2_nan().is_finite()
}

fn test_affine2_nan() {
	check_affine2_nan()
}

// tests/affine2.rs:26
fn check_affine2_from_cols() {
	m2d := a3x2(affine2_matrix2d)
	m1d := a6(affine2_matrix1d)
	mut a := affine2_from_cols(vec2t_from_array2(m2d[0]), vec2t_from_array2(m2d[1]),
		vec2t_from_array2(m2d[2]))
	assert a.to_cols_array_2d() == m2d
	a = affine2_from_cols_array(m1d)
	assert a.to_cols_array() == m1d
	a = affine2_from_cols_array_2d(m2d)
	assert a.to_cols_array_2d() == m2d
}

fn vec2t_from_array2(a [2]f32) Vec2 {
	return Vec2{a[0], a[1]}
}

fn test_affine2_from_cols() {
	check_affine2_from_cols()
}

// tests/affine2.rs:41 (glam reads the columns through `Deref`; here the
// accessors read and `matrix2` / `translation` are written)
fn check_affine2_deref() {
	m2d := a3x2(affine2_matrix2d)
	a := affine2_from_cols_array_2d(m2d)
	assert a.x_axis().to_array() == m2d[0]
	assert a.y_axis().to_array() == m2d[1]
	assert a.z_axis().to_array() == m2d[2]

	mut b := a
	b.matrix2.x_axis = b.x_axis().mul_scalar(f32(0))
	b.matrix2.y_axis = b.y_axis().mul_scalar(f32(0))
	b.translation = b.z_axis().mul_scalar(f32(0))
	assert b == af2_zero()
}

fn test_affine2_deref() {
	check_affine2_deref()
}

// tests/affine2.rs:54
fn check_affine2_from_mat2() {
	m2d := a3x2(affine2_matrix2d)
	m := mat2_from_cols_array_2d([m2d[0], m2d[1]]!)
	mut a := affine2_from_mat2(m)
	assert a.matrix2 == m
	assert a.translation == Vec2{}

	t := vec2t_from_array2(m2d[2])
	a = affine2_from_mat2_translation(m, t)
	assert a.to_cols_array_2d() == m2d
}

fn test_affine2_from_mat2() {
	check_affine2_from_mat2()
}

// tests/affine2.rs:65
fn check_affine2_from_mat3() {
	m := mat3_from_cols_array_2d([[f32(1), f32(2), f32(0)]!, [f32(3), f32(4), f32(0)]!,
		[f32(5), f32(6), f32(1)]!]!)
	a := affine2_from_mat3(m)
	assert a.to_cols_array_2d() == a3x2(affine2_matrix2d)
	assert m == mat3_from_affine2(a)
}

fn test_affine2_from_mat3() {
	check_affine2_from_mat3()
	m := mat3_from_cols_array_2d([[f32(1), 2, 0]!, [f32(3), 4, 0]!, [f32(5), 6, 1]!]!)
	assert mat3_from_affine2(affine2_from_mat3(m)) == m
}

// tests/affine2.rs:73
fn check_affine2_translation() {
	translate := affine2_from_translation(v2(f32(1), f32(2)))
	assert translate.translation == v2(f32(1), f32(2))
	assert translate.transform_point2(v2(f32(2), f32(3))) == v2(f32(3), f32(5))
}

fn test_affine2_translation() {
	check_affine2_translation()
}

// tests/affine2.rs:82
fn check_affine2_mul() {
	y := v2(f32(0), f32(1))
	mut m := affine2_from_angle(deg(f32(90)))
	mut result3 := m.transform_vector2(y)
	assert v2(f32(-1), f32(0)).abs_diff_eq(result3, glam_eps())

	m = affine2_from_angle_translation(deg(f32(90)), v2(f32(1), f32(2)))
	result3 = m.transform_vector2(y)
	assert v2(f32(-1), f32(0)).abs_diff_eq(result3, f32(1.0e-6))

	m = affine2_from_scale_angle_translation(v2(f32(0.5), f32(1.5)), deg(f32(90)), v2(f32(1),
		f32(2)))
	result3 = m.transform_vector2(y)
	assert v2(f32(-1.5), f32(0)).abs_diff_eq(result3, f32(1.0e-6))

	result3 = m.transform_point2(y)
	assert v2(f32(-0.5), f32(2)).abs_diff_eq(result3, f32(1.0e-6))
}

fn test_affine2_mul() {
	check_affine2_mul()
}

// tests/affine2.rs:103
fn check_from_scale() {
	m := affine2_from_scale(v2(f32(2), f32(4)))
	assert m.transform_point2(v2(f32(1), f32(1))).abs_diff_eq(v2(f32(2), f32(4)), glam_eps())
}

fn test_from_scale() {
	check_from_scale()
}

// tests/affine2.rs:111
fn check_affine2_inverse() {
	eps := glam_eps()
	id := af2_identity()
	inv := id.inverse()
	assert id.abs_diff_eq(inv, eps)

	rot := affine2_from_angle(deg(f32(90)))
	rot_inv := rot.inverse()
	assert id.abs_diff_eq(rot * rot_inv, eps)
	assert id.abs_diff_eq(rot_inv * rot, eps)

	trans := affine2_from_translation(v2(f32(1), f32(2)))
	trans_inv := trans.inverse()
	assert id.abs_diff_eq(trans * trans_inv, eps)
	assert id.abs_diff_eq(trans_inv * trans, eps)

	scale := affine2_from_scale(v2(f32(4), f32(5)))
	scale_inv := scale.inverse()
	assert id.abs_diff_eq(scale * scale_inv, eps)
	assert id.abs_diff_eq(scale_inv * scale, eps)

	mut m := scale * rot * trans
	mut m_inv := m.inverse()
	assert id.abs_diff_eq(m * m_inv, f32(1.0e-5))
	assert id.abs_diff_eq(m_inv * m, f32(1.0e-5))
	assert m_inv.abs_diff_eq(trans_inv * rot_inv * scale_inv, f32(1.0e-6))

	// Make sure we can invert a shear matrix:
	m = affine2_from_angle(f32(0.5)) * affine2_from_scale(v2(f32(1), f32(0.5))) * affine2_from_angle(f32(-0.5))
	m_inv = m.inverse()
	assert id.abs_diff_eq(m * m_inv, f32(1.0e-5))
	assert id.abs_diff_eq(m_inv * m, f32(1.0e-5))
}

fn test_affine2_inverse() {
	check_affine2_inverse()
}

// tests/affine2.rs:147
fn check_affine2_decompose() {
	eps := glam_eps()
	// identity
	mut out_scale, mut out_rotation, mut out_translation := af2_identity().to_scale_angle_translation()
	assert v2(f32(1), f32(1)).abs_diff_eq(out_scale, eps)
	assert out_rotation == f32(0)
	assert Vec2{}.abs_diff_eq(out_translation, eps)

	// no scale
	mut in_scale := v2(f32(1), f32(1))
	in_translation := v2(f32(-2), f32(4))
	in_rotation := deg(f32(-45))
	mut in_mat := affine2_from_scale_angle_translation(in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_angle_translation()
	assert in_scale.abs_diff_eq(out_scale, f32(1e-6))
	assert approx(in_rotation, out_rotation, eps)
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(affine2_from_scale_angle_translation(out_scale, out_rotation,
		out_translation), f32(1e-6))

	// positive scale
	in_scale = v2(f32(1), f32(2))
	in_mat = affine2_from_scale_angle_translation(in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_angle_translation()
	assert in_scale.abs_diff_eq(out_scale, f32(1e-6))
	assert approx(in_rotation, out_rotation, eps)
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(affine2_from_scale_angle_translation(out_scale, out_rotation,
		out_translation), f32(1e-5))

	// negative scale
	in_scale = v2(f32(-4), f32(1))
	in_mat = affine2_from_scale_angle_translation(in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_angle_translation()
	assert in_scale.abs_diff_eq(out_scale, f32(1e-6))
	assert approx(in_rotation, out_rotation, eps)
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(affine2_from_scale_angle_translation(out_scale, out_rotation,
		out_translation), f32(1e-5))

	// negative scale: out_scale and out_rotation differ but give the same matrix
	in_scale = v2(f32(4), f32(-1))
	in_mat = affine2_from_scale_angle_translation(in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_angle_translation()
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(affine2_from_scale_angle_translation(out_scale, out_rotation,
		out_translation), f32(1e-6))
}

fn test_affine2_decompose() {
	check_affine2_decompose()
}

// tests/affine2.rs:224
fn check_affine2_ops() {
	eps := glam_eps()
	id := af2_identity()
	m0 := affine2_from_cols_array_2d(a3x2(affine2_matrix2d))
	assert m0.abs_diff_eq(m0 * id, eps)
	assert m0.abs_diff_eq(id * m0, eps)

	mut m1 := m0
	m1 *= id
	assert m1.abs_diff_eq(m0, eps)

	mat3 := mat3_from_affine2(m0)
	assert mat3.abs_diff_eq(id.mul_mat3(mat3), eps)
	assert mat3.abs_diff_eq(mat3.mul_affine2(id.to_affine2t()), eps)

	mut n := mat3
	n = n.mul_affine2(id.to_affine2t())
	assert mat3.abs_diff_eq(n, eps)
}

fn test_affine2_ops() {
	check_affine2_ops()
}

// tests/affine2.rs:261
fn check_affine2_fmt() {
	a := affine2_from_cols_array_2d(a3x2(affine2_matrix2d))
	assert a.str() == '[[1, 2], [3, 4], [5, 6]]'
	assert a.str_prec(1) == '[[1.0, 2.0], [3.0, 4.0], [5.0, 6.0]]'
	assert '${a}' == '[[1, 2], [3, 4], [5, 6]]'
}

fn test_affine2_fmt() {
	check_affine2_fmt()
}

// tests/affine2.rs:271
fn check_affine2_to_from_slice() {
	m1d := a6(affine2_matrix1d)
	m2d := a3x2(affine2_matrix2d)
	m := affine2_from_cols_slice(m1d[..])
	assert affine2_from_cols_array(m1d) == m
	assert m.to_cols_array() == m1d
	assert m.to_cols_array_2d() == m2d
	mut out := []f32{len: 6}
	m.write_cols_to_slice(mut out)
	assert out == m1d[..]
	assert m == affine2_from_cols(vec2t_from_array2(m2d[0]), vec2t_from_array2(m2d[1]),
		vec2t_from_array2(m2d[2]))
}

fn test_affine2_to_from_slice() {
	check_affine2_to_from_slice()
}

// tests/affine2.rs:288
fn check_product() {
	ident := af2_identity()
	assert affine2_product([ident, ident]) == ident * ident
}

fn test_product() {
	check_product()
}

// tests/affine2.rs:293
fn check_affine2_is_finite() {
	assert affine2_from_scale(v2(f32(1), f32(1))).is_finite()
	assert affine2_from_scale(v2(f32(0), f32(1))).is_finite()
	assert !affine2_from_scale(v2(f32(1), nan_of())).is_finite()
	assert !affine2_from_scale(v2(f32(1), neg_inf_of())).is_finite()
}

fn test_affine2_is_finite() {
	check_affine2_is_finite()
}

// --- SIMD-layout Affine2 specifics (tests/affine2.rs:302 `mod affine2`) ----------

struct AlignProbeA2 {
	b u8
	a Affine2
}

// tests/affine2.rs:320 (glam's SIMD builds: 32 bytes, 16-byte aligned)
fn test_align() {
	assert sizeof(Affine2) == 32
	assert __offsetof(AlignProbeA2, a) == 16
	assert __offsetof(Affine2, translation) == 16
}

// tests/affine2.rs:334
fn test_affine2_from_mat3a() {
	m := mat3a_from_cols_array_2d([[f32(1), 2, 0]!, [f32(3), 4, 0]!, [f32(5), 6, 1]!]!)
	a := affine2_from_mat3a(m)
	assert a.to_cols_array_2d() == a3x2(affine2_matrix2d)
	assert m == mat3a_from_affine2(a)
}

// tests/affine2.rs:343
fn test_affine2_mul_mat3a() {
	eps := glam_eps()
	a := affine2_from_cols_array_2d(a3x2(affine2_matrix2d))
	mat3a := mat3a_from_affine2(a)
	assert mat3a.abs_diff_eq(affine2_identity.mul_mat3a(mat3a), eps)
	assert mat3a.abs_diff_eq(mat3a.mul_affine2(affine2_identity), eps)

	mut n := mat3a
	n = n.mul_affine2(affine2_identity)
	assert mat3a.abs_diff_eq(n, eps)
}

// tests/affine2.rs:356, and `mod daffine2`'s `as_affine2` half (:396)
fn test_as() {
	assert daffine2_from_cols_array([1.0, 2, 3, 4, 5, 6]!) == affine2_from_cols_array([
		f32(1),
		2,
		3,
		4,
		5,
		6,
	]!).as_daffine2()
	assert affine2_from_cols_array([f32(1), 2, 3, 4, 5, 6]!) == daffine2_from_cols_array([
		1.0,
		2,
		3,
		4,
		5,
		6,
	]!).as_affine2()
}

// --- added beyond glam ------------------------------------------------------------

// The constants, the bridges to the generic f32 instance, and the wrappers
// agree with the generic constructors.
fn test_affine2_constants_and_bridges() {
	assert affine2_identity.to_affine2t() == affine2t_identity[f32]()
	assert Affine2{} == affine2_zero
	assert affine2_nan.is_nan()
	a := affine2_from_scale_angle_translation(v2(2, 3), 0.5, v2(-1, 4))
	assert a.to_affine2t() == affine2t_from_scale_angle_translation[f32](v2(2, 3), 0.5,
		v2(-1, 4))
	assert a.to_affine2t().as_affine2() == a
	assert affine2_from_angle(0.5).to_affine2t() == affine2t_from_angle[f32](0.5)
	assert affine2_from_angle_translation(0.5, v2(1, 2)).to_affine2t() == affine2t_from_angle_translation[f32](0.5,
		v2(1, 2))
	assert affine2_from_translation(v2(1, 2)).to_affine2t() == affine2t_from_translation[f32](v2(1,
		2))
	assert affine2_from_scale(v2(2, 4)).to_affine2t() == affine2t_from_scale[f32](v2(2, 4))
	m := mat2_from_cols(v2(1, 2), v2(3, 4))
	assert affine2_from_mat2(m).to_affine2t() == affine2t_from_mat2[f32](m.to_mat2t())
	assert affine2_from_mat2_translation(m, v2(5, 6)) == affine2_from_cols_array_2d(a3x2(affine2_matrix2d))
	assert affine2_from_cols_slice([f32(1), 2, 3, 4, 5, 6]) == affine2_from_cols_array(a6(affine2_matrix1d))
	// Mat3 * Affine2 goes through the generic instance.
	m3 := mat3_from_affine2(a)
	assert m3.mul_affine2(a.to_affine2t()) == m3 * m3
	assert a.mul_mat3(m3) == m3 * m3
	assert '${a}' == a.to_affine2t().str()
	// The transform agrees with its Mat3A form.
	p := v2(0.25, -2)
	assert a.transform_point2(p).abs_diff_eq(mat3a_from_affine2(a).transform_point2(p), 1e-6)
}
