// Ports of glam 0.33.12's tests/euler.rs: every Euler order, every angle
// triple in -180..=180 degrees by 15, for `QuatT[f32]`, `DQuat`, `Mat3`,
// `DMat3`, `Mat4T[f32]` and `DMat4`. Each round trip (angles → rotation →
// angles → rotation) and the product of the three axis rotations must match
// the rotation built from the angles; `mod mat3a` runs the same for `Mat3A`
// (T4b). Not ported: `test_to_euler_glam_assert` (`should_glam_assert!`; V
// tests cannot catch a panic).
module math

const euler_all_orders = [EulerRot.xyz, .xzy, .yzx, .yxz, .zxy, .zyx, .xzx, .xyx, .yxy, .yzy, .zyz,
	.zxz, .xyz_ex, .xzy_ex, .yzx_ex, .yxz_ex, .zxy_ex, .zyx_ex, .xzx_ex, .xyx_ex, .yxy_ex, .yzy_ex,
	.zyz_ex, .zxz_ex]

// euler_e_eps is glam's `EulerEpsilon::E_EPS` (tests/euler.rs:25).
fn euler_e_eps[T]() T {
	$if T is f32 {
		return T(2e-6)
	} $else {
		return T(1e-8)
	}
}

// euler_axis_order is tests/euler.rs:33 `axis_order`.
fn euler_axis_order(order EulerRot) (int, int, int) {
	return match order {
		.xyz { 0, 1, 2 }
		.xyx { 0, 1, 0 }
		.xzy { 0, 2, 1 }
		.xzx { 0, 2, 0 }
		.yzx { 1, 2, 0 }
		.yzy { 1, 2, 1 }
		.yxz { 1, 0, 2 }
		.yxy { 1, 0, 1 }
		.zxy { 2, 0, 1 }
		.zxz { 2, 0, 2 }
		.zyx { 2, 1, 0 }
		.zyz { 2, 1, 2 }
		.zyx_ex { 2, 1, 0 }
		.xyx_ex { 0, 1, 0 }
		.yzx_ex { 1, 2, 0 }
		.xzx_ex { 0, 2, 0 }
		.xzy_ex { 0, 2, 1 }
		.yzy_ex { 1, 2, 1 }
		.zxy_ex { 2, 0, 1 }
		.yxy_ex { 1, 0, 1 }
		.yxz_ex { 1, 0, 2 }
		.zxz_ex { 2, 0, 2 }
		.xyz_ex { 0, 1, 2 }
		.zyz_ex { 2, 1, 2 }
	}
}

// euler_is_intrinsic is tests/euler.rs:62 `is_intrinsic`.
fn euler_is_intrinsic(order EulerRot) bool {
	return match order {
		.xyz, .xyx, .xzy, .xzx, .yzx, .yzy, .yxz, .yxy, .zxy, .zxz, .zyx, .zyz { true }
		else { false }
	}
}

// euler_deg is Rust's `to_radians` (`x * (π / 180)` in T's precision).
fn euler_deg[T](a int) T {
	return T(a) * (T(3.14159265358979323846264338327950288) / T(180))
}

fn euler_axis_quat[T](axis int, angle T) QuatT[T] {
	return match axis {
		0 { quatt_from_rotation_x[T](angle) }
		1 { quatt_from_rotation_y[T](angle) }
		else { quatt_from_rotation_z[T](angle) }
	}
}

fn euler_axis_mat3[T](axis int, angle T) Mat3T[T] {
	return match axis {
		0 { mat3t_from_rotation_x[T](angle) }
		1 { mat3t_from_rotation_y[T](angle) }
		else { mat3t_from_rotation_z[T](angle) }
	}
}

fn euler_axis_mat4[T](axis int, angle T) Mat4T[T] {
	return match axis {
		0 { mat4t_from_rotation_x[T](angle) }
		1 { mat4t_from_rotation_y[T](angle) }
		else { mat4t_from_rotation_z[T](angle) }
	}
}

// euler_canonical is tests/euler.rs:155 `CanonicalQuat::canonical`: q and -q
// are the same rotation, and any (_, _, _, 0) is none.
fn euler_canonical[T](q QuatT[T]) QuatT[T] {
	if q.w >= T(1e-5) {
		return q
	}
	if q.w <= T(-1e-5) {
		return q.neg()
	}
	return quatt_identity[T]()
}

// tests/euler.rs:164 (impl_quat_euler_test::test_euler, over test_order_angles)
fn check_quat_euler[T]() {
	e := euler_e_eps[T]()
	for order in euler_all_orders {
		ai, aj, ak := euler_axis_order(order)
		intrinsic := euler_is_intrinsic(order)
		for i := -180; i <= 180; i += 15 {
			for j := -180; j <= 180; j += 15 {
				for k := -180; k <= 180; k += 15 {
					a, b, c := euler_deg[T](i), euler_deg[T](j), euler_deg[T](k)
					m := quatt_from_euler[T](order, a, b, c)
					ei, ej, ek := m.to_euler(order)
					n := quatt_from_euler[T](order, ei, ej, ek)
					assert euler_canonical(m).abs_diff_eq(euler_canonical(n), e), '${order} (${i}, ${j}, ${k})'
					o := if intrinsic {
						euler_axis_quat[T](ai, a) * euler_axis_quat[T](aj, b) * euler_axis_quat[T](ak,
							c)
					} else {
						euler_axis_quat[T](ak, c) * euler_axis_quat[T](aj, b) * euler_axis_quat[T](ai,
							a)
					}
					assert euler_canonical(m).abs_diff_eq(euler_canonical(o), e), '${order} (${i}, ${j}, ${k})'
				}
			}
		}
	}
}

// tests/euler.rs:211 (impl_mat_euler_test::test_euler for Mat3 and DMat3)
fn check_mat3_euler[T]() {
	e := euler_e_eps[T]()
	for order in euler_all_orders {
		ai, aj, ak := euler_axis_order(order)
		intrinsic := euler_is_intrinsic(order)
		for i := -180; i <= 180; i += 15 {
			for j := -180; j <= 180; j += 15 {
				for k := -180; k <= 180; k += 15 {
					a, b, c := euler_deg[T](i), euler_deg[T](j), euler_deg[T](k)
					m := mat3t_from_euler[T](order, a, b, c)
					ei, ej, ek := m.to_euler(order)
					n := mat3t_from_euler[T](order, ei, ej, ek)
					assert m.abs_diff_eq(n, e), '${order} (${i}, ${j}, ${k})'
					o := if intrinsic {
						euler_axis_mat3[T](ai, a) * euler_axis_mat3[T](aj, b) * euler_axis_mat3[T](ak,
							c)
					} else {
						euler_axis_mat3[T](ak, c) * euler_axis_mat3[T](aj, b) * euler_axis_mat3[T](ai,
							a)
					}
					assert m.abs_diff_eq(o, e), '${order} (${i}, ${j}, ${k})'
				}
			}
		}
	}
}

// tests/euler.rs:211 (impl_mat_euler_test::test_euler for Mat4 and DMat4)
fn check_mat4_euler[T]() {
	e := euler_e_eps[T]()
	for order in euler_all_orders {
		ai, aj, ak := euler_axis_order(order)
		intrinsic := euler_is_intrinsic(order)
		for i := -180; i <= 180; i += 15 {
			for j := -180; j <= 180; j += 15 {
				for k := -180; k <= 180; k += 15 {
					a, b, c := euler_deg[T](i), euler_deg[T](j), euler_deg[T](k)
					m := mat4t_from_euler[T](order, a, b, c)
					ei, ej, ek := m.to_euler(order)
					n := mat4t_from_euler[T](order, ei, ej, ek)
					assert m.abs_diff_eq(n, e), '${order} (${i}, ${j}, ${k})'
					o := if intrinsic {
						euler_axis_mat4[T](ai, a) * euler_axis_mat4[T](aj, b) * euler_axis_mat4[T](ak,
							c)
					} else {
						euler_axis_mat4[T](ak, c) * euler_axis_mat4[T](aj, b) * euler_axis_mat4[T](ai,
							a)
					}
					assert m.abs_diff_eq(o, e), '${order} (${i}, ${j}, ${k})'
				}
			}
		}
	}
}

// tests/euler.rs:281 (impl_mat_euler_test::test_euler for Mat3A)
fn check_mat3a_euler() {
	e := euler_e_eps[f32]()
	for order in euler_all_orders {
		ai, aj, ak := euler_axis_order(order)
		intrinsic := euler_is_intrinsic(order)
		for i := -180; i <= 180; i += 15 {
			for j := -180; j <= 180; j += 15 {
				for k := -180; k <= 180; k += 15 {
					a, b, c := euler_deg[f32](i), euler_deg[f32](j), euler_deg[f32](k)
					m := mat3a_from_euler(order, a, b, c)
					ei, ej, ek := m.to_euler(order)
					n := mat3a_from_euler(order, ei, ej, ek)
					assert m.abs_diff_eq(n, e), '${order} (${i}, ${j}, ${k})'
					o := if intrinsic {
						euler_axis_mat3[f32](ai, a) * euler_axis_mat3[f32](aj, b) * euler_axis_mat3[f32](ak,
							c)
					} else {
						euler_axis_mat3[f32](ak, c) * euler_axis_mat3[f32](aj, b) * euler_axis_mat3[f32](ai,
							a)
					}
					assert m.abs_diff_eq(o.to_mat3a(), e), '${order} (${i}, ${j}, ${k})'
				}
			}
		}
	}
}

struct EulerHolder {
	order EulerRot
}

// tests/euler.rs:270
fn test_euler_default() {
	// glam's `EulerRot::default()` is YXZ; a V zero value is the first variant.
	assert EulerHolder{}.order == EulerRot.yxz
}

// tests/euler.rs:274 (mod quat) and :295 (mod dquat)
fn test_quat_all_euler_orders() {
	check_quat_euler[f32]()
	check_quat_euler[f64]()
}

// tests/euler.rs:278 (mod mat3) and :300 (mod dmat3)
fn test_mat3_all_euler_orders() {
	check_mat3_euler[f32]()
	check_mat3_euler[f64]()
}

// tests/euler.rs:286 (mod mat4) and :305 (mod dmat4)
fn test_mat4_all_euler_orders() {
	check_mat4_euler[f32]()
	check_mat4_euler[f64]()
}

// tests/euler.rs:281 (mod mat3a)
fn test_mat3a_all_euler_orders() {
	check_mat3a_euler()
}

// The per-alias wrappers forward to the generic constructors.
fn test_euler_wrappers() {
	a, b, c := f32(0.5), f32(-0.25), f32(1.5)
	assert mat3_from_euler(.zxy_ex, a, b, c) == mat3t_from_euler[f32](.zxy_ex, a, b, c)
	assert dmat3_from_euler(.zxy_ex, a, b, c) == mat3t_from_euler[f64](.zxy_ex, a, b, c)
	assert dmat4_from_euler(.xyx, a, b, c) == mat4t_from_euler[f64](.xyx, a, b, c)
	assert dquat_from_euler(.yzy_ex, a, b, c) == quatt_from_euler[f64](.yzy_ex, a, b, c)
	// the SIMD-layout f32 types (T4b)
	assert mat4_from_euler(.xyx, a, b, c) == mat4t_from_euler[f32](.xyx, a, b, c).as_mat4()
	assert quat_from_euler(.yzy_ex, a, b, c) == quatt_from_euler[f32](.yzy_ex, a, b, c).as_quat()
	assert mat3a_from_euler(.zxy_ex, a, b, c) == mat3t_from_euler[f32](.zxy_ex, a, b, c).to_mat3a()
	x, y, z := mat4_from_euler(.xyx, a, b, c).to_euler(.xyx)
	x2, y2, z2 := mat4t_from_euler[f32](.xyx, a, b, c).to_euler(.xyx)
	assert x == x2 && y == y2 && z == z2
}
