// glam 0.33's f32 `Quat` (src/f32/scalar/quat.rs for the maths): a unit
// quaternion of f32 with glam's SIMD layout, 16 bytes and 16-byte aligned.
// The methods forward to `QuatT[f32]` through by-value conversions, so the
// maths has one source (README, T4 convention). The constructor wrappers
// mirror the `dquat_*` ones and the methods below the marker are generated
// from quat.v's and euler.v's signatures (README, T4b).
module math

// Quat is glam's 16-byte-aligned f32 quaternion.
@[aligned: 16]
pub struct Quat {
pub mut:
	x f32
	y f32
	z f32
	w f32
}

fn (a Quat) t() QuatT[f32] {
	return QuatT[f32]{a.x, a.y, a.z, a.w}
}

fn quat_from_t(q QuatT[f32]) Quat {
	return Quat{q.x, q.y, q.z, q.w}
}

// to_quatt converts to the generic `QuatT[f32]`, for generic code and the
// camera module; `QuatT[f32].as_quat()` converts back.
pub fn (a Quat) to_quatt() QuatT[f32] {
	return a.t()
}

// as_quat converts to the SIMD-layout f32 Quat (glam's `DQuat::as_quat`).
pub fn (a QuatT[T]) as_quat() Quat {
	return Quat{s_as[T, f32](a.x), s_as[T, f32](a.y), s_as[T, f32](a.z), s_as[T, f32](a.w)}
}

// --- constructors (module-level, as for every type) ------------------------

// quat creates a Quat from its elements; it is not normalized (glam's
// `Quat::from_xyzw`).
pub fn quat(x f32, y f32, z f32, w f32) Quat {
	return Quat{x, y, z, w}
}

// quat_from_xyzw creates a Quat from its elements; it is not normalized.
pub fn quat_from_xyzw(x f32, y f32, z f32, w f32) Quat {
	return Quat{x, y, z, w}
}

// quat_from_mat3a creates a rotation from the rotation matrix `m` (glam's
// `Quat::from_mat3a`).
pub fn quat_from_mat3a(m Mat3A) Quat {
	return quat_from_t(quatt_from_mat3[f32](m.t()))
}

// quat_sum adds all quaternions in `qs` (glam's `Sum`).
pub fn quat_sum(qs []Quat) Quat {
	mut acc := Quat{}
	for q in qs {
		acc = acc + q
	}
	return acc
}

// quat_product multiplies all quaternions in `qs` in order (glam's `Product`).
pub fn quat_product(qs []Quat) Quat {
	mut acc := quat_identity
	for q in qs {
		acc = acc * q
	}
	return acc
}

// mat3_from_quat creates a Mat3 rotation from a unit Quat (glam's `Mat3::from_quat`).
pub fn mat3_from_quat(rotation Quat) Mat3 {
	return mat3t_from_quat[f32](rotation.t())
}

// affine3_from_quat creates an Affine3 rotation from a unit Quat.
pub fn affine3_from_quat(rotation Quat) Affine3 {
	return affine3t_from_quat[f32](rotation.t())
}

// affine3_from_rotation_translation creates an Affine3 from a unit Quat and a
// translation.
pub fn affine3_from_rotation_translation(rotation Quat, translation Vec3) Affine3 {
	return affine3t_from_rotation_translation[f32](rotation.t(), translation)
}

// affine3_from_scale_rotation_translation creates an Affine3 from scale, a
// unit Quat and a translation.
pub fn affine3_from_scale_rotation_translation(scale Vec3, rotation Quat, translation Vec3) Affine3 {
	return affine3t_from_scale_rotation_translation[f32](scale, rotation.t(), translation)
}

// --- constants -----------------------------------------------------------------

pub const quat_identity = Quat{0, 0, 0, 1}
pub const quat_nan = Quat{f32_nan, f32_nan, f32_nan, f32_nan}

// --- methods whose types differ from QuatT's -----------------------------------

// mul_vec3a rotates a Vec3A by this unit quaternion (glam's `q * v`).
pub fn (a Quat) mul_vec3a(v Vec3A) Vec3A {
	return vec3a_from_t(a.t().mul_vec3(v.t()))
}

// str formats like glam's `Display`: `[x, y, z, w]`.
pub fn (a Quat) str() string {
	return a.t().str()
}

// --- constructor wrappers (mirroring the dquat_* ones) ---------------------------

// quat_from_array creates a Quat from `[x, y, z, w]`.
pub fn quat_from_array(a [4]f32) Quat {
	return quat_from_t(quatt_from_array[f32](a))
}

// quat_from_vec4 creates a Quat from a DVec4.
pub fn quat_from_vec4(v Vec4) Quat {
	return quat_from_t(quatt_from_vec4[f32](v.t()))
}

// quat_from_slice creates a Quat from the first four elements of `s`.
pub fn quat_from_slice(s []f32) Quat {
	return quat_from_t(quatt_from_slice[f32](s))
}

// quat_from_axis_angle creates a Quat rotation around the unit `axis`.
pub fn quat_from_axis_angle(axis Vec3, angle f32) Quat {
	return quat_from_t(quatt_from_axis_angle[f32](axis, angle))
}

// quat_from_scaled_axis creates a Quat rotation of `v.length()` radians
// around `v.normalize()`.
pub fn quat_from_scaled_axis(v Vec3) Quat {
	return quat_from_t(quatt_from_scaled_axis[f32](v))
}

// quat_from_rotation_x creates a Quat rotation around x.
pub fn quat_from_rotation_x(angle f32) Quat {
	return quat_from_t(quatt_from_rotation_x[f32](angle))
}

// quat_from_rotation_y creates a Quat rotation around y.
pub fn quat_from_rotation_y(angle f32) Quat {
	return quat_from_t(quatt_from_rotation_y[f32](angle))
}

// quat_from_rotation_z creates a Quat rotation around z.
pub fn quat_from_rotation_z(angle f32) Quat {
	return quat_from_t(quatt_from_rotation_z[f32](angle))
}

// quat_from_rotation_axes creates a Quat from rotation-matrix columns.
pub fn quat_from_rotation_axes(x_axis Vec3, y_axis Vec3, z_axis Vec3) Quat {
	return quat_from_t(quatt_from_rotation_axes[f32](x_axis, y_axis, z_axis))
}

// quat_from_mat3 creates a Quat from a DMat3 rotation.
pub fn quat_from_mat3(m Mat3) Quat {
	return quat_from_t(quatt_from_mat3[f32](m))
}

// quat_from_mat4 creates a Quat from the upper 3×3 rotation of a DMat4.
pub fn quat_from_mat4(m Mat4) Quat {
	return quat_from_t(quatt_from_mat4[f32](m.t()))
}

// quat_from_rotation_arc returns the minimal Quat rotation from `from` to `to`.
pub fn quat_from_rotation_arc(from Vec3, to Vec3) Quat {
	return quat_from_t(quatt_from_rotation_arc[f32](from, to))
}

// quat_from_rotation_arc_colinear returns the minimal Quat rotation that
// makes `from` colinear with `to`.
pub fn quat_from_rotation_arc_colinear(from Vec3, to Vec3) Quat {
	return quat_from_t(quatt_from_rotation_arc_colinear[f32](from, to))
}

// quat_from_rotation_arc_2d returns the minimal Quat rotation around z
// from `from` to `to`.
pub fn quat_from_rotation_arc_2d(from Vec2, to Vec2) Quat {
	return quat_from_t(quatt_from_rotation_arc_2d[f32](from, to))
}

// quat_look_to_lh creates a left-handed Quat view rotation.
pub fn quat_look_to_lh(dir Vec3, up Vec3) Quat {
	return quat_from_t(quatt_look_to_lh[f32](dir, up))
}

// quat_look_to_rh creates a right-handed Quat view rotation.
pub fn quat_look_to_rh(dir Vec3, up Vec3) Quat {
	return quat_from_t(quatt_look_to_rh[f32](dir, up))
}

// quat_look_at_lh creates a left-handed Quat view rotation from `eye`
// toward `center`.
pub fn quat_look_at_lh(eye Vec3, center Vec3, up Vec3) Quat {
	return quat_from_t(quatt_look_at_lh[f32](eye, center, up))
}

// quat_look_at_rh creates a right-handed Quat view rotation from `eye`
// toward `center`.
pub fn quat_look_at_rh(eye Vec3, center Vec3, up Vec3) Quat {
	return quat_from_t(quatt_look_at_rh[f32](eye, center, up))
}

// quat_from_euler creates a Quat rotation from Euler angles in radians.
pub fn quat_from_euler(order EulerRot, a f32, b f32, c f32) Quat {
	return quat_from_t(quatt_from_euler[f32](order, a, b, c))
}

// quat_from_affine3 creates a Quat from the rotation in a DAffine3.
pub fn quat_from_affine3(a Affine3) Quat {
	return quat_from_t(quatt_from_affine3[f32](a))
}

// --- generated: forwarding to QuatT[f32] -----------------------------------------

// + adds element-wise; the sum is not normalized, and is not the combined
// rotation (that is `*`).
pub fn (a Quat) + (b Quat) Quat {
	return quat_from_t(a.t() + b.t())
}

// - subtracts element-wise; the difference is not normalized.
pub fn (a Quat) - (b Quat) Quat {
	return quat_from_t(a.t() - b.t())
}

// * is the quaternion product: for rotations, `b` then `a`.
pub fn (a Quat) * (b Quat) Quat {
	return quat_from_t(a.t() * b.t())
}

// mul_quat is the quaternion product (`a * b`); rounding may leave it
// slightly unnormalized.
pub fn (a Quat) mul_quat(b Quat) Quat {
	return quat_from_t(a.t().mul_quat(b.t()))
}

// mul_vec3 rotates `v` by this unit quaternion (glam's `q * v`).
pub fn (a Quat) mul_vec3(v Vec3) Vec3 {
	return a.t().mul_vec3(v)
}

// mul_scalar multiplies every element by `s` (glam's `q * s`); the result is
// not normalized.
pub fn (a Quat) mul_scalar(s f32) Quat {
	return quat_from_t(a.t().mul_scalar(s))
}

// div_scalar divides every element by `s` (glam's `q / s`).
pub fn (a Quat) div_scalar(s f32) Quat {
	return quat_from_t(a.t().div_scalar(s))
}

// neg negates every element (glam's unary `-`: `q * -1`); `-q` is the same
// rotation as `q`.
pub fn (a Quat) neg() Quat {
	return quat_from_t(a.t().neg())
}

// to_array returns `[x, y, z, w]`.
pub fn (a Quat) to_array() [4]f32 {
	return a.t().to_array()
}

// to_vec4 returns the elements as a 4D vector (glam's `Vec4::from(q)`).
pub fn (a Quat) to_vec4() Vec4 {
	return vec4_from_t(a.t().to_vec4())
}

// xyz returns the vector part (x, y, z).
pub fn (a Quat) xyz() Vec3 {
	return a.t().xyz()
}

// write_to_slice writes x, y, z and w to the first four elements of `s`;
// panics if there are fewer, as glam does.
pub fn (a Quat) write_to_slice(mut s []f32) {
	a.t().write_to_slice(mut s)
}

// to_axis_angle returns the unit rotation axis and the angle in radians;
// near the identity, (+X, 0).
pub fn (a Quat) to_axis_angle() (Vec3, f32) {
	return a.t().to_axis_angle()
}

// to_scaled_axis returns the rotation axis scaled by the angle in radians.
pub fn (a Quat) to_scaled_axis() Vec3 {
	return a.t().to_scaled_axis()
}

// as_dquat converts to DQuat.
pub fn (a Quat) as_dquat() DQuat {
	return a.t().as_dquat()
}

// conjugate negates the vector part; for a unit quaternion that is the
// inverse.
pub fn (a Quat) conjugate() Quat {
	return quat_from_t(a.t().conjugate())
}

// inverse returns the inverse of this unit quaternion: its conjugate,
// without normalizing (`-d volery_math_assert` checks it is normalized).
pub fn (a Quat) inverse() Quat {
	return quat_from_t(a.t().inverse())
}

// dot returns the 4D dot product, the cosine of the angle between two
// rotations.
pub fn (a Quat) dot(b Quat) f32 {
	return a.t().dot(b.t())
}

// length returns the 4D length.
pub fn (a Quat) length() f32 {
	return a.t().length()
}

// length_squared returns the squared 4D length.
pub fn (a Quat) length_squared() f32 {
	return a.t().length_squared()
}

// length_recip returns `1 / length()`.
pub fn (a Quat) length_recip() f32 {
	return a.t().length_recip()
}

// normalize scales to length 1 (`-d volery_math_assert` checks the result
// is finite).
pub fn (a Quat) normalize() Quat {
	return quat_from_t(a.t().normalize())
}

// is_finite reports whether every element is finite.
pub fn (a Quat) is_finite() bool {
	return a.t().is_finite()
}

// is_nan reports whether any element is NaN.
pub fn (a Quat) is_nan() bool {
	return a.t().is_nan()
}

// is_normalized reports whether the length is 1 (glam's vector threshold:
// the squared length within 2e-4).
pub fn (a Quat) is_normalized() bool {
	return a.t().is_normalized()
}

// is_near_identity reports whether this is a rotation near the identity:
// |w| above 1 - 1e-6 for f32 and 1 - 1e-14 for f64 (rtm's
// `quat_near_identity`).
pub fn (a Quat) is_near_identity() bool {
	return a.t().is_near_identity()
}

// angle_between returns the angle of the minimal rotation between two unit
// quaternions, in [0, π].
pub fn (a Quat) angle_between(b Quat) f32 {
	return a.t().angle_between(b.t())
}

// rotate_towards rotates toward `b` by at most `max_angle` radians, without
// passing it; a negative `max_angle` rotates away from `b`.
pub fn (a Quat) rotate_towards(b Quat, max_angle f32) Quat {
	return quat_from_t(a.t().rotate_towards(b.t(), max_angle))
}

// abs_diff_eq reports whether every element differs by at most `max_abs_diff`.
pub fn (a Quat) abs_diff_eq(b Quat, max_abs_diff f32) bool {
	return a.t().abs_diff_eq(b.t(), max_abs_diff)
}

// lerp interpolates linearly toward `end` by `s` and normalizes (not at a
// constant angular speed; see `slerp`). Both must be normalized.
pub fn (a Quat) lerp(end Quat, s f32) Quat {
	return quat_from_t(a.t().lerp(end.t(), s))
}

// slerp interpolates spherically toward `end` by `s`, along the shorter
// arc. Both must be normalized.
pub fn (a Quat) slerp(end Quat, s f32) Quat {
	return quat_from_t(a.t().slerp(end.t(), s))
}

// slerp_long interpolates spherically toward `end` by `s`, keeping the
// rotation direction (the longer arc when the dot product is negative).
pub fn (a Quat) slerp_long(end Quat, s f32) Quat {
	return quat_from_t(a.t().slerp_long(end.t(), s))
}

// str_prec formats with `digits` decimals (glam's `{:.N}`):
// `[0.00, 0.00, 0.00, 1.00]`.
pub fn (a Quat) str_prec(digits int) string {
	return a.t().str_prec(digits)
}

// to_euler returns the Euler angles (in radians) of this unit quaternion
// for the sequence `order` (through `Mat3T`, as glam does).
pub fn (q Quat) to_euler(order EulerRot) (f32, f32, f32) {
	return q.t().to_euler(order)
}
