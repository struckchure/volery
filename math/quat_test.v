// Ports of glam 0.33.12's tests/quat.rs for DQuat and QuatT[f32] (the
// scalar base of the SIMD-layout f32 `Quat`; quat_f32_test.v runs them on `Quat`). Each test in glam's
// `impl_quat_tests` macro is a generic helper here, run for f32 and f64.
// `assert_approx_eq!` without a tolerance is glam's `f32::EPSILON` for both
// (`glam_eps`). Not ported: Rust reference forms (`&y0 * x0`, `&a + b`, …),
// `should_panic!` / `should_glam_assert!` cases (V tests cannot catch a
// panic), `{:?}` Debug formatting, `as_ref`. `test_mul_vec3a`,
// `test_from_mat3a`, the `as_quat` half of `test_as` and the f32 `Quat`
// layout run in quat_f32_test.v (T4b); `test_from_affine3a` arrives with
// `Affine3A` (T4c).
//
// V compiles each `_test.v` file on its own, so the small helpers shared with
// the other test files (`glam_eps`, `deg`, …) are repeated here.
module math

import volery.math.libm

fn glam_eps[T]() T {
	return T(f32_epsilon)
}

fn pi_of[T]() T {
	return T(3.14159265358979323846264338327950288)
}

// deg is tests/support.rs's `deg`: Rust's `to_radians` (`x * (π / 180)`,
// with π / 180 in T's precision).
fn deg[T](x T) T {
	return x * (pi_of[T]() / T(180))
}

fn approx1[T](a T, b T, eps T) bool {
	d := a - b
	return (if d < 0 { -d } else { d }) <= eps
}

fn q4[T](x T, y T, z T, w T) QuatT[T] {
	return QuatT[T]{x, y, z, w}
}

fn v2[T](x T, y T) Vec2T[T] {
	return Vec2T[T]{x, y}
}

fn v3[T](x T, y T, z T) Vec3T[T] {
	return Vec3T[T]{x, y, z}
}

fn v4[T](x T, y T, z T, w T) Vec4T[T] {
	return Vec4T[T]{x, y, z, w}
}

fn x3[T]() Vec3T[T] {
	return v3(T(1), T(0), T(0))
}

fn y3[T]() Vec3T[T] {
	return v3(T(0), T(1), T(0))
}

fn z3[T]() Vec3T[T] {
	return v3(T(0), T(0), T(1))
}

fn nan_of[T]() T {
	$if T is f32 {
		return f32_nan
	} $else {
		return f64_nan
	}
}

fn inf_of[T]() T {
	$if T is f32 {
		return f32_infinity
	} $else {
		return f64_infinity
	}
}

// vec3_float_test_vectors is tests/support/macros.rs:233. Built by appending
// (V's generic array-literal bug, spikes/v_capabilities).
fn vec3_float_test_vectors[T]() []Vec3T[T] {
	mut vs := []Vec3T[T]{}
	vs << x3[T]()
	vs << y3[T]()
	vs << z3[T]()
	vs << x3[T]().neg()
	vs << y3[T]().neg()
	vs << z3[T]().neg()
	vs << v3(T(1), T(1e-3), T(0))
	vs << v3(T(1), T(1e-4), T(0))
	vs << v3(T(1), T(1e-5), T(0))
	vs << v3(T(1), T(1e-6), T(0))
	vs << v3(T(1), T(1e-7), T(0))
	vs << v3(T(1), T(1e-14), T(0))
	vs << v3(T(1), T(1e-15), T(0))
	vs << v3(T(1), T(1e-16), T(0))
	vs << v3(T(0.1), T(0.2), T(0.3))
	vs << v3(T(0.2), T(0.3), T(0.4))
	vs << v3(T(4), T(-5), T(6))
	vs << v3(T(-2), T(0.5), T(-1))
	vs << v3(T(0.00038527316), T(0.00038460016), T(-0.99999988079))
	vs << v3(T(-0.00019813581), T(-0.00008946839), T(-0.99999988079))
	return vs
}

// vec2_float_test_vectors is tests/support/macros.rs:262.
fn vec2_float_test_vectors[T]() []Vec2T[T] {
	mut vs := []Vec2T[T]{}
	vs << v2(T(1), T(0))
	vs << v2(T(0), T(1))
	vs << v2(T(-1), T(0))
	vs << v2(T(0), T(-1))
	vs << v2(T(1), T(1e-3))
	vs << v2(T(1), T(1e-4))
	vs << v2(T(1), T(1e-5))
	vs << v2(T(1), T(1e-6))
	vs << v2(T(1), T(1e-7))
	vs << v2(T(1), T(1e-14))
	vs << v2(T(1), T(1e-15))
	vs << v2(T(1), T(1e-16))
	vs << v2(T(0.1), T(0.2))
	vs << v2(T(0.2), T(0.3))
	vs << v2(T(4), T(-5))
	vs << v2(T(-2), T(0.5))
	vs << v2(T(0.00038527316), T(0.00038460016))
	vs << v2(T(-0.00019813581), T(-0.00008946839))
	return vs
}

// --- impl_quat_tests (tests/quat.rs:6) ---------------------------------------------

// tests/quat.rs:8
fn check_const[T]() {
	q0 := quatt_from_xyzw[T](T(1), T(2), T(3), T(4))
	q1 := quatt_from_array[T]([T(1), T(2), T(3), T(4)]!)
	assert q0.to_array() == [T(1), T(2), T(3), T(4)]!
	assert q1.to_array() == [T(1), T(2), T(3), T(4)]!
}

fn test_const() {
	check_const[f32]()
	check_const[f64]()
	// glam's `dquat(…)` free function
	assert dquat(1, 2, 3, 4) == dquat_from_xyzw(1, 2, 3, 4)
}

// tests/quat.rs:15
fn check_nan[T]() {
	n := nan_of[T]()
	q := q4(n, n, n, n)
	assert q.is_nan()
	assert !q.is_finite()
}

fn test_nan() {
	check_nan[f32]()
	check_nan[f64]()
	assert dquat_nan.is_nan()
	assert !dquat_nan.is_finite()
}

// tests/quat.rs:20
fn check_new[T]() {
	ytheta := deg(T(45))
	q0 := quatt_from_rotation_y[T](ytheta)
	v1 := v4(T(0), s_sin(ytheta * T(0.5)), T(0), s_cos(ytheta * T(0.5)))
	assert q0 == quatt_from_vec4[T](v1)
	q1 := quatt_from_vec4[T](v1)
	assert v1 == q1.to_vec4()
	assert q0 == quatt_from_xyzw[T](v1.x, v1.y, v1.z, v1.w)
	a1 := q1.to_array()
	assert [v1.x, v1.y, v1.z, v1.w]! == a1
	assert q1 == quatt_from_array[T](a1)
	assert a1 == q0.to_array()
}

fn test_new() {
	check_new[f32]()
	check_new[f64]()
}

// tests/quat.rs:39
fn check_funcs[T]() {
	eps := glam_eps[T]()
	q0 := quatt_from_euler[T](.yxz, deg(T(45)), deg(T(180)), deg(T(90)))
	assert q0.is_normalized()
	assert approx1(q0.length_squared(), T(1), eps)
	assert approx1(q0.length(), T(1), eps)
	assert approx1(q0.length_recip(), T(1), eps)
	assert q0.abs_diff_eq(q0.normalize(), eps)
	assert approx1(q0.dot(q0), T(1), eps)

	q1 := quatt_from_vec4[T](q0.to_vec4().mul_scalar(T(2)))
	assert !q1.is_normalized()
	assert approx1(q1.length_squared(), T(4), T(1.0e-6))
	assert approx1(q1.length(), T(2), eps)
	assert approx1(q1.length_recip(), T(0.5), eps)
	assert q0.abs_diff_eq(q1.normalize(), eps)
	assert approx1(q0.dot(q1), T(2), T(1.0e-6))
}

fn test_funcs() {
	check_funcs[f32]()
	check_funcs[f64]()
}

// tests/quat.rs:61
fn check_rotation[T]() {
	eps := glam_eps[T]()
	zero := deg(T(0))
	yaw := deg(T(30))
	pitch := deg(T(60))
	roll := deg(T(90))
	y0 := quatt_from_rotation_y[T](yaw)
	assert y0.is_normalized()
	mut axis, mut angle := y0.to_axis_angle()
	assert axis.abs_diff_eq(y3[T](), T(1.0e-6))
	assert approx1(angle, yaw, eps)
	y1 := quatt_from_euler[T](.yxz, yaw, zero, zero)
	assert y0.abs_diff_eq(y1, eps)
	y2 := quatt_from_axis_angle[T](y3[T](), yaw)
	assert y0.abs_diff_eq(y2, eps)
	y3_ := quatt_from_mat3[T](mat3t_from_rotation_y[T](yaw))
	assert y0.abs_diff_eq(y3_, eps)
	y4 := quatt_from_mat3[T](mat3t_from_quat[T](y0))
	assert y0.abs_diff_eq(y4, eps)
	m0 := mat3t_from_quat[T](y0)
	y5 := quatt_from_rotation_axes[T](m0.x_axis, m0.y_axis, m0.z_axis)
	assert y0.abs_diff_eq(y5, eps)

	x0 := quatt_from_rotation_x[T](pitch)
	assert x0.is_normalized()
	axis, angle = x0.to_axis_angle()
	assert axis.abs_diff_eq(x3[T](), eps)
	assert approx1(angle, pitch, T(1e-6))
	x1 := quatt_from_euler[T](.yxz, zero, pitch, zero)
	assert x0.abs_diff_eq(x1, eps)
	x2 := quatt_from_axis_angle[T](x3[T](), pitch)
	assert x0.abs_diff_eq(x2, eps)
	x3_ := quatt_from_mat4[T](mat4t_from_rotation_x[T](deg(T(180))))
	assert x3_.is_normalized()
	assert quatt_from_rotation_x[T](deg(T(180))).abs_diff_eq(x3_, eps)

	z0 := quatt_from_rotation_z[T](roll)
	assert z0.is_normalized()
	axis, angle = z0.to_axis_angle()
	assert axis.abs_diff_eq(z3[T](), eps)
	assert approx1(angle, roll, eps)
	z1 := quatt_from_euler[T](.yxz, zero, zero, roll)
	assert z0.abs_diff_eq(z1, eps)
	z2 := quatt_from_axis_angle[T](z3[T](), roll)
	assert z0.abs_diff_eq(z2, eps)
	z3_ := quatt_from_mat4[T](mat4t_from_rotation_z[T](roll))
	assert z0.abs_diff_eq(z3_, eps)

	yx0 := y0 * x0
	assert yx0.is_normalized()
	yx1 := quatt_from_euler[T](.yxz, yaw, pitch, zero)
	assert yx0.abs_diff_eq(yx1, eps)

	yxz0 := y0 * x0 * z0
	assert yxz0.is_normalized()
	yxz1 := quatt_from_euler[T](.yxz, yaw, pitch, roll)
	assert yxz0.abs_diff_eq(yxz1, eps)

	// the conjugate of z0 removes its rotation from yxz0
	mut yx2 := yxz0 * z0.conjugate()
	assert yx0.abs_diff_eq(yx2, eps)
	assert (yxz0 * yxz0.conjugate()).is_near_identity()

	// inverse does the same
	yx2 = yxz0 * z0.inverse()
	assert yx0.abs_diff_eq(yx2, eps)
	assert (yxz0 * yxz0.inverse()).is_near_identity()

	yxz2 := quatt_from_mat4[T](mat4t_from_quat[T](yxz0))
	assert yxz0.abs_diff_eq(yxz2, eps)

	// near the identity: the x axis and no rotation
	axis, angle = quatt_identity[T]().to_axis_angle()
	assert axis == x3[T]()
	assert angle == T(0)

	mut xx := quatt_from_rotation_x[T](pitch)
	xx *= xx
	assert xx.abs_diff_eq(quatt_from_rotation_x[T](pitch * T(2)), eps)
}

fn test_rotation() {
	check_rotation[f32]()
	check_rotation[f64]()
}

// tests/quat.rs:165
fn check_from_scaled_axis[T]() {
	assert quatt_from_scaled_axis[T](Vec3T[T]{}) == quatt_identity[T]()
	assert quatt_from_scaled_axis[T](y3[T]().mul_scalar(T(1e-10))) == quatt_from_axis_angle[T](y3[T](),
		T(1e-10))
	assert quatt_from_scaled_axis[T](x3[T]().mul_scalar(T(1))) == quatt_from_axis_angle[T](x3[T](),
		T(1))
	assert quatt_from_scaled_axis[T](z3[T]().mul_scalar(T(2))) == quatt_from_axis_angle[T](z3[T](),
		T(2))
	assert quatt_from_scaled_axis[T](Vec3T[T]{}).to_scaled_axis() == Vec3T[T]{}
	for v in vec3_float_test_vectors[T]() {
		if v.length() < pi_of[T]() {
			assert (quatt_from_scaled_axis[T](v).to_scaled_axis() - v).length() < T(1e-6)
		}
	}
}

fn test_from_scaled_axis() {
	check_from_scaled_axis[f32]()
	check_from_scaled_axis[f64]()
}

// tests/quat.rs:193
fn check_mul_vec3[T]() {
	eps := glam_eps[T]()
	x, y, z := x3[T](), y3[T](), z3[T]()
	qrz := quatt_from_rotation_z[T](deg(T(90)))
	assert y.abs_diff_eq(qrz.mul_vec3(x), eps)
	assert y.abs_diff_eq(qrz.neg().mul_vec3(x), eps)
	assert x.neg().abs_diff_eq(qrz.mul_vec3(y), eps)
	assert x.neg().abs_diff_eq(qrz.neg().mul_vec3(y), eps)

	// vec3 * mat3 is the same
	mrz := mat3t_from_quat[T](qrz)
	assert y.abs_diff_eq(mrz.mul_vec3(x), eps)
	assert x.neg().abs_diff_eq(mrz.mul_vec3(y), eps)

	qrx := quatt_from_rotation_x[T](deg(T(90)))
	assert x.abs_diff_eq(qrx.mul_vec3(x), eps)
	assert x.abs_diff_eq(qrx.neg().mul_vec3(x), eps)
	assert z.abs_diff_eq(qrx.mul_vec3(y), eps)
	assert z.abs_diff_eq(qrx.neg().mul_vec3(y), eps)

	mrx := mat3t_from_quat[T](qrx)
	assert x.abs_diff_eq(mrx.mul_vec3(x), eps)
	assert z.abs_diff_eq(mrx.mul_vec3(y), eps)

	qrxz := qrz * qrx
	assert y.abs_diff_eq(qrxz.mul_vec3(x), eps)
	assert z.abs_diff_eq(qrxz.mul_vec3(y), eps)

	mrxz := mrz * mrx
	assert y.abs_diff_eq(mrxz.mul_vec3(x), eps)
	assert z.abs_diff_eq(mrxz.mul_vec3(y), eps)

	qrzx := qrx * qrz
	assert z.abs_diff_eq(qrzx.mul_vec3(x), eps)
	assert x.neg().abs_diff_eq(qrzx.mul_vec3(y), eps)

	mrzx := qrx * qrz
	assert z.abs_diff_eq(mrzx.mul_vec3(x), eps)
	assert x.neg().abs_diff_eq(mrzx.mul_vec3(y), eps)
}

fn test_mul_vec3() {
	check_mul_vec3[f32]()
	check_mul_vec3[f64]()
}

// tests/quat.rs:261
fn check_angle_between[T]() {
	tau := T(2) * pi_of[T]()
	// `10.0 * $t::EPSILON as f32`
	eps := T(f32(10) * f32(s_epsilon[T]()))
	q1 := quatt_from_euler[T](.yxz, T(0), T(0), T(0))
	q2 := quatt_from_euler[T](.yxz, tau * T(0.25), T(0), T(0))
	q3 := quatt_from_euler[T](.yxz, tau * T(0.5), T(0), T(0))
	q4_ := quatt_from_euler[T](.yxz, T(0), T(0), tau * T(0.25))
	q5 := quatt_from_axis_angle[T](v3(T(1), T(2), T(3)).normalize(), tau * T(0.3718))
	q6 := quatt_from_axis_angle[T](v3(T(-1), T(5), T(3)).normalize(), tau * T(0.94))
	assert approx1(q1.angle_between(q2), tau * T(0.25), eps)
	assert approx1(q1.angle_between(q3), tau * T(0.5), eps)
	assert approx1(q3.angle_between(q3), T(0), eps)
	assert approx1(q3.angle_between(q3.neg()), T(0), eps)
	assert approx1((q4_ * q2 * q2).angle_between(q4_ * q2), tau * T(0.25), eps)
	assert approx1(q1.angle_between(q5), tau * T(0.3718), eps)
	assert approx1((q5 * q2 * q1).angle_between(q5 * q2 * q5), tau * T(0.3718), eps)
	assert approx1((q3 * q3).angle_between(q1), T(0), eps)
	assert approx1((q3 * q3 * q3).angle_between(q3), T(0), eps)
	assert approx1((q3 * q3 * q3 * q3).angle_between(q1), T(0), eps)
	assert approx1(q1.angle_between(q6), tau - tau * T(0.94), eps)
	assert approx1((q5 * q1).angle_between(q5 * q6), tau - tau * T(0.94), eps)
	assert approx1((q1 * q5).angle_between(q6 * q5), tau - tau * T(0.94), eps)
}

fn test_angle_between() {
	check_angle_between[f32]()
	check_angle_between[f64]()
}

// tests/quat.rs:292
fn check_lerp[T]() {
	eps := glam_eps[T]()
	q0 := quatt_from_rotation_y[T](deg(T(0)))
	assert q0.abs_diff_eq(q0.slerp(q0, T(0)), eps)
	assert q0.abs_diff_eq(q0.slerp(q0, T(1)), eps)
	q1 := quatt_from_rotation_y[T](deg(T(90)))
	assert q0.abs_diff_eq(q0.lerp(q1, T(0)), eps)
	assert q1.abs_diff_eq(q0.lerp(q1, T(1)), eps)
	assert quatt_from_rotation_y[T](deg(T(45))).abs_diff_eq(q0.lerp(q1, T(0.5)), eps)
}

fn test_lerp() {
	check_lerp[f32]()
	check_lerp[f64]()
}

// tests/quat.rs:306
fn check_slerp[T]() {
	eps := glam_eps[T]()
	q0 := quatt_from_rotation_y[T](deg(T(0)))
	assert q0.abs_diff_eq(q0.slerp(q0, T(0)), eps)
	assert q0.abs_diff_eq(q0.slerp(q0, T(1)), eps)
	q1 := quatt_from_rotation_y[T](deg(T(90)))
	assert q0.abs_diff_eq(q0.slerp(q1, T(0)), T(1.0e-3))
	assert q1.abs_diff_eq(q0.slerp(q1, T(1)), T(1.0e-3))
	assert quatt_from_rotation_y[T](deg(T(45))).abs_diff_eq(q0.slerp(q1, T(0.5)), T(1.0e-3))
}

fn test_slerp() {
	check_slerp[f32]()
	check_slerp[f64]()
}

// tests/quat.rs:320
fn check_slerp_constant_speed[T]() {
	step := T(0.01)
	mut s := T(0)
	for s <= T(1) {
		q0 := quatt_from_rotation_y[T](deg(T(0)))
		q1 := quatt_from_rotation_y[T](deg(T(90)))
		result := q0.slerp(q1, s)
		assert quatt_from_rotation_y[T](deg(s * T(90))).abs_diff_eq(result, T(1.0e-3))
		assert result.is_normalized()
		s += step
	}
}

fn test_slerp_constant_speed() {
	check_slerp_constant_speed[f32]()
	check_slerp_constant_speed[f64]()
}

// tests/quat.rs:333 test_slerp_tau, :341 test_slerp_negative_tau, :349
// test_slerp_pi, :357 test_slerp_negative_pi
fn check_slerp_tau_pi[T]() {
	tau := T(2) * pi_of[T]()
	for angle in [tau, -tau, pi_of[T](), -pi_of[T]()] {
		s := quatt_identity[T]().slerp(quatt_from_rotation_x[T](angle), T(1))
		assert s.is_finite()
		assert s.is_normalized()
	}
}

fn test_slerp_tau() {
	check_slerp_tau_pi[f32]()
	check_slerp_tau_pi[f64]()
}

// tests/quat.rs:365
fn check_slerp_long[T]() {
	eps := glam_eps[T]()
	q0 := quatt_from_rotation_y[T](deg(T(0)))
	assert q0.abs_diff_eq(q0.slerp_long(q0, T(0)), eps)
	assert q0.abs_diff_eq(q0.slerp_long(q0, T(1)), eps)

	// when dot > 0, slerp_long matches slerp (same path)
	q1 := quatt_from_rotation_y[T](deg(T(90)))
	assert q0.slerp(q1, T(0.5)).abs_diff_eq(q0.slerp_long(q1, T(0.5)), T(1.0e-3))
	assert quatt_from_rotation_y[T](deg(T(45))).abs_diff_eq(q0.slerp_long(q1, T(0.5)),
		T(1.0e-3))

	// when dot < 0, slerp_long takes the longer arc
	q2 := quatt_from_rotation_y[T](deg(T(200)))
	mid_slerp := q0.slerp(q2, T(0.5))
	mid_long := q0.slerp_long(q2, T(0.5))
	assert quatt_from_rotation_y[T](deg(T(100))).abs_diff_eq(mid_long, T(1.0e-3))
	assert q0.angle_between(mid_long) > q0.angle_between(mid_slerp)

	// edge cases
	tau := T(2) * pi_of[T]()
	for angle in [tau, -tau, pi_of[T](), -pi_of[T]()] {
		s := q0.slerp_long(quatt_from_rotation_x[T](angle), T(1))
		assert s.is_finite()
		assert s.is_normalized()
	}
}

fn test_slerp_long() {
	check_slerp_long[f32]()
	check_slerp_long[f64]()
}

// tests/quat.rs:410
fn check_slerp_long_constant_speed[T]() {
	step := T(0.01)
	mut s := T(0)
	for s <= T(1) {
		q0 := quatt_from_rotation_y[T](deg(T(0)))
		q1 := quatt_from_rotation_y[T](deg(T(90)))
		result := q0.slerp_long(q1, s)
		assert quatt_from_rotation_y[T](deg(s * T(90))).abs_diff_eq(result, T(1.0e-3))
		assert result.is_normalized()
		s += step
	}
}

fn test_slerp_long_constant_speed() {
	check_slerp_long_constant_speed[f32]()
	check_slerp_long_constant_speed[f64]()
}

// tests/quat.rs:423
fn check_slerp_extrapolate[T]() {
	q0 := quatt_from_rotation_y[T](deg(T(0)))
	q1 := quatt_from_rotation_y[T](deg(T(90)))
	mut result := q0.slerp(q1, T(-0.5))
	assert quatt_from_rotation_y[T](deg(T(-45))).abs_diff_eq(result, T(1.0e-3))
	assert result.is_normalized()
	result = q0.slerp(q1, T(1.5))
	assert quatt_from_rotation_y[T](deg(T(135))).abs_diff_eq(result, T(1.0e-3))
	assert result.is_normalized()
}

fn test_slerp_extrapolate() {
	check_slerp_extrapolate[f32]()
	check_slerp_extrapolate[f64]()
}

// tests/quat.rs:434
fn check_slerp_near_parallel[T]() {
	q0 := quatt_from_rotation_y[T](deg(T(0)))
	angle := T(0.5)
	q1 := quatt_from_rotation_y[T](deg(angle))
	mid := q0.slerp(q1, T(0.5))
	assert quatt_from_rotation_y[T](deg(angle * T(0.5))).abs_diff_eq(mid, T(1.0e-6))
	assert mid.is_normalized()
}

fn test_slerp_near_parallel() {
	check_slerp_near_parallel[f32]()
	check_slerp_near_parallel[f64]()
}

// tests/quat.rs:443
fn check_slerp_long_near_antipodal[T]() {
	q0 := quatt_identity[T]()
	q1 := quatt_from_rotation_y[T](deg(T(354.8)))
	mid := q0.slerp_long(q1, T(0.5))
	assert mid.is_finite()
	assert mid.is_normalized()
	short := q0.slerp(q1, T(0.5))
	assert q0.angle_between(mid) > q0.angle_between(short)
}

fn test_slerp_long_near_antipodal() {
	check_slerp_long_near_antipodal[f32]()
	check_slerp_long_near_antipodal[f64]()
}

// tests/quat.rs:453
fn check_rotate_towards[T]() {
	frac_pi_2 := pi_of[T]() / T(2)
	frac_pi_4 := pi_of[T]() / T(4)
	eps := T(f32(10) * f32(s_epsilon[T]()))

	// q0 is π/2 and -π/2 radians away from q1 and q2
	mut q0 := quatt_from_euler[T](.yxz, T(0), T(0), T(0))
	mut q1 := quatt_from_euler[T](.yxz, frac_pi_2, T(0), T(0))
	q2 := quatt_from_euler[T](.yxz, -frac_pi_2, T(0), T(0))

	// positive delta
	assert q0.abs_diff_eq(q0.rotate_towards(q1, T(0)), eps)
	assert quatt_from_euler[T](.yxz, frac_pi_4, T(0), T(0)).abs_diff_eq(q0.rotate_towards(q1,
		frac_pi_4), eps)
	assert q1.abs_diff_eq(q0.rotate_towards(q1, frac_pi_2), eps)
	assert q1.abs_diff_eq(q0.rotate_towards(q1, frac_pi_2 * T(1.5)), eps)

	// negative delta
	assert quatt_from_euler[T](.yxz, -frac_pi_4, T(0), T(0)).abs_diff_eq(q0.rotate_towards(q1,
		-frac_pi_4), eps)
	assert q2.abs_diff_eq(q0.rotate_towards(q1, -frac_pi_2), eps)
	assert q2.abs_diff_eq(q0.rotate_towards(q1, -frac_pi_2 * T(1.5)), eps)

	// small angles
	q0 = quatt_from_euler[T](.yxz, T(0), T(0), T(0))
	q1 = quatt_from_euler[T](.yxz, T(1e-4), T(0), T(0))
	assert q1 == q0.rotate_towards(q1, frac_pi_2)
}

fn test_rotate_towards() {
	check_rotate_towards[f32]()
	check_rotate_towards[f64]()
}

// tests/quat.rs:494
fn check_fmt[T]() {
	a := quatt_identity[T]()
	assert a.str() == '[0, 0, 0, 1]'
	assert a.str_prec(2) == '[0.00, 0.00, 0.00, 1.00]'
}

fn test_fmt() {
	check_fmt[f32]()
	check_fmt[f64]()
	assert '${dquat_identity}' == '[0, 0, 0, 1]'
}

// tests/quat.rs:508
fn check_identity[T]() {
	identity := quatt_identity[T]()
	assert identity.is_near_identity()
	assert identity.is_normalized()
	assert identity == quatt_from_xyzw[T](T(0), T(0), T(0), T(1))
	assert identity == identity * identity
	q := quatt_from_euler[T](.yxz, deg(T(10)), deg(T(-10)), deg(T(45)))
	assert q == q * identity
	assert q == identity * q
	assert identity == identity.neg().neg()
}

fn test_identity() {
	check_identity[f32]()
	check_identity[f64]()
	// glam's `Default` is the identity; a V zero value is the zero quaternion.
	assert dquat_identity == quatt_identity[f64]()
}

// tests/quat.rs:521
fn check_slice[T]() {
	a := quatt_from_euler[T](.yxz, deg(T(30)), deg(T(60)), deg(T(90))).to_array()
	b := quatt_from_slice[T](a[..])
	c := b.to_array()
	assert a == c
	mut d := []T{len: 4}
	b.write_to_slice(mut d)
	assert a[..] == d
}

fn test_slice() {
	check_slice[f32]()
	check_slice[f64]()
}

// tests/quat.rs:535
fn check_elements[T]() {
	x, y, z, w := T(1), T(2), T(3), T(4)
	a := quatt_from_xyzw[T](x, y, z, w)
	assert a.x == x
	assert a.y == y
	assert a.z == z
	assert a.w == w
	assert v3(T(1), T(2), T(3)) == a.xyz()
}

fn test_elements() {
	check_elements[f32]()
	check_elements[f64]()
}

// tests/quat.rs:550 test_addition, :764 test_add_assign
fn check_addition[T]() {
	a := q4(T(1), T(2), T(3), T(4))
	b := q4(T(5), T(6), T(7), T(-9))
	result := q4(T(6), T(8), T(10), T(-5))
	assert a + b == result
	mut c := a
	c += b
	assert c == result

	q := q4(T(1), T(2), T(3), T(4))
	p := q4(T(5), T(6), T(7), T(8))
	mut pq := p
	pq += q
	assert p + q == pq
}

fn test_addition() {
	check_addition[f32]()
	check_addition[f64]()
}

// tests/quat.rs:568 test_subtraction, :780 test_sub_assign
fn check_subtraction[T]() {
	a := q4(T(6), T(8), T(10), T(-5))
	b := q4(T(5), T(6), T(7), T(-9))
	result := q4(T(1), T(2), T(3), T(4))
	assert a - b == result
	mut c := a
	c -= b
	assert c == result

	q := q4(T(1), T(2), T(3), T(4))
	p := q4(T(5), T(6), T(7), T(8))
	mut pq := p
	pq -= q
	assert p - q == pq
}

fn test_subtraction() {
	check_subtraction[f32]()
	check_subtraction[f64]()
}

// tests/quat.rs:586 test_scalar_multiplication, :603 test_scalar_division
fn check_scalar_ops[T]() {
	a := q4(T(1), T(2), T(3), T(4))
	assert a.mul_scalar(T(2)) == q4(T(2), T(4), T(6), T(8))
	b := q4(T(2), T(4), T(6), T(8))
	assert b.div_scalar(T(2)) == q4(T(1), T(2), T(3), T(4))
}

fn test_scalar_ops() {
	check_scalar_ops[f32]()
	check_scalar_ops[f64]()
}

// tests/quat.rs:620 test_sum, :626 test_product
fn check_sum_product[T]() {
	two := q4(T(2), T(2), T(2), T(2))
	mut qs := []QuatT[T]{}
	qs << two
	qs << two
	assert quatt_sum(qs) == two + two
	n := two.normalize()
	mut ns := []QuatT[T]{}
	ns << n
	ns << n
	assert quatt_product(ns) == n * n
}

fn test_sum_product() {
	check_sum_product[f32]()
	check_sum_product[f64]()
}

// tests/quat.rs:632
fn check_is_finite[T]() {
	assert q4(T(0), T(0), T(0), T(0)).is_finite()
	assert q4(T(-1e-10), T(1), T(1e10), T(42)).is_finite()
	assert !q4(inf_of[T](), T(0), T(0), T(0)).is_finite()
	assert !q4(T(0), nan_of[T](), T(0), T(0)).is_finite()
	assert !q4(T(0), T(0), -inf_of[T](), T(0)).is_finite()
	assert !q4(T(0), T(0), T(0), nan_of[T]()).is_finite()
}

fn test_is_finite() {
	check_is_finite[f32]()
	check_is_finite[f64]()
}

// tests/quat.rs:641
fn check_rotation_arc[T]() {
	eps := T(2) * s_sqrt(s_epsilon[T]())
	for f in vec3_float_test_vectors[T]() {
		from := f.normalize()
		mut q := quatt_from_rotation_arc[T](from, from)
		assert q.is_near_identity(), 'from: ${from}, q: ${q}'
		q = quatt_from_rotation_arc_colinear[T](from, from)
		assert q.is_near_identity(), 'from: ${from}, q: ${q}'
		mut to := from.neg()
		q = quatt_from_rotation_arc[T](from, to)
		assert q.is_normalized()
		assert (q.mul_vec3(from) - to).length() < eps
		q = quatt_from_rotation_arc_colinear[T](from, to)
		assert q.is_near_identity(), 'from: ${from}, q: ${q}'

		for t in vec3_float_test_vectors[T]() {
			to = t.normalize()
			q = quatt_from_rotation_arc[T](from, to)
			assert q.is_normalized()
			assert (q.mul_vec3(from) - to).length() < eps
			q = quatt_from_rotation_arc_colinear[T](from, to)
			assert q.is_normalized()
			transformed := q.mul_vec3(from)
			assert (transformed - to).length() < eps || (transformed.neg() - to).length() < eps
		}
	}

	for f in vec2_float_test_vectors[T]() {
		from := f.normalize()
		mut q := quatt_from_rotation_arc_2d[T](from, from)
		assert q.is_near_identity(), 'from: ${from}, q: ${q}'
		mut to := from.neg()
		q = quatt_from_rotation_arc_2d[T](from, to)
		assert q.is_normalized()
		assert (q.mul_vec3(from.extend(T(0))) - to.extend(T(0))).length() < eps
		for t in vec2_float_test_vectors[T]() {
			to = t.normalize()
			q = quatt_from_rotation_arc_2d[T](from, to)
			assert q.is_normalized()
			assert (q.mul_vec3(from.extend(T(0))) - to.extend(T(0))).length() < eps
		}
	}
}

fn test_rotation_arc() {
	check_rotation_arc[f32]()
	check_rotation_arc[f64]()
}

// tests/quat.rs:719
fn check_to_array[T]() {
	assert q4(T(1), T(2), T(3), T(4)).to_array() == [T(1), T(2), T(3), T(4)]!
}

fn test_to_array() {
	check_to_array[f32]()
	check_to_array[f64]()
}

// tests/quat.rs:723
fn check_to_axis_angle[T]() {
	eps := glam_eps[T]()
	{
		q := q4(T(5.28124762e-08), T(-5.12559303e-03), T(8.29266140e-08), T(9.99986828e-01))
		assert q.is_normalized()
		axis, angle := q.to_axis_angle()
		assert axis.is_normalized()
		q2 := quatt_from_axis_angle[T](axis, angle)
		assert s_abs(q.dot(q2) - T(1)) < T(1e-6)
	}
	{
		q := quatt_identity[T]()
		axis, angle := q.to_axis_angle()
		assert axis.is_normalized()
		q2 := quatt_from_axis_angle[T](axis, angle)
		assert s_abs(q.dot(q2) - T(1)) < T(1e-6)
	}
	{
		q := q4(T(0), T(1), T(0), T(0))
		assert q.is_normalized()
		axis, angle := q.to_axis_angle()
		assert axis.is_normalized()
		q2 := quatt_from_axis_angle[T](axis, angle)
		assert s_abs(q.dot(q2) - T(1)) < T(1e-6)
	}
	{
		axis := z3[T]()
		angle := pi_of[T]() * T(0.25)
		q := quatt_from_axis_angle[T](axis, angle)
		assert q.is_normalized()
		axis2, angle2 := q.to_axis_angle()
		assert axis.is_normalized()
		assert axis.abs_diff_eq(axis2, eps)
		assert approx1(angle, angle2, eps)
	}
}

fn test_to_axis_angle() {
	check_to_axis_angle[f32]()
	check_to_axis_angle[f64]()
}

// --- mod quat / mod dquat (tests/quat.rs:798, :949) -----------------------------

// tests/quat.rs:803 (f32 `Quat`: the SIMD layout is pinned in quat_f32_test.v) and :954
fn test_align() {
	assert sizeof(QuatT[f32]) == 16
	assert sizeof(DQuat) == 32
}

// tests/quat.rs:892
fn test_quat_deref_mut() {
	mut q := quatt_from_rotation_y[f32](deg(f32(30)))
	q.x = 42
	assert q.x == 42
}

// tests/quat.rs:913 (the `as_dquat` half; `as_quat`, to the SIMD-layout
// `Quat`, is tested in quat_f32_test.v)
fn test_as() {
	assert dquat_from_euler(.yxz, 1, 2, 3).abs_diff_eq(quatt_from_euler[f32](.yxz, 1, 2,
		3).as_dquat(), f32_epsilon)
}

// tests/quat.rs:925 (f32) and :960 (f64)
fn test_is_near_identity_threshold() {
	{
		threshold_w := f32(0.999_999)
		inside_w := libm.f32_from_bits(libm.f32_to_bits(threshold_w) + 1)
		threshold := quatt_from_xyzw[f32](s_sqrt(f32(1) - threshold_w * threshold_w), 0,
			0, threshold_w)
		inside := quatt_from_xyzw[f32](s_sqrt(f32(1) - inside_w * inside_w), 0, 0, inside_w)
		assert threshold.is_normalized()
		assert inside.is_normalized()
		assert !threshold.is_near_identity()
		assert inside.is_near_identity()
		assert !threshold.neg().is_near_identity()
		assert inside.neg().is_near_identity()
		n := f32_nan
		assert !quatt_from_xyzw[f32](n, n, n, n).is_near_identity()
	}
	{
		threshold_w := 0.999_999_999_999_99
		inside_w := libm.f64_from_bits(libm.f64_to_bits(threshold_w) + 1)
		threshold := dquat(s_sqrt(1.0 - threshold_w * threshold_w), 0, 0, threshold_w)
		inside := dquat(s_sqrt(1.0 - inside_w * inside_w), 0, 0, inside_w)
		assert threshold.is_normalized()
		assert inside.is_normalized()
		assert !threshold.is_near_identity()
		assert inside.is_near_identity()
		assert !threshold.neg().is_near_identity()
		assert inside.neg().is_near_identity()
		assert !dquat_nan.is_near_identity()
	}
}

// --- added beyond glam ---------------------------------------------------------

// The DQuat wrappers forward to the generic constructors.
fn test_dquat_constructors() {
	axis := dvec3(1, 2, 3).normalize()
	assert dquat_from_axis_angle(axis, 0.5) == quatt_from_axis_angle[f64](axis, 0.5)
	assert dquat_from_scaled_axis(dvec3(0.1, 0.2, 0.3)) == quatt_from_scaled_axis[f64](dvec3(0.1,
		0.2, 0.3))
	assert dquat_from_rotation_x(0.5) == quatt_from_rotation_x[f64](0.5)
	assert dquat_from_rotation_y(0.5) == quatt_from_rotation_y[f64](0.5)
	assert dquat_from_rotation_z(0.5) == quatt_from_rotation_z[f64](0.5)
	assert dquat_from_array([1.0, 2, 3, 4]!) == dquat(1, 2, 3, 4)
	assert dquat_from_vec4(dvec4(1, 2, 3, 4)) == dquat(1, 2, 3, 4)
	assert dquat_from_slice([1.0, 2, 3, 4, 5]) == dquat(1, 2, 3, 4)
	m := dmat3_from_rotation_y(0.5)
	assert dquat_from_mat3(m) == quatt_from_mat3[f64](m)
	assert dquat_from_rotation_axes(m.x_axis, m.y_axis, m.z_axis) == quatt_from_mat3[f64](m)
	assert dquat_from_mat4(dmat4_from_rotation_y(0.5)) == quatt_from_mat4[f64](dmat4_from_rotation_y(0.5))
	assert dquat_from_rotation_arc(dvec3_x, dvec3_y) == quatt_from_rotation_arc[f64](dvec3_x,
		dvec3_y)
	assert dquat_from_rotation_arc_colinear(dvec3_x, dvec3_y.neg()) == quatt_from_rotation_arc_colinear[f64](dvec3_x,
		dvec3_y.neg())
	assert dquat_from_rotation_arc_2d(dvec2_x, dvec2_y) == quatt_from_rotation_arc_2d[f64](dvec2_x,
		dvec2_y)
	assert dquat_look_to_rh(dvec3_neg_z, dvec3_y) == quatt_look_to_rh[f64](dvec3_neg_z,
		dvec3_y)
	assert dquat_look_to_lh(dvec3_z, dvec3_y) == quatt_look_to_lh[f64](dvec3_z, dvec3_y)
	assert dquat_look_at_rh(dvec3_zero, dvec3_neg_z, dvec3_y) == quatt_look_at_rh[f64](dvec3_zero,
		dvec3_neg_z, dvec3_y)
	assert dquat_look_at_lh(dvec3_zero, dvec3_z, dvec3_y) == quatt_look_at_lh[f64](dvec3_zero,
		dvec3_z, dvec3_y)
	// glam's `look_to_rh` with -z forward and +y up is the identity rotation
	assert dquat_look_to_rh(dvec3_neg_z, dvec3_y).abs_diff_eq(dquat_identity, 1e-15)
}
