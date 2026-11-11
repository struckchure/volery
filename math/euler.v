// Euler angles: glam 0.33's `EulerRot` (src/euler.rs, after Ken Shoemake,
// "Euler angle conversion", Graphics Gems IV) and the conversions between
// Euler angles and `Mat3T`, `Mat4T` and `QuatT`, with glam's arithmetic.
// Conventions: math/README.md.
module math

// EulerRot is glam's Euler rotation sequence: intrinsic orders (rotations
// about the rotating body's axes) and extrinsic ones (`_ex`, about the fixed
// axes), three-axis (`xyz`) and two-axis (`xyx`). `.yxz` (yaw, pitch, roll)
// is declared first so that a V zero value matches glam's `Default`; the
// rest follow glam's order.
pub enum EulerRot {
	yxz
	zyx
	zxy
	yzx
	xyz
	xzy
	zyz
	zxz
	yxy
	yzy
	xyx
	xzx
	zyx_ex
	zxy_ex
	yxz_ex
	yzx_ex
	xyz_ex
	xzy_ex
	zyz_ex
	zxz_ex
	yxy_ex
	yzy_ex
	xyx_ex
	xzx_ex
}

// EulerOrder is glam's private `Order`: Shoemake's encoding of a sequence.
struct EulerOrder {
	initial_axis     int
	parity_even      bool
	initial_repeated bool
	frame_static     bool
}

// euler_order is glam's `Order::from_euler`.
fn euler_order(euler EulerRot) EulerOrder {
	return match euler {
		.xyz { EulerOrder{0, true, false, true} }
		.xyx { EulerOrder{0, true, true, true} }
		.xzy { EulerOrder{0, false, false, true} }
		.xzx { EulerOrder{0, false, true, true} }
		.yzx { EulerOrder{1, true, false, true} }
		.yzy { EulerOrder{1, true, true, true} }
		.yxz { EulerOrder{1, false, false, true} }
		.yxy { EulerOrder{1, false, true, true} }
		.zxy { EulerOrder{2, true, false, true} }
		.zxz { EulerOrder{2, true, true, true} }
		.zyx { EulerOrder{2, false, false, true} }
		.zyz { EulerOrder{2, false, true, true} }
		.zyx_ex { EulerOrder{0, true, false, false} }
		.xyx_ex { EulerOrder{0, true, true, false} }
		.yzx_ex { EulerOrder{0, false, false, false} }
		.xzx_ex { EulerOrder{0, false, true, false} }
		.xzy_ex { EulerOrder{1, true, false, false} }
		.yzy_ex { EulerOrder{1, true, true, false} }
		.zxy_ex { EulerOrder{1, false, false, false} }
		.yxy_ex { EulerOrder{1, false, true, false} }
		.yxz_ex { EulerOrder{2, true, false, false} }
		.zxz_ex { EulerOrder{2, true, true, false} }
		.xyz_ex { EulerOrder{2, false, false, false} }
		.zyz_ex { EulerOrder{2, false, true, false} }
	}
}

// angle_order is glam's `Order::angle_order`: the axis indices i, j, k.
fn (o EulerOrder) angle_order() (int, int, int) {
	i := o.initial_axis
	next := (i + 1) % 3
	prev := if i > 0 { i - 1 } else { 2 }
	return if o.parity_even { i, next, prev } else { i, prev, next }
}

// --- Mat3T ------------------------------------------------------------------------

// mat3t_from_euler creates a rotation from Euler angles `a`, `b`, `c` (in
// radians) applied in the sequence `order`.
pub fn mat3t_from_euler[T](order EulerRot, a T, b T, c T) Mat3T[T] {
	o := euler_order(order)
	i, j, k := o.angle_order()
	mut angles := if o.frame_static { Vec3T[T]{a, b, c} } else { Vec3T[T]{c, b, a} }
	// rotation direction is reversed from the original paper
	if o.parity_even {
		angles = angles.neg()
	}
	si, ci := s_sin_cos(angles.x)
	sj, cj := s_sin_cos(angles.y)
	sh, ch := s_sin_cos(angles.z)
	cc := ci * ch
	cs := ci * sh
	sc := si * ch
	ss := si * sh
	mut m := [3][3]T{}
	if o.initial_repeated {
		m[i][i] = cj
		m[i][j] = sj * si
		m[i][k] = sj * ci
		m[j][i] = sj * sh
		m[j][j] = -cj * ss + cc
		m[j][k] = -cj * cs - sc
		m[k][i] = -sj * ch
		m[k][j] = cj * sc + cs
		m[k][k] = cj * cc - ss
	} else {
		m[i][i] = cj * ch
		m[i][j] = sj * sc - cs
		m[i][k] = sj * cc + ss
		m[j][i] = cj * sh
		m[j][j] = sj * ss + cc
		m[j][k] = sj * cs - sc
		m[k][i] = -sj
		m[k][j] = cj * si
		m[k][k] = cj * ci
	}
	return mat3t_from_cols_array_2d[T](m)
}

// mat3_from_euler creates a Mat3 rotation from Euler angles in radians.
pub fn mat3_from_euler(order EulerRot, a f32, b f32, c f32) Mat3 {
	return mat3t_from_euler[f32](order, a, b, c)
}

// dmat3_from_euler creates a DMat3 rotation from Euler angles in radians.
pub fn dmat3_from_euler(order EulerRot, a f64, b f64, c f64) DMat3 {
	return mat3t_from_euler[f64](order, a, b, c)
}

// to_euler returns the Euler angles (in radians) of this rotation for the
// sequence `order`; `-d volery_math_assert` checks that the columns are
// normalized.
pub fn (m Mat3T[T]) to_euler(order EulerRot) (T, T, T) {
	$if volery_math_assert ? {
		assert m.x_axis.is_normalized() && m.y_axis.is_normalized()
			&& m.z_axis.is_normalized(), 'to_euler: columns are not normalized'
	}
	return m.to_euler_angles(order)
}

// to_euler_angles is glam's `ToEuler::to_euler_angles` (no normalization check).
fn (m Mat3T[T]) to_euler_angles(order EulerRot) (T, T, T) {
	o := euler_order(order)
	i, j, k := o.angle_order()
	ci := m.col(i)
	cj := m.col(j)
	ck := m.col(k)
	eps16 := T(16) * s_epsilon[T]()
	mut ea := Vec3T[T]{}
	if o.initial_repeated {
		sy := s_sqrt(ci.get(j) * ci.get(j) + ci.get(k) * ci.get(k))
		if sy > eps16 {
			ea.x = s_atan2(ci.get(j), ci.get(k))
			ea.y = s_atan2(sy, ci.get(i))
			ea.z = s_atan2(cj.get(i), -ck.get(i))
		} else {
			ea.x = s_atan2(-cj.get(k), cj.get(j))
			ea.y = s_atan2(sy, ci.get(i))
		}
	} else {
		cy := s_sqrt(ci.get(i) * ci.get(i) + cj.get(i) * cj.get(i))
		if cy > eps16 {
			ea.x = s_atan2(ck.get(j), ck.get(k))
			ea.y = s_atan2(-ck.get(i), cy)
			ea.z = s_atan2(cj.get(i), ci.get(i))
		} else {
			ea.x = s_atan2(-cj.get(k), cj.get(j))
			ea.y = s_atan2(-ck.get(i), cy)
		}
	}
	// reverse the rotation angle of the original code
	if o.parity_even {
		ea = ea.neg()
	}
	if !o.frame_static {
		ea = Vec3T[T]{ea.z, ea.y, ea.x}
	}
	return ea.x, ea.y, ea.z
}

// --- Mat4T ------------------------------------------------------------------------

// mat4t_from_euler creates an affine rotation from Euler angles `a`, `b`,
// `c` (in radians) applied in the sequence `order`.
pub fn mat4t_from_euler[T](order EulerRot, a T, b T, c T) Mat4T[T] {
	return mat4t_from_mat3[T](mat3t_from_euler[T](order, a, b, c))
}

// dmat4_from_euler creates a DMat4 rotation from Euler angles in radians.
pub fn dmat4_from_euler(order EulerRot, a f64, b f64, c f64) DMat4 {
	return mat4t_from_euler[f64](order, a, b, c)
}

// to_euler returns the Euler angles (in radians) of the upper 3×3 rotation
// for the sequence `order`; `-d volery_math_assert` checks that its columns
// are normalized.
pub fn (m Mat4T[T]) to_euler(order EulerRot) (T, T, T) {
	$if volery_math_assert ? {
		assert m.x_axis.xyz().is_normalized() && m.y_axis.xyz().is_normalized()
			&& m.z_axis.xyz().is_normalized(), 'to_euler: columns are not normalized'
	}
	return mat3t_from_mat4[T](m).to_euler_angles(order)
}

// --- QuatT ------------------------------------------------------------------------

// quatt_from_euler creates a rotation from Euler angles `a`, `b`, `c` (in
// radians) applied in the sequence `order`.
pub fn quatt_from_euler[T](order EulerRot, a T, b T, c T) QuatT[T] {
	o := euler_order(order)
	i, j, k := o.angle_order()
	mut angles := if o.frame_static { Vec3T[T]{a, b, c} } else { Vec3T[T]{c, b, a} }
	if o.parity_even {
		angles.y = -angles.y
	}
	ti := angles.x * T(0.5)
	tj := angles.y * T(0.5)
	th := angles.z * T(0.5)
	si, ci := s_sin_cos(ti)
	sj, cj := s_sin_cos(tj)
	sh, ch := s_sin_cos(th)
	cc := ci * ch
	cs := ci * sh
	sc := si * ch
	ss := si * sh
	parity := if !o.parity_even { T(1) } else { T(-1) }
	mut q := [4]T{}
	if o.initial_repeated {
		q[i] = cj * (cs + sc)
		q[j] = sj * (cc + ss) * parity
		q[k] = sj * (cs - sc)
		q[3] = cj * (cc - ss)
	} else {
		q[i] = cj * sc - sj * cs
		q[j] = (cj * ss + sj * cc) * parity
		q[k] = cj * cs - sj * sc
		q[3] = cj * cc + sj * ss
	}
	return QuatT[T]{q[0], q[1], q[2], q[3]}
}

// dquat_from_euler creates a DQuat rotation from Euler angles in radians.
pub fn dquat_from_euler(order EulerRot, a f64, b f64, c f64) DQuat {
	return quatt_from_euler[f64](order, a, b, c)
}

// to_euler returns the Euler angles (in radians) of this unit quaternion
// for the sequence `order` (through `Mat3T`, as glam does).
pub fn (q QuatT[T]) to_euler(order EulerRot) (T, T, T) {
	return mat3t_from_quat[T](q).to_euler_angles(order)
}
