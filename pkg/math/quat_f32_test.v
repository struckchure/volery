// Ports of glam 0.33.12's tests/quat.rs for the SIMD-layout f32 Quat: `mod
// quat` (:798: test_align, test_mul_vec3a, test_quat_deref_mut,
// test_from_mat3a, test_as, test_is_near_identity_threshold and
// `impl_quat_tests!(f32, quat, Mat3, Mat4, Quat, Vec2, Vec3, Vec4)`), and
// test_from_affine3a (T4c). The
// macro's helpers are quat_test.v's generic `check_*[T]` rewritten for Quat by
// script (QuatT[T] -> Quat, Mat4T[T] -> Mat4, Vec4T[T] -> Vec4, T -> f32;
// README, T4b), with the same values and line citations. Not ported: as for
// quat_test.v, and test_from_affine3a's `should_glam_assert!` half.
//
// V compiles each `_test.v` file on its own, so the helpers are repeated.
module math

import volery.pkg.math.libm

fn glam_eps() f32 {
	return f32(f32_epsilon)
}

fn pi_of() f32 {
	return f32(3.14159265358979323846264338327950288)
}

// deg is tests/support.rs's `deg`: Rust's `to_radians` (`x * (π / 180)`,
// with π / 180 in f32's precision).
fn deg(x f32) f32 {
	return x * (pi_of() / f32(180))
}

fn approx1(a f32, b f32, eps f32) bool {
	d := a - b
	return (if d < 0 { -d } else { d }) <= eps
}

fn q4(x f32, y f32, z f32, w f32) Quat {
	return Quat{x, y, z, w}
}

fn v2(x f32, y f32) Vec2 {
	return Vec2{x, y}
}

fn v3(x f32, y f32, z f32) Vec3 {
	return Vec3{x, y, z}
}

fn v4(x f32, y f32, z f32, w f32) Vec4 {
	return Vec4{x, y, z, w}
}

fn x3() Vec3 {
	return v3(f32(1), f32(0), f32(0))
}

fn y3() Vec3 {
	return v3(f32(0), f32(1), f32(0))
}

fn z3() Vec3 {
	return v3(f32(0), f32(0), f32(1))
}

fn nan_of() f32 {
	return f32_nan
}

fn inf_of() f32 {
	return f32_infinity
}

// vec3_float_test_vectors is tests/support/macros.rs:233. Built by appending
// (V's generic array-literal bug, spikes/v_capabilities).
fn vec3_float_test_vectors() []Vec3 {
	mut vs := []Vec3{}
	vs << x3()
	vs << y3()
	vs << z3()
	vs << x3().neg()
	vs << y3().neg()
	vs << z3().neg()
	vs << v3(f32(1), f32(1e-3), f32(0))
	vs << v3(f32(1), f32(1e-4), f32(0))
	vs << v3(f32(1), f32(1e-5), f32(0))
	vs << v3(f32(1), f32(1e-6), f32(0))
	vs << v3(f32(1), f32(1e-7), f32(0))
	vs << v3(f32(1), f32(1e-14), f32(0))
	vs << v3(f32(1), f32(1e-15), f32(0))
	vs << v3(f32(1), f32(1e-16), f32(0))
	vs << v3(f32(0.1), f32(0.2), f32(0.3))
	vs << v3(f32(0.2), f32(0.3), f32(0.4))
	vs << v3(f32(4), f32(-5), f32(6))
	vs << v3(f32(-2), f32(0.5), f32(-1))
	vs << v3(f32(0.00038527316), f32(0.00038460016), f32(-0.99999988079))
	vs << v3(f32(-0.00019813581), f32(-0.00008946839), f32(-0.99999988079))
	return vs
}

// vec2_float_test_vectors is tests/support/macros.rs:262.
fn vec2_float_test_vectors() []Vec2 {
	mut vs := []Vec2{}
	vs << v2(f32(1), f32(0))
	vs << v2(f32(0), f32(1))
	vs << v2(f32(-1), f32(0))
	vs << v2(f32(0), f32(-1))
	vs << v2(f32(1), f32(1e-3))
	vs << v2(f32(1), f32(1e-4))
	vs << v2(f32(1), f32(1e-5))
	vs << v2(f32(1), f32(1e-6))
	vs << v2(f32(1), f32(1e-7))
	vs << v2(f32(1), f32(1e-14))
	vs << v2(f32(1), f32(1e-15))
	vs << v2(f32(1), f32(1e-16))
	vs << v2(f32(0.1), f32(0.2))
	vs << v2(f32(0.2), f32(0.3))
	vs << v2(f32(4), f32(-5))
	vs << v2(f32(-2), f32(0.5))
	vs << v2(f32(0.00038527316), f32(0.00038460016))
	vs << v2(f32(-0.00019813581), f32(-0.00008946839))
	return vs
}

// tests/quat.rs:8
fn check_const() {
	q0 := quat_from_xyzw(f32(1), f32(2), f32(3), f32(4))
	q1 := quat_from_array([f32(1), f32(2), f32(3), f32(4)]!)
	assert q0.to_array() == [f32(1), f32(2), f32(3), f32(4)]!
	assert q1.to_array() == [f32(1), f32(2), f32(3), f32(4)]!
}

fn test_const() {
	check_const()
}

// tests/quat.rs:15
fn check_nan() {
	n := nan_of()
	q := q4(n, n, n, n)
	assert q.is_nan()
	assert !q.is_finite()
}

fn test_nan() {
	check_nan()
}

// tests/quat.rs:20
fn check_new() {
	ytheta := deg(f32(45))
	q0 := quat_from_rotation_y(ytheta)
	v1 := v4(f32(0), s_sin(ytheta * f32(0.5)), f32(0), s_cos(ytheta * f32(0.5)))
	assert q0 == quat_from_vec4(v1)
	q1 := quat_from_vec4(v1)
	assert v1 == q1.to_vec4()
	assert q0 == quat_from_xyzw(v1.x, v1.y, v1.z, v1.w)
	a1 := q1.to_array()
	assert [v1.x, v1.y, v1.z, v1.w]! == a1
	assert q1 == quat_from_array(a1)
	assert a1 == q0.to_array()
}

fn test_new() {
	check_new()
}

// tests/quat.rs:39
fn check_funcs() {
	eps := glam_eps()
	q0 := quat_from_euler(.yxz, deg(f32(45)), deg(f32(180)), deg(f32(90)))
	assert q0.is_normalized()
	assert approx1(q0.length_squared(), f32(1), eps)
	assert approx1(q0.length(), f32(1), eps)
	assert approx1(q0.length_recip(), f32(1), eps)
	assert q0.abs_diff_eq(q0.normalize(), eps)
	assert approx1(q0.dot(q0), f32(1), eps)

	q1 := quat_from_vec4(q0.to_vec4().mul_scalar(f32(2)))
	assert !q1.is_normalized()
	assert approx1(q1.length_squared(), f32(4), f32(1.0e-6))
	assert approx1(q1.length(), f32(2), eps)
	assert approx1(q1.length_recip(), f32(0.5), eps)
	assert q0.abs_diff_eq(q1.normalize(), eps)
	assert approx1(q0.dot(q1), f32(2), f32(1.0e-6))
}

fn test_funcs() {
	check_funcs()
}

// tests/quat.rs:61
fn check_rotation() {
	eps := glam_eps()
	zero := deg(f32(0))
	yaw := deg(f32(30))
	pitch := deg(f32(60))
	roll := deg(f32(90))
	y0 := quat_from_rotation_y(yaw)
	assert y0.is_normalized()
	mut axis, mut angle := y0.to_axis_angle()
	assert axis.abs_diff_eq(y3(), f32(1.0e-6))
	assert approx1(angle, yaw, eps)
	y1 := quat_from_euler(.yxz, yaw, zero, zero)
	assert y0.abs_diff_eq(y1, eps)
	y2 := quat_from_axis_angle(y3(), yaw)
	assert y0.abs_diff_eq(y2, eps)
	y3_ := quat_from_mat3(mat3_from_rotation_y(yaw))
	assert y0.abs_diff_eq(y3_, eps)
	y4 := quat_from_mat3(mat3_from_quat(y0))
	assert y0.abs_diff_eq(y4, eps)
	m0 := mat3_from_quat(y0)
	y5 := quat_from_rotation_axes(m0.x_axis, m0.y_axis, m0.z_axis)
	assert y0.abs_diff_eq(y5, eps)

	x0 := quat_from_rotation_x(pitch)
	assert x0.is_normalized()
	axis, angle = x0.to_axis_angle()
	assert axis.abs_diff_eq(x3(), eps)
	assert approx1(angle, pitch, f32(1e-6))
	x1 := quat_from_euler(.yxz, zero, pitch, zero)
	assert x0.abs_diff_eq(x1, eps)
	x2 := quat_from_axis_angle(x3(), pitch)
	assert x0.abs_diff_eq(x2, eps)
	x3_ := quat_from_mat4(mat4_from_rotation_x(deg(f32(180))))
	assert x3_.is_normalized()
	assert quat_from_rotation_x(deg(f32(180))).abs_diff_eq(x3_, eps)

	z0 := quat_from_rotation_z(roll)
	assert z0.is_normalized()
	axis, angle = z0.to_axis_angle()
	assert axis.abs_diff_eq(z3(), eps)
	assert approx1(angle, roll, eps)
	z1 := quat_from_euler(.yxz, zero, zero, roll)
	assert z0.abs_diff_eq(z1, eps)
	z2 := quat_from_axis_angle(z3(), roll)
	assert z0.abs_diff_eq(z2, eps)
	z3_ := quat_from_mat4(mat4_from_rotation_z(roll))
	assert z0.abs_diff_eq(z3_, eps)

	yx0 := y0 * x0
	assert yx0.is_normalized()
	yx1 := quat_from_euler(.yxz, yaw, pitch, zero)
	assert yx0.abs_diff_eq(yx1, eps)

	yxz0 := y0 * x0 * z0
	assert yxz0.is_normalized()
	yxz1 := quat_from_euler(.yxz, yaw, pitch, roll)
	assert yxz0.abs_diff_eq(yxz1, eps)

	// the conjugate of z0 removes its rotation from yxz0
	mut yx2 := yxz0 * z0.conjugate()
	assert yx0.abs_diff_eq(yx2, eps)
	assert (yxz0 * yxz0.conjugate()).is_near_identity()

	// inverse does the same
	yx2 = yxz0 * z0.inverse()
	assert yx0.abs_diff_eq(yx2, eps)
	assert (yxz0 * yxz0.inverse()).is_near_identity()

	yxz2 := quat_from_mat4(mat4_from_quat(yxz0))
	assert yxz0.abs_diff_eq(yxz2, eps)

	// near the identity: the x axis and no rotation
	axis, angle = quat_identity.to_axis_angle()
	assert axis == x3()
	assert angle == f32(0)

	mut xx := quat_from_rotation_x(pitch)
	xx *= xx
	assert xx.abs_diff_eq(quat_from_rotation_x(pitch * f32(2)), eps)
}

fn test_rotation() {
	check_rotation()
}

// tests/quat.rs:165
fn check_from_scaled_axis() {
	assert quat_from_scaled_axis(Vec3{}) == quat_identity
	assert quat_from_scaled_axis(y3().mul_scalar(f32(1e-10))) == quat_from_axis_angle(y3(),
		f32(1e-10))
	assert quat_from_scaled_axis(x3().mul_scalar(f32(1))) == quat_from_axis_angle(x3(),
		f32(1))
	assert quat_from_scaled_axis(z3().mul_scalar(f32(2))) == quat_from_axis_angle(z3(),
		f32(2))
	assert quat_from_scaled_axis(Vec3{}).to_scaled_axis() == Vec3{}
	for v in vec3_float_test_vectors() {
		if v.length() < pi_of() {
			assert (quat_from_scaled_axis(v).to_scaled_axis() - v).length() < f32(1e-6)
		}
	}
}

fn test_from_scaled_axis() {
	check_from_scaled_axis()
}

// tests/quat.rs:193
fn check_mul_vec3() {
	eps := glam_eps()
	x, y, z := x3(), y3(), z3()
	qrz := quat_from_rotation_z(deg(f32(90)))
	assert y.abs_diff_eq(qrz.mul_vec3(x), eps)
	assert y.abs_diff_eq(qrz.neg().mul_vec3(x), eps)
	assert x.neg().abs_diff_eq(qrz.mul_vec3(y), eps)
	assert x.neg().abs_diff_eq(qrz.neg().mul_vec3(y), eps)

	// vec3 * mat3 is the same
	mrz := mat3_from_quat(qrz)
	assert y.abs_diff_eq(mrz.mul_vec3(x), eps)
	assert x.neg().abs_diff_eq(mrz.mul_vec3(y), eps)

	qrx := quat_from_rotation_x(deg(f32(90)))
	assert x.abs_diff_eq(qrx.mul_vec3(x), eps)
	assert x.abs_diff_eq(qrx.neg().mul_vec3(x), eps)
	assert z.abs_diff_eq(qrx.mul_vec3(y), eps)
	assert z.abs_diff_eq(qrx.neg().mul_vec3(y), eps)

	mrx := mat3_from_quat(qrx)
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
	check_mul_vec3()
}

// tests/quat.rs:261
fn check_angle_between() {
	tau := f32(2) * pi_of()
	// `10.0 * $t::EPSILON as f32`
	eps := f32(f32(10) * f32(s_epsilon[f32]()))
	q1 := quat_from_euler(.yxz, f32(0), f32(0), f32(0))
	q2 := quat_from_euler(.yxz, tau * f32(0.25), f32(0), f32(0))
	q3 := quat_from_euler(.yxz, tau * f32(0.5), f32(0), f32(0))
	q4_ := quat_from_euler(.yxz, f32(0), f32(0), tau * f32(0.25))
	q5 := quat_from_axis_angle(v3(f32(1), f32(2), f32(3)).normalize(), tau * f32(0.3718))
	q6 := quat_from_axis_angle(v3(f32(-1), f32(5), f32(3)).normalize(), tau * f32(0.94))
	assert approx1(q1.angle_between(q2), tau * f32(0.25), eps)
	assert approx1(q1.angle_between(q3), tau * f32(0.5), eps)
	assert approx1(q3.angle_between(q3), f32(0), eps)
	assert approx1(q3.angle_between(q3.neg()), f32(0), eps)
	assert approx1((q4_ * q2 * q2).angle_between(q4_ * q2), tau * f32(0.25), eps)
	assert approx1(q1.angle_between(q5), tau * f32(0.3718), eps)
	assert approx1((q5 * q2 * q1).angle_between(q5 * q2 * q5), tau * f32(0.3718), eps)
	assert approx1((q3 * q3).angle_between(q1), f32(0), eps)
	assert approx1((q3 * q3 * q3).angle_between(q3), f32(0), eps)
	assert approx1((q3 * q3 * q3 * q3).angle_between(q1), f32(0), eps)
	assert approx1(q1.angle_between(q6), tau - tau * f32(0.94), eps)
	assert approx1((q5 * q1).angle_between(q5 * q6), tau - tau * f32(0.94), eps)
	assert approx1((q1 * q5).angle_between(q6 * q5), tau - tau * f32(0.94), eps)
}

fn test_angle_between() {
	check_angle_between()
}

// tests/quat.rs:292
fn check_lerp() {
	eps := glam_eps()
	q0 := quat_from_rotation_y(deg(f32(0)))
	assert q0.abs_diff_eq(q0.slerp(q0, f32(0)), eps)
	assert q0.abs_diff_eq(q0.slerp(q0, f32(1)), eps)
	q1 := quat_from_rotation_y(deg(f32(90)))
	assert q0.abs_diff_eq(q0.lerp(q1, f32(0)), eps)
	assert q1.abs_diff_eq(q0.lerp(q1, f32(1)), eps)
	assert quat_from_rotation_y(deg(f32(45))).abs_diff_eq(q0.lerp(q1, f32(0.5)), eps)
}

fn test_lerp() {
	check_lerp()
}

// tests/quat.rs:306
fn check_slerp() {
	eps := glam_eps()
	q0 := quat_from_rotation_y(deg(f32(0)))
	assert q0.abs_diff_eq(q0.slerp(q0, f32(0)), eps)
	assert q0.abs_diff_eq(q0.slerp(q0, f32(1)), eps)
	q1 := quat_from_rotation_y(deg(f32(90)))
	assert q0.abs_diff_eq(q0.slerp(q1, f32(0)), f32(1.0e-3))
	assert q1.abs_diff_eq(q0.slerp(q1, f32(1)), f32(1.0e-3))
	assert quat_from_rotation_y(deg(f32(45))).abs_diff_eq(q0.slerp(q1, f32(0.5)), f32(1.0e-3))
}

fn test_slerp() {
	check_slerp()
}

// tests/quat.rs:320
fn check_slerp_constant_speed() {
	step := f32(0.01)
	mut s := f32(0)
	for s <= f32(1) {
		q0 := quat_from_rotation_y(deg(f32(0)))
		q1 := quat_from_rotation_y(deg(f32(90)))
		result := q0.slerp(q1, s)
		assert quat_from_rotation_y(deg(s * f32(90))).abs_diff_eq(result, f32(1.0e-3))
		assert result.is_normalized()
		s += step
	}
}

fn test_slerp_constant_speed() {
	check_slerp_constant_speed()
}

// tests/quat.rs:333 test_slerp_tau, :341 test_slerp_negative_tau, :349
// test_slerp_pi, :357 test_slerp_negative_pi
fn check_slerp_tau_pi() {
	tau := f32(2) * pi_of()
	for angle in [tau, -tau, pi_of(), -pi_of()] {
		s := quat_identity.slerp(quat_from_rotation_x(angle), f32(1))
		assert s.is_finite()
		assert s.is_normalized()
	}
}

fn test_slerp_tau() {
	check_slerp_tau_pi()
}

// tests/quat.rs:365
fn check_slerp_long() {
	eps := glam_eps()
	q0 := quat_from_rotation_y(deg(f32(0)))
	assert q0.abs_diff_eq(q0.slerp_long(q0, f32(0)), eps)
	assert q0.abs_diff_eq(q0.slerp_long(q0, f32(1)), eps)

	// when dot > 0, slerp_long matches slerp (same path)
	q1 := quat_from_rotation_y(deg(f32(90)))
	assert q0.slerp(q1, f32(0.5)).abs_diff_eq(q0.slerp_long(q1, f32(0.5)), f32(1.0e-3))
	assert quat_from_rotation_y(deg(f32(45))).abs_diff_eq(q0.slerp_long(q1, f32(0.5)),
		f32(1.0e-3))

	// when dot < 0, slerp_long takes the longer arc
	q2 := quat_from_rotation_y(deg(f32(200)))
	mid_slerp := q0.slerp(q2, f32(0.5))
	mid_long := q0.slerp_long(q2, f32(0.5))
	assert quat_from_rotation_y(deg(f32(100))).abs_diff_eq(mid_long, f32(1.0e-3))
	assert q0.angle_between(mid_long) > q0.angle_between(mid_slerp)

	// edge cases
	tau := f32(2) * pi_of()
	for angle in [tau, -tau, pi_of(), -pi_of()] {
		s := q0.slerp_long(quat_from_rotation_x(angle), f32(1))
		assert s.is_finite()
		assert s.is_normalized()
	}
}

fn test_slerp_long() {
	check_slerp_long()
}

// tests/quat.rs:410
fn check_slerp_long_constant_speed() {
	step := f32(0.01)
	mut s := f32(0)
	for s <= f32(1) {
		q0 := quat_from_rotation_y(deg(f32(0)))
		q1 := quat_from_rotation_y(deg(f32(90)))
		result := q0.slerp_long(q1, s)
		assert quat_from_rotation_y(deg(s * f32(90))).abs_diff_eq(result, f32(1.0e-3))
		assert result.is_normalized()
		s += step
	}
}

fn test_slerp_long_constant_speed() {
	check_slerp_long_constant_speed()
}

// tests/quat.rs:423
fn check_slerp_extrapolate() {
	q0 := quat_from_rotation_y(deg(f32(0)))
	q1 := quat_from_rotation_y(deg(f32(90)))
	mut result := q0.slerp(q1, f32(-0.5))
	assert quat_from_rotation_y(deg(f32(-45))).abs_diff_eq(result, f32(1.0e-3))
	assert result.is_normalized()
	result = q0.slerp(q1, f32(1.5))
	assert quat_from_rotation_y(deg(f32(135))).abs_diff_eq(result, f32(1.0e-3))
	assert result.is_normalized()
}

fn test_slerp_extrapolate() {
	check_slerp_extrapolate()
}

// tests/quat.rs:434
fn check_slerp_near_parallel() {
	q0 := quat_from_rotation_y(deg(f32(0)))
	angle := f32(0.5)
	q1 := quat_from_rotation_y(deg(angle))
	mid := q0.slerp(q1, f32(0.5))
	assert quat_from_rotation_y(deg(angle * f32(0.5))).abs_diff_eq(mid, f32(1.0e-6))
	assert mid.is_normalized()
}

fn test_slerp_near_parallel() {
	check_slerp_near_parallel()
}

// tests/quat.rs:443
fn check_slerp_long_near_antipodal() {
	q0 := quat_identity
	q1 := quat_from_rotation_y(deg(f32(354.8)))
	mid := q0.slerp_long(q1, f32(0.5))
	assert mid.is_finite()
	assert mid.is_normalized()
	short := q0.slerp(q1, f32(0.5))
	assert q0.angle_between(mid) > q0.angle_between(short)
}

fn test_slerp_long_near_antipodal() {
	check_slerp_long_near_antipodal()
}

// tests/quat.rs:453
fn check_rotate_towards() {
	frac_pi_2 := pi_of() / f32(2)
	frac_pi_4 := pi_of() / f32(4)
	eps := f32(f32(10) * f32(s_epsilon[f32]()))

	// q0 is π/2 and -π/2 radians away from q1 and q2
	mut q0 := quat_from_euler(.yxz, f32(0), f32(0), f32(0))
	mut q1 := quat_from_euler(.yxz, frac_pi_2, f32(0), f32(0))
	q2 := quat_from_euler(.yxz, -frac_pi_2, f32(0), f32(0))

	// positive delta
	assert q0.abs_diff_eq(q0.rotate_towards(q1, f32(0)), eps)
	assert quat_from_euler(.yxz, frac_pi_4, f32(0), f32(0)).abs_diff_eq(q0.rotate_towards(q1,
		frac_pi_4), eps)
	assert q1.abs_diff_eq(q0.rotate_towards(q1, frac_pi_2), eps)
	assert q1.abs_diff_eq(q0.rotate_towards(q1, frac_pi_2 * f32(1.5)), eps)

	// negative delta
	assert quat_from_euler(.yxz, -frac_pi_4, f32(0), f32(0)).abs_diff_eq(q0.rotate_towards(q1,
		-frac_pi_4), eps)
	assert q2.abs_diff_eq(q0.rotate_towards(q1, -frac_pi_2), eps)
	assert q2.abs_diff_eq(q0.rotate_towards(q1, -frac_pi_2 * f32(1.5)), eps)

	// small angles
	q0 = quat_from_euler(.yxz, f32(0), f32(0), f32(0))
	q1 = quat_from_euler(.yxz, f32(1e-4), f32(0), f32(0))
	assert q1 == q0.rotate_towards(q1, frac_pi_2)
}

fn test_rotate_towards() {
	check_rotate_towards()
}

// tests/quat.rs:494
fn check_fmt() {
	a := quat_identity
	assert a.str() == '[0, 0, 0, 1]'
	assert a.str_prec(2) == '[0.00, 0.00, 0.00, 1.00]'
}

fn test_fmt() {
	check_fmt()
}

// tests/quat.rs:508
fn check_identity() {
	identity := quat_identity
	assert identity.is_near_identity()
	assert identity.is_normalized()
	assert identity == quat_from_xyzw(f32(0), f32(0), f32(0), f32(1))
	assert identity == identity * identity
	q := quat_from_euler(.yxz, deg(f32(10)), deg(f32(-10)), deg(f32(45)))
	assert q == q * identity
	assert q == identity * q
	assert identity == identity.neg().neg()
}

fn test_identity() {
	check_identity()
}

// tests/quat.rs:521
fn check_slice() {
	a := quat_from_euler(.yxz, deg(f32(30)), deg(f32(60)), deg(f32(90))).to_array()
	b := quat_from_slice(a[..])
	c := b.to_array()
	assert a == c
	mut d := []f32{len: 4}
	b.write_to_slice(mut d)
	assert a[..] == d
}

fn test_slice() {
	check_slice()
}

// tests/quat.rs:535
fn check_elements() {
	x, y, z, w := f32(1), f32(2), f32(3), f32(4)
	a := quat_from_xyzw(x, y, z, w)
	assert a.x == x
	assert a.y == y
	assert a.z == z
	assert a.w == w
	assert v3(f32(1), f32(2), f32(3)) == a.xyz()
}

fn test_elements() {
	check_elements()
}

// tests/quat.rs:550 test_addition, :764 test_add_assign
fn check_addition() {
	a := q4(f32(1), f32(2), f32(3), f32(4))
	b := q4(f32(5), f32(6), f32(7), f32(-9))
	result := q4(f32(6), f32(8), f32(10), f32(-5))
	assert a + b == result
	mut c := a
	c += b
	assert c == result

	q := q4(f32(1), f32(2), f32(3), f32(4))
	p := q4(f32(5), f32(6), f32(7), f32(8))
	mut pq := p
	pq += q
	assert p + q == pq
}

fn test_addition() {
	check_addition()
}

// tests/quat.rs:568 test_subtraction, :780 test_sub_assign
fn check_subtraction() {
	a := q4(f32(6), f32(8), f32(10), f32(-5))
	b := q4(f32(5), f32(6), f32(7), f32(-9))
	result := q4(f32(1), f32(2), f32(3), f32(4))
	assert a - b == result
	mut c := a
	c -= b
	assert c == result

	q := q4(f32(1), f32(2), f32(3), f32(4))
	p := q4(f32(5), f32(6), f32(7), f32(8))
	mut pq := p
	pq -= q
	assert p - q == pq
}

fn test_subtraction() {
	check_subtraction()
}

// tests/quat.rs:586 test_scalar_multiplication, :603 test_scalar_division
fn check_scalar_ops() {
	a := q4(f32(1), f32(2), f32(3), f32(4))
	assert a.mul_scalar(f32(2)) == q4(f32(2), f32(4), f32(6), f32(8))
	b := q4(f32(2), f32(4), f32(6), f32(8))
	assert b.div_scalar(f32(2)) == q4(f32(1), f32(2), f32(3), f32(4))
}

fn test_scalar_ops() {
	check_scalar_ops()
}

// tests/quat.rs:620 test_sum, :626 test_product
fn check_sum_product() {
	two := q4(f32(2), f32(2), f32(2), f32(2))
	mut qs := []Quat{}
	qs << two
	qs << two
	assert quat_sum(qs) == two + two
	n := two.normalize()
	mut ns := []Quat{}
	ns << n
	ns << n
	assert quat_product(ns) == n * n
}

fn test_sum_product() {
	check_sum_product()
}

// tests/quat.rs:632
fn check_is_finite() {
	assert q4(f32(0), f32(0), f32(0), f32(0)).is_finite()
	assert q4(f32(-1e-10), f32(1), f32(1e10), f32(42)).is_finite()
	assert !q4(inf_of(), f32(0), f32(0), f32(0)).is_finite()
	assert !q4(f32(0), nan_of(), f32(0), f32(0)).is_finite()
	assert !q4(f32(0), f32(0), -inf_of(), f32(0)).is_finite()
	assert !q4(f32(0), f32(0), f32(0), nan_of()).is_finite()
}

fn test_is_finite() {
	check_is_finite()
}

// tests/quat.rs:641
fn check_rotation_arc() {
	eps := f32(2) * s_sqrt(s_epsilon[f32]())
	for f in vec3_float_test_vectors() {
		from := f.normalize()
		mut q := quat_from_rotation_arc(from, from)
		assert q.is_near_identity(), 'from: ${from}, q: ${q}'
		q = quat_from_rotation_arc_colinear(from, from)
		assert q.is_near_identity(), 'from: ${from}, q: ${q}'
		mut to := from.neg()
		q = quat_from_rotation_arc(from, to)
		assert q.is_normalized()
		assert (q.mul_vec3(from) - to).length() < eps
		q = quat_from_rotation_arc_colinear(from, to)
		assert q.is_near_identity(), 'from: ${from}, q: ${q}'

		for t in vec3_float_test_vectors() {
			to = t.normalize()
			q = quat_from_rotation_arc(from, to)
			assert q.is_normalized()
			assert (q.mul_vec3(from) - to).length() < eps
			q = quat_from_rotation_arc_colinear(from, to)
			assert q.is_normalized()
			transformed := q.mul_vec3(from)
			assert (transformed - to).length() < eps || (transformed.neg() - to).length() < eps
		}
	}

	for f in vec2_float_test_vectors() {
		from := f.normalize()
		mut q := quat_from_rotation_arc_2d(from, from)
		assert q.is_near_identity(), 'from: ${from}, q: ${q}'
		mut to := from.neg()
		q = quat_from_rotation_arc_2d(from, to)
		assert q.is_normalized()
		assert (q.mul_vec3(from.extend(f32(0))) - to.extend(f32(0))).length() < eps
		for t in vec2_float_test_vectors() {
			to = t.normalize()
			q = quat_from_rotation_arc_2d(from, to)
			assert q.is_normalized()
			assert (q.mul_vec3(from.extend(f32(0))) - to.extend(f32(0))).length() < eps
		}
	}
}

fn test_rotation_arc() {
	check_rotation_arc()
}

// tests/quat.rs:719
fn check_to_array() {
	assert q4(f32(1), f32(2), f32(3), f32(4)).to_array() == [f32(1), f32(2), f32(3), f32(4)]!
}

fn test_to_array() {
	check_to_array()
}

// tests/quat.rs:723
fn check_to_axis_angle() {
	eps := glam_eps()
	{
		q := q4(f32(5.28124762e-08), f32(-5.12559303e-03), f32(8.29266140e-08), f32(9.99986828e-01))
		assert q.is_normalized()
		axis, angle := q.to_axis_angle()
		assert axis.is_normalized()
		q2 := quat_from_axis_angle(axis, angle)
		assert s_abs(q.dot(q2) - f32(1)) < f32(1e-6)
	}
	{
		q := quat_identity
		axis, angle := q.to_axis_angle()
		assert axis.is_normalized()
		q2 := quat_from_axis_angle(axis, angle)
		assert s_abs(q.dot(q2) - f32(1)) < f32(1e-6)
	}
	{
		q := q4(f32(0), f32(1), f32(0), f32(0))
		assert q.is_normalized()
		axis, angle := q.to_axis_angle()
		assert axis.is_normalized()
		q2 := quat_from_axis_angle(axis, angle)
		assert s_abs(q.dot(q2) - f32(1)) < f32(1e-6)
	}
	{
		axis := z3()
		angle := pi_of() * f32(0.25)
		q := quat_from_axis_angle(axis, angle)
		assert q.is_normalized()
		axis2, angle2 := q.to_axis_angle()
		assert axis.is_normalized()
		assert axis.abs_diff_eq(axis2, eps)
		assert approx1(angle, angle2, eps)
	}
}

fn test_to_axis_angle() {
	check_to_axis_angle()
}

// --- SIMD-layout Quat specifics (tests/quat.rs:798 `mod quat`) ------------------

struct AlignProbeQ {
	b u8
	q Quat
}

// tests/quat.rs:803; Volery keeps the 16-byte alignment glam's SIMD builds
// have (glam's scalar-math build drops to 4).
fn test_align() {
	assert sizeof(Quat) == 16
	assert __offsetof(AlignProbeQ, q) == 16
	assert __offsetof(Quat, w) == 12
}

fn approx3a(a Vec3A, b Vec3A) bool {
	return a.abs_diff_eq(b, glam_eps())
}

// tests/quat.rs:813
fn test_mul_vec3a() {
	qrz := quat_from_rotation_z(deg(f32(90)))
	assert approx3a(vec3a_y, qrz.mul_vec3a(vec3a_x))
	assert approx3a(vec3a_y, qrz.neg().mul_vec3a(vec3a_x))
	assert approx3a(vec3a_x.neg(), qrz.mul_vec3a(vec3a_y))
	assert approx3a(vec3a_x.neg(), qrz.neg().mul_vec3a(vec3a_y))

	// check vec3 * mat3 is the same
	mrz := mat3_from_quat(qrz)
	assert approx3a(vec3a_y, mrz.mul_vec3a(vec3a_x))
	assert approx3a(vec3a_x.neg(), mrz.mul_vec3a(vec3a_y))

	qrx := quat_from_rotation_x(deg(f32(90)))
	assert approx3a(vec3a_x, qrx.mul_vec3a(vec3a_x))
	assert approx3a(vec3a_x, qrx.neg().mul_vec3a(vec3a_x))
	assert approx3a(vec3a_z, qrx.mul_vec3a(vec3a_y))
	assert approx3a(vec3a_z, qrx.neg().mul_vec3a(vec3a_y))

	mrx := mat3_from_quat(qrx)
	assert approx3a(vec3a_x, mrx.mul_vec3a(vec3a_x))
	assert approx3a(vec3a_z, mrx.mul_vec3a(vec3a_y))

	qrxz := qrz * qrx
	assert approx3a(vec3a_y, qrxz.mul_vec3a(vec3a_x))
	assert approx3a(vec3a_z, qrxz.mul_vec3a(vec3a_y))

	mrxz := mrz * mrx
	assert approx3a(vec3a_y, mrxz.mul_vec3a(vec3a_x))
	assert approx3a(vec3a_z, mrxz.mul_vec3a(vec3a_y))

	qrzx := qrx * qrz
	assert approx3a(vec3a_z, qrzx.mul_vec3a(vec3a_x))
	assert approx3a(vec3a_x.neg(), qrzx.mul_vec3a(vec3a_y))
}

// tests/quat.rs:877
fn test_from_affine3a() {
	q := quat_from_rotation_y(deg(f32(30)))
	a := affine3a_from_quat(q)
	assert q.abs_diff_eq(quat_from_affine3a(a), glam_eps())
}

// tests/quat.rs:892
fn test_quat_deref_mut() {
	mut q := quat_from_rotation_y(deg(f32(30)))
	q.x = 42.0
	assert q.x == 42.0
}

// tests/quat.rs:898
fn test_from_mat3a() {
	yaw := deg(f32(30))
	y0 := quat_from_rotation_y(yaw)
	y1 := quat_from_mat3a(mat3a_from_rotation_y(yaw))
	assert y0.abs_diff_eq(y1, glam_eps())
	y2 := quat_from_mat3a(mat3a_from_quat(y0))
	assert y0.abs_diff_eq(y2, glam_eps())
}

// tests/quat.rs:913
fn test_as() {
	assert dquat_from_euler(.yxz, 1.0, 2.0, 3.0).abs_diff_eq(quat_from_euler(.yxz, 1.0, 2.0,
		3.0).as_dquat(), 1e-6)
	assert quat_from_euler(.yxz, 1.0, 2.0, 3.0).abs_diff_eq(dquat_from_euler(.yxz, 1.0, 2.0,
		3.0).as_quat(), glam_eps())
}

// tests/quat.rs:925
fn test_is_near_identity_threshold() {
	threshold_w := f32(0.999_999)
	inside_w := libm.f32_from_bits(libm.f32_to_bits(threshold_w) + 1)
	threshold := quat(s_sqrt(f32(1) - threshold_w * threshold_w), 0, 0, threshold_w)
	inside := quat(s_sqrt(f32(1) - inside_w * inside_w), 0, 0, inside_w)
	assert threshold.is_normalized()
	assert inside.is_normalized()
	assert !threshold.is_near_identity()
	assert inside.is_near_identity()
	assert !threshold.neg().is_near_identity()
	assert inside.neg().is_near_identity()
	assert !quat_nan.is_near_identity()
}

// The f32 constants, `quat(…)`, Display and the bridges to `QuatT[f32]`,
// `Vec4`, `Mat3` and `Affine3` (quat_test.v's test_const, test_nan,
// test_fmt and test_identity, for the f32 parts).
fn test_quat_simd_constants_and_conversions() {
	assert quat(1, 2, 3, 4) == quat_from_xyzw(1, 2, 3, 4)
	assert quat_identity == quatt_identity[f32]().as_quat()
	assert Quat{} != quat_identity
	assert quat_nan.is_nan()
	assert !quat_nan.is_finite()
	assert '${quat_identity}' == '[0, 0, 0, 1]'
	assert quat_identity.str_prec(2) == '[0.00, 0.00, 0.00, 1.00]'
	q := quat_from_euler(.yxz, deg(f32(10)), deg(f32(-10)), deg(f32(45)))
	assert q.to_quatt().as_quat() == q
	assert q.to_vec4() == vec4(q.x, q.y, q.z, q.w)
	assert quat_from_vec4(q.to_vec4()) == q
	assert quat_sum([q, q]) == q + q
	assert quat_product([q, quat_identity]) == q
	af := affine3_from_quat(q)
	assert quat_from_affine3(af).abs_diff_eq(q, glam_eps())
	assert affine3_from_rotation_translation(q, vec3(1, 2, 3)).translation == vec3(1, 2, 3)
	assert affine3_from_scale_rotation_translation(vec3(2, 2, 2), q, vec3(1, 2, 3)).matrix3.x_axis.length() - 2 < 1e-6
	assert mat4_from_quat(q) == mat4t_from_quat[f32](q.to_quatt()).as_mat4()
}
