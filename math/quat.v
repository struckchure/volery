// Quaternions: glam 0.33's `DQuat` (src/f64/dquat.rs) as the generic
// `QuatT[T]`, whose f32 instance has the API of glam's scalar-math `Quat`
// (src/f32/scalar/quat.rs). The two differ only in `is_near_identity`'s
// threshold and in `Vec3A` / `Mat3A` / `Affine3A` interop. glam's f32 `Quat`
// itself is a SIMD-layout type built on `QuatT[f32]` (quat_f32.v, T4b).
// `quatt_from_affine3` is in affine3.v, Euler-angle conversions in euler.v.
// Conventions: math/README.md.
module math

// QuatT is glam's quaternion `x i + y j + z k + w` over f32 or f64; use the
// alias `DQuat` (glam's f32 `Quat` is the SIMD-layout type in quat_f32.v). Rotation
// quaternions must be normalized.
pub struct QuatT[T] {
pub mut:
	x T
	y T
	z T
	w T
}

// DQuat is glam's `DQuat` (f64).
pub type DQuat = QuatT[f64]

// --- generic constructors (one per glam associated function) ------------------

// quatt_from_xyzw creates a quaternion from its elements; it is not
// normalized.
pub fn quatt_from_xyzw[T](x T, y T, z T, w T) QuatT[T] {
	return QuatT[T]{x, y, z, w}
}

// quatt_identity returns the identity quaternion, no rotation (glam's
// `IDENTITY` for any T).
pub fn quatt_identity[T]() QuatT[T] {
	return QuatT[T]{T(0), T(0), T(0), T(1)}
}

// quatt_from_array creates a quaternion from `[x, y, z, w]`; it is not
// normalized.
pub fn quatt_from_array[T](a [4]T) QuatT[T] {
	return QuatT[T]{a[0], a[1], a[2], a[3]}
}

// quatt_from_vec4 creates a quaternion from a 4D vector; it is not normalized.
pub fn quatt_from_vec4[T](v Vec4T[T]) QuatT[T] {
	return QuatT[T]{v.x, v.y, v.z, v.w}
}

// quatt_from_slice creates a quaternion from the first four elements of
// `s`; panics if there are fewer, as glam does.
pub fn quatt_from_slice[T](s []T) QuatT[T] {
	if s.len < 4 {
		panic('from_slice: expected at least 4 elements, got ${s.len}')
	}
	return QuatT[T]{s[0], s[1], s[2], s[3]}
}

// quatt_from_axis_angle creates a rotation of `angle` radians around the
// unit `axis`.
pub fn quatt_from_axis_angle[T](axis Vec3T[T], angle T) QuatT[T] {
	$if volery_math_assert ? {
		assert axis.is_normalized(), 'from_axis_angle: axis is not normalized'
	}
	s, c := s_sin_cos(angle * T(0.5))
	v := axis.mul_scalar(s)
	return QuatT[T]{v.x, v.y, v.z, c}
}

// quatt_from_scaled_axis creates a rotation of `v.length()` radians around
// `v.normalize()`; zero gives the identity.
pub fn quatt_from_scaled_axis[T](v Vec3T[T]) QuatT[T] {
	length := v.length()
	if length == 0 {
		return quatt_identity[T]()
	}
	return quatt_from_axis_angle[T](v.div_scalar(length), length)
}

// quatt_from_rotation_x creates a rotation of `angle` radians around x.
pub fn quatt_from_rotation_x[T](angle T) QuatT[T] {
	s, c := s_sin_cos(angle * T(0.5))
	return QuatT[T]{s, T(0), T(0), c}
}

// quatt_from_rotation_y creates a rotation of `angle` radians around y.
pub fn quatt_from_rotation_y[T](angle T) QuatT[T] {
	s, c := s_sin_cos(angle * T(0.5))
	return QuatT[T]{T(0), s, T(0), c}
}

// quatt_from_rotation_z creates a rotation of `angle` radians around z.
pub fn quatt_from_rotation_z[T](angle T) QuatT[T] {
	s, c := s_sin_cos(angle * T(0.5))
	return QuatT[T]{T(0), T(0), s, c}
}

// quatt_from_rotation_axes creates a rotation from the columns of a 3×3
// rotation matrix (DirectXMath's `XMQuaternionRotationMatrix`); the result
// is ill-defined if they contain scale or shear.
pub fn quatt_from_rotation_axes[T](x_axis Vec3T[T], y_axis Vec3T[T], z_axis Vec3T[T]) QuatT[T] {
	$if volery_math_assert ? {
		assert x_axis.is_normalized() && y_axis.is_normalized() && z_axis.is_normalized(), 'from_rotation_axes: axes are not normalized'
	}
	m00, m01, m02 := x_axis.x, x_axis.y, x_axis.z
	m10, m11, m12 := y_axis.x, y_axis.y, y_axis.z
	m20, m21, m22 := z_axis.x, z_axis.y, z_axis.z
	if m22 <= 0 {
		// x² + y² >= z² + w²
		dif10 := m11 - m00
		omm22 := T(1) - m22
		if dif10 <= 0 {
			// x² >= y²
			four_xsq := omm22 - dif10
			inv4x := T(0.5) / s_sqrt(four_xsq)
			return QuatT[T]{four_xsq * inv4x, (m01 + m10) * inv4x, (m02 + m20) * inv4x, (m12 - m21) * inv4x}
		}
		// y² >= x²
		four_ysq := omm22 + dif10
		inv4y := T(0.5) / s_sqrt(four_ysq)
		return QuatT[T]{(m01 + m10) * inv4y, four_ysq * inv4y, (m12 + m21) * inv4y, (m20 - m02) * inv4y}
	}
	// z² + w² >= x² + y²
	sum10 := m11 + m00
	opm22 := T(1) + m22
	if sum10 <= 0 {
		// z² >= w²
		four_zsq := opm22 - sum10
		inv4z := T(0.5) / s_sqrt(four_zsq)
		return QuatT[T]{(m02 + m20) * inv4z, (m12 + m21) * inv4z, four_zsq * inv4z, (m01 - m10) * inv4z}
	}
	// w² >= z²
	four_wsq := opm22 + sum10
	inv4w := T(0.5) / s_sqrt(four_wsq)
	return QuatT[T]{(m12 - m21) * inv4w, (m20 - m02) * inv4w, (m01 - m10) * inv4w, four_wsq * inv4w}
}

// quatt_from_mat3 creates a rotation from a 3×3 rotation matrix.
pub fn quatt_from_mat3[T](m Mat3T[T]) QuatT[T] {
	return quatt_from_rotation_axes[T](m.x_axis, m.y_axis, m.z_axis)
}

// quatt_from_mat4 creates a rotation from the upper 3×3 rotation of a 4×4
// matrix.
pub fn quatt_from_mat4[T](m Mat4T[T]) QuatT[T] {
	return quatt_from_rotation_axes[T](m.x_axis.truncate(), m.y_axis.truncate(), m.z_axis.truncate())
}

// quatt_from_rotation_arc returns the minimal rotation from the unit vector
// `from` to the unit vector `to`, in the plane they span (at most 180°).
pub fn quatt_from_rotation_arc[T](from Vec3T[T], to Vec3T[T]) QuatT[T] {
	$if volery_math_assert ? {
		assert from.is_normalized(), 'from_rotation_arc: from is not normalized'
		assert to.is_normalized(), 'from_rotation_arc: to is not normalized'
	}
	one_minus_eps := T(1) - T(2) * s_epsilon[T]()
	dot := from.dot(to)
	if dot > one_minus_eps {
		// 0° singularity: from ≈ to
		return quatt_identity[T]()
	} else if dot < -one_minus_eps {
		// 180° singularity: from ≈ -to
		return quatt_from_axis_angle[T](from.any_orthonormal_vector(), T(3.14159265358979323846264338327950288))
	}
	c := from.cross(to)
	return QuatT[T]{c.x, c.y, c.z, T(1) + dot}.normalize()
}

// quatt_from_rotation_arc_colinear returns the minimal rotation that makes
// the unit vector `from` colinear with the unit vector `to` (at most 90°).
pub fn quatt_from_rotation_arc_colinear[T](from Vec3T[T], to Vec3T[T]) QuatT[T] {
	if from.dot(to) < 0 {
		return quatt_from_rotation_arc[T](from, to.neg())
	}
	return quatt_from_rotation_arc[T](from, to)
}

// quatt_from_rotation_arc_2d returns the minimal rotation around z from the
// unit vector `from` to the unit vector `to` (at most 180°).
pub fn quatt_from_rotation_arc_2d[T](from Vec2T[T], to Vec2T[T]) QuatT[T] {
	$if volery_math_assert ? {
		assert from.is_normalized(), 'from_rotation_arc_2d: from is not normalized'
		assert to.is_normalized(), 'from_rotation_arc_2d: to is not normalized'
	}
	one_minus_eps := T(1) - T(2) * s_epsilon[T]()
	dot := from.dot(to)
	if dot > one_minus_eps {
		// 0° singularity: from ≈ to
		return quatt_identity[T]()
	} else if dot < -one_minus_eps {
		// 180° singularity: rotation around z by π
		return QuatT[T]{T(0), T(0), T(1), T(0)}
	}
	// the 3D cross product with z = 0
	z := from.x * to.y - to.x * from.y
	w := T(1) + dot
	// the length with x = 0 and y = 0
	len_rcp := T(1) / s_sqrt(z * z + w * w)
	return QuatT[T]{T(0), T(0), z * len_rcp, w * len_rcp}
}

// quatt_look_to_lh creates a left-handed view rotation (+X right, +Y up,
// +Z forward) from the unit `dir` and `up`. glam 0.33.1 deprecates it in
// favour of `camera.lh_look_to_quat`.
pub fn quatt_look_to_lh[T](dir Vec3T[T], up Vec3T[T]) QuatT[T] {
	return quatt_look_to_rh[T](dir.neg(), up)
}

// quatt_look_to_rh creates a right-handed view rotation (+X right, +Y up,
// +Z back) from the unit `dir` and `up`. glam 0.33.1 deprecates it in
// favour of `camera.rh_look_to_quat`.
pub fn quatt_look_to_rh[T](dir Vec3T[T], up Vec3T[T]) QuatT[T] {
	$if volery_math_assert ? {
		assert dir.is_normalized(), 'look_to: dir is not normalized'
		assert up.is_normalized(), 'look_to: up is not normalized'
	}
	f := dir
	s := f.cross(up).normalize()
	u := s.cross(f)
	return quatt_from_rotation_axes[T](Vec3T[T]{s.x, u.x, -f.x}, Vec3T[T]{s.y, u.y, -f.y},
		Vec3T[T]{s.z, u.z, -f.z})
}

// quatt_look_at_lh creates a left-handed view rotation from `eye` toward
// `center` with the unit `up` (deprecated in glam 0.33.1).
pub fn quatt_look_at_lh[T](eye Vec3T[T], center Vec3T[T], up Vec3T[T]) QuatT[T] {
	return quatt_look_to_lh[T]((center - eye).normalize(), up)
}

// quatt_look_at_rh creates a right-handed view rotation from `eye` toward
// `center` with the unit `up` (deprecated in glam 0.33.1).
pub fn quatt_look_at_rh[T](eye Vec3T[T], center Vec3T[T], up Vec3T[T]) QuatT[T] {
	return quatt_look_to_rh[T]((center - eye).normalize(), up)
}

// quatt_sum adds all quaternions in `qs` (glam's `Sum`).
pub fn quatt_sum[T](qs []QuatT[T]) QuatT[T] {
	mut acc := QuatT[T]{}
	for q in qs {
		acc = acc + q
	}
	return acc
}

// quatt_product multiplies all quaternions in `qs` in order (glam's
// `Product`), starting from the identity.
pub fn quatt_product[T](qs []QuatT[T]) QuatT[T] {
	mut acc := quatt_identity[T]()
	for q in qs {
		acc = acc * q
	}
	return acc
}

// --- DQuat constructors and constants ---------------------------------------------

// dquat creates a DQuat from its elements (glam's `dquat`); it is not
// normalized.
pub fn dquat(x f64, y f64, z f64, w f64) DQuat {
	return DQuat{x, y, z, w}
}

// dquat_from_xyzw creates a DQuat from its elements.
pub fn dquat_from_xyzw(x f64, y f64, z f64, w f64) DQuat {
	return DQuat{x, y, z, w}
}

// dquat_from_array creates a DQuat from `[x, y, z, w]`.
pub fn dquat_from_array(a [4]f64) DQuat {
	return quatt_from_array[f64](a)
}

// dquat_from_vec4 creates a DQuat from a DVec4.
pub fn dquat_from_vec4(v DVec4) DQuat {
	return quatt_from_vec4[f64](v)
}

// dquat_from_slice creates a DQuat from the first four elements of `s`.
pub fn dquat_from_slice(s []f64) DQuat {
	return quatt_from_slice[f64](s)
}

// dquat_from_axis_angle creates a DQuat rotation around the unit `axis`.
pub fn dquat_from_axis_angle(axis DVec3, angle f64) DQuat {
	return quatt_from_axis_angle[f64](axis, angle)
}

// dquat_from_scaled_axis creates a DQuat rotation of `v.length()` radians
// around `v.normalize()`.
pub fn dquat_from_scaled_axis(v DVec3) DQuat {
	return quatt_from_scaled_axis[f64](v)
}

// dquat_from_rotation_x creates a DQuat rotation around x.
pub fn dquat_from_rotation_x(angle f64) DQuat {
	return quatt_from_rotation_x[f64](angle)
}

// dquat_from_rotation_y creates a DQuat rotation around y.
pub fn dquat_from_rotation_y(angle f64) DQuat {
	return quatt_from_rotation_y[f64](angle)
}

// dquat_from_rotation_z creates a DQuat rotation around z.
pub fn dquat_from_rotation_z(angle f64) DQuat {
	return quatt_from_rotation_z[f64](angle)
}

// dquat_from_rotation_axes creates a DQuat from rotation-matrix columns.
pub fn dquat_from_rotation_axes(x_axis DVec3, y_axis DVec3, z_axis DVec3) DQuat {
	return quatt_from_rotation_axes[f64](x_axis, y_axis, z_axis)
}

// dquat_from_mat3 creates a DQuat from a DMat3 rotation.
pub fn dquat_from_mat3(m DMat3) DQuat {
	return quatt_from_mat3[f64](m)
}

// dquat_from_mat4 creates a DQuat from the upper 3×3 rotation of a DMat4.
pub fn dquat_from_mat4(m DMat4) DQuat {
	return quatt_from_mat4[f64](m)
}

// dquat_from_rotation_arc returns the minimal DQuat rotation from `from` to `to`.
pub fn dquat_from_rotation_arc(from DVec3, to DVec3) DQuat {
	return quatt_from_rotation_arc[f64](from, to)
}

// dquat_from_rotation_arc_colinear returns the minimal DQuat rotation that
// makes `from` colinear with `to`.
pub fn dquat_from_rotation_arc_colinear(from DVec3, to DVec3) DQuat {
	return quatt_from_rotation_arc_colinear[f64](from, to)
}

// dquat_from_rotation_arc_2d returns the minimal DQuat rotation around z
// from `from` to `to`.
pub fn dquat_from_rotation_arc_2d(from DVec2, to DVec2) DQuat {
	return quatt_from_rotation_arc_2d[f64](from, to)
}

// dquat_look_to_lh creates a left-handed DQuat view rotation.
pub fn dquat_look_to_lh(dir DVec3, up DVec3) DQuat {
	return quatt_look_to_lh[f64](dir, up)
}

// dquat_look_to_rh creates a right-handed DQuat view rotation.
pub fn dquat_look_to_rh(dir DVec3, up DVec3) DQuat {
	return quatt_look_to_rh[f64](dir, up)
}

// dquat_look_at_lh creates a left-handed DQuat view rotation from `eye`
// toward `center`.
pub fn dquat_look_at_lh(eye DVec3, center DVec3, up DVec3) DQuat {
	return quatt_look_at_lh[f64](eye, center, up)
}

// dquat_look_at_rh creates a right-handed DQuat view rotation from `eye`
// toward `center`.
pub fn dquat_look_at_rh(eye DVec3, center DVec3, up DVec3) DQuat {
	return quatt_look_at_rh[f64](eye, center, up)
}

pub const dquat_identity = DQuat{0, 0, 0, 1}
pub const dquat_nan = DQuat{f64_nan, f64_nan, f64_nan, f64_nan}

// --- operators --------------------------------------------------------------------

// + adds element-wise; the sum is not normalized, and is not the combined
// rotation (that is `*`).
pub fn (a QuatT[T]) + (b QuatT[T]) QuatT[T] {
	return QuatT[T]{a.x + b.x, a.y + b.y, a.z + b.z, a.w + b.w}
}

// - subtracts element-wise; the difference is not normalized.
pub fn (a QuatT[T]) - (b QuatT[T]) QuatT[T] {
	return QuatT[T]{a.x - b.x, a.y - b.y, a.z - b.z, a.w - b.w}
}

// * is the quaternion product: for rotations, `b` then `a`.
pub fn (a QuatT[T]) * (b QuatT[T]) QuatT[T] {
	return a.mul_quat(b)
}

// mul_quat is the quaternion product (`a * b`); rounding may leave it
// slightly unnormalized.
pub fn (a QuatT[T]) mul_quat(b QuatT[T]) QuatT[T] {
	x0, y0, z0, w0 := a.x, a.y, a.z, a.w
	x1, y1, z1, w1 := b.x, b.y, b.z, b.w
	return QuatT[T]{w0 * x1 + x0 * w1 + y0 * z1 - z0 * y1, w0 * y1 - x0 * z1 + y0 * w1 + z0 * x1, w0 * z1 +
		x0 * y1 - y0 * x1 + z0 * w1, w0 * w1 - x0 * x1 - y0 * y1 - z0 * z1}
}

// mul_vec3 rotates `v` by this unit quaternion (glam's `q * v`).
pub fn (a QuatT[T]) mul_vec3(v Vec3T[T]) Vec3T[T] {
	$if volery_math_assert ? {
		assert a.is_normalized(), 'mul_vec3: quaternion is not normalized'
	}
	w := a.w
	b := Vec3T[T]{a.x, a.y, a.z}
	b2 := b.dot(b)
	return v.mul_scalar(w * w - b2) + b.mul_scalar(v.dot(b) * T(2)) +
		b.cross(v).mul_scalar(w * T(2))
}

// mul_scalar multiplies every element by `s` (glam's `q * s`); the result is
// not normalized.
pub fn (a QuatT[T]) mul_scalar(s T) QuatT[T] {
	return QuatT[T]{a.x * s, a.y * s, a.z * s, a.w * s}
}

// div_scalar divides every element by `s` (glam's `q / s`).
pub fn (a QuatT[T]) div_scalar(s T) QuatT[T] {
	return QuatT[T]{a.x / s, a.y / s, a.z / s, a.w / s}
}

// neg negates every element (glam's unary `-`: `q * -1`); `-q` is the same
// rotation as `q`.
pub fn (a QuatT[T]) neg() QuatT[T] {
	return a.mul_scalar(T(-1))
}

// --- accessors and conversions ----------------------------------------------------

// to_array returns `[x, y, z, w]`.
pub fn (a QuatT[T]) to_array() [4]T {
	return [a.x, a.y, a.z, a.w]!
}

// to_vec4 returns the elements as a 4D vector (glam's `Vec4::from(q)`).
pub fn (a QuatT[T]) to_vec4() Vec4T[T] {
	return Vec4T[T]{a.x, a.y, a.z, a.w}
}

// xyz returns the vector part (x, y, z).
pub fn (a QuatT[T]) xyz() Vec3T[T] {
	return Vec3T[T]{a.x, a.y, a.z}
}

// write_to_slice writes x, y, z and w to the first four elements of `s`;
// panics if there are fewer, as glam does.
pub fn (a QuatT[T]) write_to_slice(mut s []T) {
	if s.len < 4 {
		panic('write_to_slice: expected at least 4 elements, got ${s.len}')
	}
	s[0] = a.x
	s[1] = a.y
	s[2] = a.z
	s[3] = a.w
}

// to_axis_angle returns the unit rotation axis and the angle in radians;
// near the identity, (+X, 0).
pub fn (a QuatT[T]) to_axis_angle() (Vec3T[T], T) {
	epsilon := T(1.0e-8)
	v := Vec3T[T]{a.x, a.y, a.z}
	length := v.length()
	if length >= epsilon {
		angle := T(2) * s_atan2(length, a.w)
		axis := v.div_scalar(length)
		return axis, angle
	}
	return Vec3T[T]{T(1), T(0), T(0)}, T(0)
}

// to_scaled_axis returns the rotation axis scaled by the angle in radians.
pub fn (a QuatT[T]) to_scaled_axis() Vec3T[T] {
	axis, angle := a.to_axis_angle()
	return axis.mul_scalar(angle)
}

// as_dquat converts to DQuat.
pub fn (a QuatT[T]) as_dquat() DQuat {
	return DQuat{f64(a.x), f64(a.y), f64(a.z), f64(a.w)}
}

// --- maths ------------------------------------------------------------------------

// conjugate negates the vector part; for a unit quaternion that is the
// inverse.
pub fn (a QuatT[T]) conjugate() QuatT[T] {
	return QuatT[T]{-a.x, -a.y, -a.z, a.w}
}

// inverse returns the inverse of this unit quaternion: its conjugate,
// without normalizing (`-d volery_math_assert` checks it is normalized).
pub fn (a QuatT[T]) inverse() QuatT[T] {
	$if volery_math_assert ? {
		assert a.is_normalized(), 'inverse: quaternion is not normalized'
	}
	return a.conjugate()
}

// dot returns the 4D dot product, the cosine of the angle between two
// rotations.
pub fn (a QuatT[T]) dot(b QuatT[T]) T {
	return a.to_vec4().dot(b.to_vec4())
}

// length returns the 4D length.
pub fn (a QuatT[T]) length() T {
	return a.to_vec4().length()
}

// length_squared returns the squared 4D length.
pub fn (a QuatT[T]) length_squared() T {
	return a.to_vec4().length_squared()
}

// length_recip returns `1 / length()`.
pub fn (a QuatT[T]) length_recip() T {
	return a.to_vec4().length_recip()
}

// normalize scales to length 1 (`-d volery_math_assert` checks the result
// is finite).
pub fn (a QuatT[T]) normalize() QuatT[T] {
	return quatt_from_vec4[T](a.to_vec4().normalize())
}

// is_finite reports whether every element is finite.
pub fn (a QuatT[T]) is_finite() bool {
	return a.to_vec4().is_finite()
}

// is_nan reports whether any element is NaN.
pub fn (a QuatT[T]) is_nan() bool {
	return a.to_vec4().is_nan()
}

// is_normalized reports whether the length is 1 (glam's vector threshold:
// the squared length within 2e-4).
pub fn (a QuatT[T]) is_normalized() bool {
	return a.to_vec4().is_normalized()
}

// is_near_identity reports whether this is a rotation near the identity:
// |w| above 1 - 1e-6 for f32 and 1 - 1e-14 for f64 (rtm's
// `quat_near_identity`).
pub fn (a QuatT[T]) is_near_identity() bool {
	$if T is f32 {
		threshold := T(1) - T(1e-6)
		return s_abs(a.w) > threshold
	} $else {
		threshold := T(1) - T(1e-14)
		return s_abs(a.w) > threshold
	}
}

// angle_between returns the angle of the minimal rotation between two unit
// quaternions, in [0, π].
pub fn (a QuatT[T]) angle_between(b QuatT[T]) T {
	$if volery_math_assert ? {
		assert a.is_normalized() && b.is_normalized(), 'angle_between: quaternions are not normalized'
	}
	return s_acos_approx(s_abs(a.dot(b))) * T(2)
}

// rotate_towards rotates toward `b` by at most `max_angle` radians, without
// passing it; a negative `max_angle` rotates away from `b`.
pub fn (a QuatT[T]) rotate_towards(b QuatT[T], max_angle T) QuatT[T] {
	$if volery_math_assert ? {
		assert a.is_normalized() && b.is_normalized(), 'rotate_towards: quaternions are not normalized'
	}
	angle := a.angle_between(b)
	if angle <= T(1e-4) {
		return b
	}
	// Rust's `clamp(-1.0, 1.0)`: NaN stays NaN.
	mut s := max_angle / angle
	if s < T(-1) {
		s = T(-1)
	}
	if s > T(1) {
		s = T(1)
	}
	return a.slerp(b, s)
}

// abs_diff_eq reports whether every element differs by at most `max_abs_diff`.
pub fn (a QuatT[T]) abs_diff_eq(b QuatT[T], max_abs_diff T) bool {
	return a.to_vec4().abs_diff_eq(b.to_vec4(), max_abs_diff)
}

fn (a QuatT[T]) lerp_impl(end QuatT[T], s T) QuatT[T] {
	return (a.mul_scalar(T(1) - s) + end.mul_scalar(s)).normalize()
}

// lerp interpolates linearly toward `end` by `s` and normalizes (not at a
// constant angular speed; see `slerp`). Both must be normalized.
pub fn (a QuatT[T]) lerp(end QuatT[T], s T) QuatT[T] {
	$if volery_math_assert ? {
		assert a.is_normalized() && end.is_normalized(), 'lerp: quaternions are not normalized'
	}
	dot := a.dot(end)
	bias := if dot >= 0 { T(1) } else { T(-1) }
	return a.lerp_impl(end.mul_scalar(bias), s)
}

fn (a QuatT[T]) slerp_impl(end QuatT[T], dot T, s T) QuatT[T] {
	theta := s_acos_approx(dot)
	scale1 := s_sin(theta * (T(1) - s))
	scale2 := s_sin(theta * s)
	theta_sin := s_sin(theta)
	return (a.mul_scalar(scale1) + end.mul_scalar(scale2)).mul_scalar(T(1) / theta_sin)
}

// slerp interpolates spherically toward `end` by `s`, along the shorter
// arc. Both must be normalized.
pub fn (a QuatT[T]) slerp(end QuatT[T], s T) QuatT[T] {
	$if volery_math_assert ? {
		assert a.is_normalized() && end.is_normalized(), 'slerp: quaternions are not normalized'
	}
	mut e := end
	mut dot := a.dot(e)
	if dot < 0 {
		e = e.neg()
		dot = -dot
	}
	dot_threshold := T(1) - s_epsilon[T]()
	if dot > dot_threshold {
		// linear interpolation avoids dividing by zero
		return a.lerp_impl(e, s)
	}
	return a.slerp_impl(e, dot, s)
}

// slerp_long interpolates spherically toward `end` by `s`, keeping the
// rotation direction (the longer arc when the dot product is negative).
pub fn (a QuatT[T]) slerp_long(end QuatT[T], s T) QuatT[T] {
	$if volery_math_assert ? {
		assert a.is_normalized() && end.is_normalized(), 'slerp_long: quaternions are not normalized'
	}
	dot := a.dot(end)
	dot_threshold := T(1) - s_epsilon[T]()
	if s_abs(dot) > dot_threshold {
		return a.lerp_impl(end, s)
	}
	return a.slerp_impl(end, dot, s)
}

// --- formatting -------------------------------------------------------------------

// str formats like glam's `Display`: `[0, 0, 0, 1]`.
pub fn (a QuatT[T]) str() string {
	return a.to_vec4().str()
}

// str formats like glam's `Display`: `[0, 0, 0, 1]`.
pub fn (a DQuat) str() string {
	return QuatT[f64](a).str()
}

// str_prec formats with `digits` decimals (glam's `{:.N}`):
// `[0.00, 0.00, 0.00, 1.00]`.
pub fn (a QuatT[T]) str_prec(digits int) string {
	return a.to_vec4().str_prec(digits)
}
