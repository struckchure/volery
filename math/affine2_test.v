// Ports of glam 0.33.12's tests/affine2.rs for DAffine2 and Affine2T[f32]
// (the generic base of glam's f32 `Affine2`). Each test in glam's
// `impl_affine2_tests` macro is a generic helper here, run for f32 and f64;
// `assert_approx_eq!` without a tolerance is glam's `f32::EPSILON` for both
// types (`glam_eps`).
//
// Not ported: Rust reference forms (`&a * b`, `m *= &a`), `should_panic!` /
// `should_glam_assert!` cases (V tests cannot catch a panic), the `{:?}`
// Debug form, and `assert_eq!(IDENTITY, default())` (a V zero value is the
// zero transform; `affine2t_identity` is glam's `Default`). Arriving with
// later tasks: `test_affine2_from_mat3a`, `test_affine2_mul_mat3a`, the f32
// `Affine2` layout check, and `DAffine2::as_affine2` (the SIMD-layout
// `Affine2` and `Mat3A`: T4c).
//
// V compiles each `_test.v` file on its own, so the small helpers shared with
// the other test files are repeated here.
module math

const affine2_matrix1d = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0]!
const affine2_matrix2d = [[1.0, 2.0]!, [3.0, 4.0]!, [5.0, 6.0]!]!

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

fn approx[T](a T, b T, eps T) bool {
	return s_abs(a - b) <= eps
}

fn v2[T](x T, y T) Vec2T[T] {
	return Vec2T[T]{x, y}
}

fn a6[T](a [6]f64) [6]T {
	return [T(a[0]), T(a[1]), T(a[2]), T(a[3]), T(a[4]), T(a[5])]!
}

fn a3x2[T](a [3][2]f64) [3][2]T {
	return [[T(a[0][0]), T(a[0][1])]!, [T(a[1][0]), T(a[1][1])]!, [T(a[2][0]), T(a[2][1])]!]!
}

fn af2_identity[T]() Affine2T[T] {
	return affine2t_identity[T]()
}

fn af2_zero[T]() Affine2T[T] {
	return Affine2T[T]{}
}

fn af2_nan[T]() Affine2T[T] {
	n := nan_of[T]()
	return affine2t_from_cols[T](v2(n, n), v2(n, n), v2(n, n))
}

// --- impl_affine2_tests (tests/affine2.rs:4) ---------------------------------------

// tests/affine2.rs:9
fn check_affine2_identity[T]() {
	assert af2_identity[T]() == af2_identity[T]() * af2_identity[T]()
}

fn test_affine2_identity() {
	check_affine2_identity[f32]()
	check_affine2_identity[f64]()
	assert daffine2_identity == affine2t_identity[f64]()
}

// tests/affine2.rs:14
fn check_affine2_zero[T]() {
	assert af2_zero[T]().transform_point2(v2(T(1), T(2))) == Vec2T[T]{}
}

fn test_affine2_zero() {
	check_affine2_zero[f32]()
	check_affine2_zero[f64]()
	assert daffine2_zero == af2_zero[f64]()
}

// tests/affine2.rs:21
fn check_affine2_nan[T]() {
	assert af2_nan[T]().is_nan()
	assert !af2_nan[T]().is_finite()
}

fn test_affine2_nan() {
	check_affine2_nan[f32]()
	check_affine2_nan[f64]()
	assert daffine2_nan.is_nan()
	assert !daffine2_nan.is_finite()
}

// tests/affine2.rs:26
fn check_affine2_from_cols[T]() {
	m2d := a3x2[T](affine2_matrix2d)
	m1d := a6[T](affine2_matrix1d)
	mut a := affine2t_from_cols[T](vec2t_from_array2[T](m2d[0]), vec2t_from_array2[T](m2d[1]),
		vec2t_from_array2[T](m2d[2]))
	assert a.to_cols_array_2d() == m2d
	a = affine2t_from_cols_array[T](m1d)
	assert a.to_cols_array() == m1d
	a = affine2t_from_cols_array_2d[T](m2d)
	assert a.to_cols_array_2d() == m2d
}

fn vec2t_from_array2[T](a [2]T) Vec2T[T] {
	return Vec2T[T]{a[0], a[1]}
}

fn test_affine2_from_cols() {
	check_affine2_from_cols[f32]()
	check_affine2_from_cols[f64]()
}

// tests/affine2.rs:41 (glam reads the columns through `Deref`; here the
// accessors read and `matrix2` / `translation` are written)
fn check_affine2_deref[T]() {
	m2d := a3x2[T](affine2_matrix2d)
	a := affine2t_from_cols_array_2d[T](m2d)
	assert a.x_axis().to_array() == m2d[0]
	assert a.y_axis().to_array() == m2d[1]
	assert a.z_axis().to_array() == m2d[2]

	mut b := a
	b.matrix2.x_axis = b.x_axis().mul_scalar(T(0))
	b.matrix2.y_axis = b.y_axis().mul_scalar(T(0))
	b.translation = b.z_axis().mul_scalar(T(0))
	assert b == af2_zero[T]()
}

fn test_affine2_deref() {
	check_affine2_deref[f32]()
	check_affine2_deref[f64]()
}

// tests/affine2.rs:54
fn check_affine2_from_mat2[T]() {
	m2d := a3x2[T](affine2_matrix2d)
	m := mat2t_from_cols_array_2d[T]([m2d[0], m2d[1]]!)
	mut a := affine2t_from_mat2[T](m)
	assert a.matrix2 == m
	assert a.translation == Vec2T[T]{}

	t := vec2t_from_array2[T](m2d[2])
	a = affine2t_from_mat2_translation[T](m, t)
	assert a.to_cols_array_2d() == m2d
}

fn test_affine2_from_mat2() {
	check_affine2_from_mat2[f32]()
	check_affine2_from_mat2[f64]()
}

// tests/affine2.rs:65
fn check_affine2_from_mat3[T]() {
	m := mat3t_from_cols_array_2d[T]([[T(1), T(2), T(0)]!, [T(3), T(4), T(0)]!, [T(5), T(6), T(1)]!]!)
	a := affine2t_from_mat3[T](m)
	assert a.to_cols_array_2d() == a3x2[T](affine2_matrix2d)
	assert m == mat3t_from_affine2[T](a)
}

fn test_affine2_from_mat3() {
	check_affine2_from_mat3[f32]()
	check_affine2_from_mat3[f64]()
	m := dmat3_from_cols_array_2d([[1.0, 2.0, 0.0]!, [3.0, 4.0, 0.0]!, [5.0, 6.0, 1.0]!]!)
	assert dmat3_from_affine2(daffine2_from_mat3(m)) == m
}

// tests/affine2.rs:73
fn check_affine2_translation[T]() {
	translate := affine2t_from_translation[T](v2(T(1), T(2)))
	assert translate.translation == v2(T(1), T(2))
	assert translate.transform_point2(v2(T(2), T(3))) == v2(T(3), T(5))
}

fn test_affine2_translation() {
	check_affine2_translation[f32]()
	check_affine2_translation[f64]()
}

// tests/affine2.rs:82
fn check_affine2_mul[T]() {
	y := v2(T(0), T(1))
	mut m := affine2t_from_angle[T](deg(T(90)))
	mut result3 := m.transform_vector2(y)
	assert v2(T(-1), T(0)).abs_diff_eq(result3, glam_eps[T]())

	m = affine2t_from_angle_translation[T](deg(T(90)), v2(T(1), T(2)))
	result3 = m.transform_vector2(y)
	assert v2(T(-1), T(0)).abs_diff_eq(result3, T(1.0e-6))

	m = affine2t_from_scale_angle_translation[T](v2(T(0.5), T(1.5)), deg(T(90)), v2(T(1),
		T(2)))
	result3 = m.transform_vector2(y)
	assert v2(T(-1.5), T(0)).abs_diff_eq(result3, T(1.0e-6))

	result3 = m.transform_point2(y)
	assert v2(T(-0.5), T(2)).abs_diff_eq(result3, T(1.0e-6))
}

fn test_affine2_mul() {
	check_affine2_mul[f32]()
	check_affine2_mul[f64]()
}

// tests/affine2.rs:103
fn check_from_scale[T]() {
	m := affine2t_from_scale[T](v2(T(2), T(4)))
	assert m.transform_point2(v2(T(1), T(1))).abs_diff_eq(v2(T(2), T(4)), glam_eps[T]())
}

fn test_from_scale() {
	check_from_scale[f32]()
	check_from_scale[f64]()
}

// tests/affine2.rs:111
fn check_affine2_inverse[T]() {
	eps := glam_eps[T]()
	id := af2_identity[T]()
	inv := id.inverse()
	assert id.abs_diff_eq(inv, eps)

	rot := affine2t_from_angle[T](deg(T(90)))
	rot_inv := rot.inverse()
	assert id.abs_diff_eq(rot * rot_inv, eps)
	assert id.abs_diff_eq(rot_inv * rot, eps)

	trans := affine2t_from_translation[T](v2(T(1), T(2)))
	trans_inv := trans.inverse()
	assert id.abs_diff_eq(trans * trans_inv, eps)
	assert id.abs_diff_eq(trans_inv * trans, eps)

	scale := affine2t_from_scale[T](v2(T(4), T(5)))
	scale_inv := scale.inverse()
	assert id.abs_diff_eq(scale * scale_inv, eps)
	assert id.abs_diff_eq(scale_inv * scale, eps)

	mut m := scale * rot * trans
	mut m_inv := m.inverse()
	assert id.abs_diff_eq(m * m_inv, T(1.0e-5))
	assert id.abs_diff_eq(m_inv * m, T(1.0e-5))
	assert m_inv.abs_diff_eq(trans_inv * rot_inv * scale_inv, T(1.0e-6))

	// Make sure we can invert a shear matrix:
	m = affine2t_from_angle[T](T(0.5)) * affine2t_from_scale[T](v2(T(1), T(0.5))) * affine2t_from_angle[T](T(-0.5))
	m_inv = m.inverse()
	assert id.abs_diff_eq(m * m_inv, T(1.0e-5))
	assert id.abs_diff_eq(m_inv * m, T(1.0e-5))
}

fn test_affine2_inverse() {
	check_affine2_inverse[f32]()
	check_affine2_inverse[f64]()
}

// tests/affine2.rs:147
fn check_affine2_decompose[T]() {
	eps := glam_eps[T]()
	// identity
	mut out_scale, mut out_rotation, mut out_translation := af2_identity[T]().to_scale_angle_translation()
	assert v2(T(1), T(1)).abs_diff_eq(out_scale, eps)
	assert out_rotation == T(0)
	assert Vec2T[T]{}.abs_diff_eq(out_translation, eps)

	// no scale
	mut in_scale := v2(T(1), T(1))
	in_translation := v2(T(-2), T(4))
	in_rotation := deg(T(-45))
	mut in_mat := affine2t_from_scale_angle_translation[T](in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_angle_translation()
	assert in_scale.abs_diff_eq(out_scale, T(1e-6))
	assert approx(in_rotation, out_rotation, eps)
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(affine2t_from_scale_angle_translation[T](out_scale, out_rotation,
		out_translation), T(1e-6))

	// positive scale
	in_scale = v2(T(1), T(2))
	in_mat = affine2t_from_scale_angle_translation[T](in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_angle_translation()
	assert in_scale.abs_diff_eq(out_scale, T(1e-6))
	assert approx(in_rotation, out_rotation, eps)
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(affine2t_from_scale_angle_translation[T](out_scale, out_rotation,
		out_translation), T(1e-5))

	// negative scale
	in_scale = v2(T(-4), T(1))
	in_mat = affine2t_from_scale_angle_translation[T](in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_angle_translation()
	assert in_scale.abs_diff_eq(out_scale, T(1e-6))
	assert approx(in_rotation, out_rotation, eps)
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(affine2t_from_scale_angle_translation[T](out_scale, out_rotation,
		out_translation), T(1e-5))

	// negative scale: out_scale and out_rotation differ but give the same matrix
	in_scale = v2(T(4), T(-1))
	in_mat = affine2t_from_scale_angle_translation[T](in_scale, in_rotation, in_translation)
	out_scale, out_rotation, out_translation = in_mat.to_scale_angle_translation()
	assert in_translation.abs_diff_eq(out_translation, eps)
	assert in_mat.abs_diff_eq(affine2t_from_scale_angle_translation[T](out_scale, out_rotation,
		out_translation), T(1e-6))
}

fn test_affine2_decompose() {
	check_affine2_decompose[f32]()
	check_affine2_decompose[f64]()
}

// tests/affine2.rs:224
fn check_affine2_ops[T]() {
	eps := glam_eps[T]()
	id := af2_identity[T]()
	m0 := affine2t_from_cols_array_2d[T](a3x2[T](affine2_matrix2d))
	assert m0.abs_diff_eq(m0 * id, eps)
	assert m0.abs_diff_eq(id * m0, eps)

	mut m1 := m0
	m1 *= id
	assert m1.abs_diff_eq(m0, eps)

	mat3 := mat3t_from_affine2[T](m0)
	assert mat3.abs_diff_eq(id.mul_mat3(mat3), eps)
	assert mat3.abs_diff_eq(mat3.mul_affine2(id), eps)

	mut n := mat3
	n = n.mul_affine2(id)
	assert mat3.abs_diff_eq(n, eps)
}

fn test_affine2_ops() {
	check_affine2_ops[f32]()
	check_affine2_ops[f64]()
}

// tests/affine2.rs:261
fn check_affine2_fmt[T]() {
	a := affine2t_from_cols_array_2d[T](a3x2[T](affine2_matrix2d))
	assert a.str() == '[[1, 2], [3, 4], [5, 6]]'
	assert a.str_prec(1) == '[[1.0, 2.0], [3.0, 4.0], [5.0, 6.0]]'
	assert '${a}' == '[[1, 2], [3, 4], [5, 6]]'
}

fn test_affine2_fmt() {
	check_affine2_fmt[f32]()
	check_affine2_fmt[f64]()
	assert '${daffine2_from_cols_array_2d(affine2_matrix2d)}' == '[[1, 2], [3, 4], [5, 6]]'
}

// tests/affine2.rs:271
fn check_affine2_to_from_slice[T]() {
	m1d := a6[T](affine2_matrix1d)
	m2d := a3x2[T](affine2_matrix2d)
	m := affine2t_from_cols_slice[T](m1d[..])
	assert affine2t_from_cols_array[T](m1d) == m
	assert m.to_cols_array() == m1d
	assert m.to_cols_array_2d() == m2d
	mut out := []T{len: 6}
	m.write_cols_to_slice(mut out)
	assert out == m1d[..]
	assert m == affine2t_from_cols[T](vec2t_from_array2[T](m2d[0]), vec2t_from_array2[T](m2d[1]),
		vec2t_from_array2[T](m2d[2]))
}

fn test_affine2_to_from_slice() {
	check_affine2_to_from_slice[f32]()
	check_affine2_to_from_slice[f64]()
}

// tests/affine2.rs:288
fn check_product[T]() {
	ident := af2_identity[T]()
	assert affine2t_product[T]([ident, ident]) == ident * ident
}

fn test_product() {
	check_product[f32]()
	check_product[f64]()
}

// tests/affine2.rs:293
fn check_affine2_is_finite[T]() {
	assert affine2t_from_scale[T](v2(T(1), T(1))).is_finite()
	assert affine2t_from_scale[T](v2(T(0), T(1))).is_finite()
	assert !affine2t_from_scale[T](v2(T(1), nan_of[T]())).is_finite()
	assert !affine2t_from_scale[T](v2(T(1), neg_inf_of[T]())).is_finite()
}

fn test_affine2_is_finite() {
	check_affine2_is_finite[f32]()
	check_affine2_is_finite[f64]()
}

// --- mod affine2 / mod daffine2 (tests/affine2.rs:302, :368) ----------------------

// tests/affine2.rs:320 (scalar-math layout) and :387
fn test_align() {
	assert sizeof(Affine2T[f32]) == 24
	assert sizeof(DAffine2) == 48
}

// tests/affine2.rs:356
fn test_as() {
	assert daffine2_from_cols_array([1.0, 2, 3, 4, 5, 6]!) == affine2t_from_cols_array[f32]([
		f32(1),
		2,
		3,
		4,
		5,
		6,
	]!).as_daffine2()
}

// --- added beyond glam ------------------------------------------------------------

// The wrappers forward to the generic constructors.
fn test_daffine2_wrappers() {
	s := dvec2(2, 3)
	t := dvec2(-1, 4)
	assert daffine2_from_scale(s) == affine2t_from_scale[f64](s)
	assert daffine2_from_angle(0.5) == affine2t_from_angle[f64](0.5)
	assert daffine2_from_translation(t) == affine2t_from_translation[f64](t)
	assert daffine2_from_scale_angle_translation(s, 0.5, t) == affine2t_from_scale_angle_translation[f64](s,
		0.5, t)
	assert daffine2_from_angle_translation(0.5, t) == affine2t_from_angle_translation[f64](0.5,
		t)
	m := dmat2_from_cols(dvec2(1, 2), dvec2(3, 4))
	assert daffine2_from_mat2(m) == affine2t_from_mat2[f64](m)
	assert daffine2_from_mat2_translation(m, t) == affine2t_from_mat2_translation[f64](m, t)
	assert daffine2_from_cols(dvec2(1, 2), dvec2(3, 4), t) == affine2t_from_cols[f64](dvec2(1,
		2), dvec2(3, 4), t)
	assert daffine2_from_cols_slice([1.0, 2, 3, 4, 5, 6]) == daffine2_from_cols_array([
		1.0,
		2,
		3,
		4,
		5,
		6,
	]!)
}

// A transform applied as a matrix agrees with the affine path, and the
// decomposition round-trips the inputs.
fn test_affine2_matches_mat3() {
	a := daffine2_from_scale_angle_translation(dvec2(2, 0.5), 0.75, dvec2(3, -1))
	m := dmat3_from_affine2(a)
	p := dvec2(0.25, -2)
	assert a.transform_point2(p).abs_diff_eq(m.transform_point2(p), 1e-12)
	assert a.transform_vector2(p).abs_diff_eq(m.transform_vector2(p), 1e-12)
	assert dmat3_from_affine2(a.inverse()).abs_diff_eq(m.inverse(), 1e-12)
	assert a.mul_mat3(m).abs_diff_eq(m * m, 1e-12)
}
