// 3D affine transforms: glam 0.33's `Affine3` and `DAffine3`
// (src/f32/affine3.rs, src/f64/daffine3.rs; the same arithmetic) as the
// generic `Affine3T[T]`. glam's `Affine3A` is the SIMD-layout type in
// affine3a.v (T4c), with `as_affine3a` and `to_affine3a`; the f32 wrappers that take or return the
// SIMD-layout `Quat` or `Mat4` (`affine3_from_quat`, `affine3_from_mat4`,
// `mat4_from_affine3`, …) are in quat_f32.v and mat4_f32.v (T4b).
// Conventions: math/README.md.
module math

// Affine3T is glam's 3D affine transform (a 3×3 linear part and a
// translation) over f32 or f64; use the aliases `Affine3`, `DAffine3`.
pub struct Affine3T[T] {
pub mut:
	matrix3     Mat3T[T]
	translation Vec3T[T]
}

// Affine3 is glam's `Affine3` (f32, 48 bytes).
pub type Affine3 = Affine3T[f32]

// DAffine3 is glam's `DAffine3` (f64).
pub type DAffine3 = Affine3T[f64]

// --- generic constructors (one per glam associated function) ------------------

// affine3t_identity returns the identity transform (glam's `IDENTITY` and
// `Default`; a V zero value is the zero transform).
pub fn affine3t_identity[T]() Affine3T[T] {
	return Affine3T[T]{mat3t_from_diagonal[T](Vec3T[T]{T(1), T(1), T(1)}), Vec3T[T]{}}
}

// affine3t_from_cols creates a transform from the four columns of its 4×3
// matrix; `w_axis` is the translation.
pub fn affine3t_from_cols[T](x_axis Vec3T[T], y_axis Vec3T[T], z_axis Vec3T[T], w_axis Vec3T[T]) Affine3T[T] {
	return Affine3T[T]{mat3t_from_cols[T](x_axis, y_axis, z_axis), w_axis}
}

// affine3t_from_cols_array creates a transform from twelve elements in
// column-major order.
pub fn affine3t_from_cols_array[T](m [12]T) Affine3T[T] {
	return Affine3T[T]{mat3t_from_cols_array[T]([m[0], m[1], m[2], m[3], m[4], m[5], m[6], m[7],
		m[8]]!), Vec3T[T]{m[9], m[10], m[11]}}
}

// affine3t_from_cols_array_2d creates a transform from four columns.
pub fn affine3t_from_cols_array_2d[T](m [4][3]T) Affine3T[T] {
	return Affine3T[T]{mat3t_from_cols[T](vec3t_from_array3[T](m[0]), vec3t_from_array3[T](m[1]),
		vec3t_from_array3[T](m[2])), vec3t_from_array3[T](m[3])}
}

fn vec3t_from_array3[T](a [3]T) Vec3T[T] {
	return Vec3T[T]{a[0], a[1], a[2]}
}

// affine3t_from_cols_slice creates a transform from the first twelve
// elements of `s` in column-major order; panics if there are fewer, as glam
// does.
pub fn affine3t_from_cols_slice[T](s []T) Affine3T[T] {
	if s.len < 12 {
		panic('from_cols_slice: expected at least 12 elements, got ${s.len}')
	}
	return Affine3T[T]{mat3t_from_cols_slice[T](s[0..9]), Vec3T[T]{s[9], s[10], s[11]}}
}

// affine3t_from_scale creates a transform that scales by `scale`.
pub fn affine3t_from_scale[T](scale Vec3T[T]) Affine3T[T] {
	return Affine3T[T]{mat3t_from_diagonal[T](scale), Vec3T[T]{}}
}

// affine3t_from_quat creates a rotation from the unit quaternion `rotation`.
pub fn affine3t_from_quat[T](rotation QuatT[T]) Affine3T[T] {
	return Affine3T[T]{mat3t_from_quat[T](rotation), Vec3T[T]{}}
}

// affine3t_from_axis_angle creates a rotation of `angle` radians around the
// unit `axis`.
pub fn affine3t_from_axis_angle[T](axis Vec3T[T], angle T) Affine3T[T] {
	return Affine3T[T]{mat3t_from_axis_angle[T](axis, angle), Vec3T[T]{}}
}

// affine3t_from_rotation_x creates a rotation of `angle` radians around x.
pub fn affine3t_from_rotation_x[T](angle T) Affine3T[T] {
	return Affine3T[T]{mat3t_from_rotation_x[T](angle), Vec3T[T]{}}
}

// affine3t_from_rotation_y creates a rotation of `angle` radians around y.
pub fn affine3t_from_rotation_y[T](angle T) Affine3T[T] {
	return Affine3T[T]{mat3t_from_rotation_y[T](angle), Vec3T[T]{}}
}

// affine3t_from_rotation_z creates a rotation of `angle` radians around z.
pub fn affine3t_from_rotation_z[T](angle T) Affine3T[T] {
	return Affine3T[T]{mat3t_from_rotation_z[T](angle), Vec3T[T]{}}
}

// affine3t_from_translation creates a translation.
pub fn affine3t_from_translation[T](translation Vec3T[T]) Affine3T[T] {
	return Affine3T[T]{mat3t_from_diagonal[T](Vec3T[T]{T(1), T(1), T(1)}), translation}
}

// affine3t_from_mat3 creates a transform from the linear part `mat3`
// (rotation, scale, shear) with no translation.
pub fn affine3t_from_mat3[T](mat3 Mat3T[T]) Affine3T[T] {
	return Affine3T[T]{mat3, Vec3T[T]{}}
}

// affine3t_from_mat3_translation creates a transform from a linear part and
// a translation (the linear part applies first).
pub fn affine3t_from_mat3_translation[T](mat3 Mat3T[T], translation Vec3T[T]) Affine3T[T] {
	return Affine3T[T]{mat3, translation}
}

// affine3t_from_scale_rotation_translation creates a transform that
// scales, then rotates by the unit quaternion `rotation`, then translates.
pub fn affine3t_from_scale_rotation_translation[T](scale Vec3T[T], rotation QuatT[T], translation Vec3T[T]) Affine3T[T] {
	r := mat3t_from_quat[T](rotation)
	return Affine3T[T]{mat3t_from_cols[T](r.x_axis.mul_scalar(scale.x), r.y_axis.mul_scalar(scale.y),
		r.z_axis.mul_scalar(scale.z)), translation}
}

// affine3t_from_rotation_translation creates a transform that rotates by
// the unit quaternion `rotation`, then translates.
pub fn affine3t_from_rotation_translation[T](rotation QuatT[T], translation Vec3T[T]) Affine3T[T] {
	return Affine3T[T]{mat3t_from_quat[T](rotation), translation}
}

// affine3t_from_mat4 takes the affine part of `m`, which must be a 3D
// affine transform (its last row is ignored).
pub fn affine3t_from_mat4[T](m Mat4T[T]) Affine3T[T] {
	return Affine3T[T]{mat3t_from_cols[T](m.x_axis.truncate(), m.y_axis.truncate(), m.z_axis.truncate()), m.w_axis.truncate()}
}

// affine3t_look_to_lh creates a left-handed view transform at `eye` facing
// `dir` with `up` (glam 0.33 deprecates it in favour of
// `camera.lh_look_to_affine3`, which expects a unit `dir`; this one
// normalizes `dir`).
pub fn affine3t_look_to_lh[T](eye Vec3T[T], dir Vec3T[T], up Vec3T[T]) Affine3T[T] {
	return affine3t_look_to_rh[T](eye, dir.neg(), up)
}

// affine3t_look_to_rh creates a right-handed view transform at `eye` facing
// `dir` with `up` (deprecated in glam 0.33 in favour of
// `camera.rh_look_to_affine3`).
pub fn affine3t_look_to_rh[T](eye Vec3T[T], dir Vec3T[T], up Vec3T[T]) Affine3T[T] {
	f := dir.normalize()
	s := f.cross(up).normalize()
	u := s.cross(f)
	return Affine3T[T]{mat3t_from_cols[T](Vec3T[T]{s.x, u.x, -f.x}, Vec3T[T]{s.y, u.y, -f.y},
		Vec3T[T]{s.z, u.z, -f.z}), Vec3T[T]{-eye.dot(s), -eye.dot(u), eye.dot(f)}}
}

// affine3t_look_at_lh creates a left-handed view transform at `eye` facing
// `center` with the unit `up` (deprecated in glam 0.33 in favour of
// `camera.lh_look_at_affine3`).
pub fn affine3t_look_at_lh[T](eye Vec3T[T], center Vec3T[T], up Vec3T[T]) Affine3T[T] {
	$if volery_math_assert ? {
		assert up.is_normalized()
	}
	return affine3t_look_to_lh[T](eye, center - eye, up)
}

// affine3t_look_at_rh creates a right-handed view transform at `eye` facing
// `center` with the unit `up` (deprecated in glam 0.33 in favour of
// `camera.rh_look_at_affine3`).
pub fn affine3t_look_at_rh[T](eye Vec3T[T], center Vec3T[T], up Vec3T[T]) Affine3T[T] {
	$if volery_math_assert ? {
		assert up.is_normalized()
	}
	return affine3t_look_to_rh[T](eye, center - eye, up)
}

// affine3t_product multiplies all transforms in `xs` in order, starting
// from the identity (glam's `Product`).
pub fn affine3t_product[T](xs []Affine3T[T]) Affine3T[T] {
	mut acc := affine3t_identity[T]()
	for x in xs {
		acc = acc * x
	}
	return acc
}

// mat4t_from_affine3 converts to a 4×4 matrix (glam's `From<DAffine3> for
// DMat4`).
pub fn mat4t_from_affine3[T](a Affine3T[T]) Mat4T[T] {
	return Mat4T[T]{a.matrix3.x_axis.extend(T(0)), a.matrix3.y_axis.extend(T(0)), a.matrix3.z_axis.extend(T(0)), a.translation.extend(T(1))}
}

// quatt_from_affine3 creates a quaternion from the rotation in `a`'s linear
// part, whose columns must be unit length (glam's `Quat::from_affine3`;
// scale or shear make the result ill-defined).
pub fn quatt_from_affine3[T](a Affine3T[T]) QuatT[T] {
	return quatt_from_rotation_axes[T](a.matrix3.x_axis, a.matrix3.y_axis, a.matrix3.z_axis)
}

// --- Affine3 wrappers (f32 types with a scalar layout only) -------------------

// affine3_from_cols creates an Affine3 from the four columns of its 4×3 matrix.
pub fn affine3_from_cols(x_axis Vec3, y_axis Vec3, z_axis Vec3, w_axis Vec3) Affine3 {
	return affine3t_from_cols[f32](x_axis, y_axis, z_axis, w_axis)
}

// affine3_from_cols_array creates an Affine3 from twelve column-major elements.
pub fn affine3_from_cols_array(m [12]f32) Affine3 {
	return affine3t_from_cols_array[f32](m)
}

// affine3_from_cols_array_2d creates an Affine3 from four columns.
pub fn affine3_from_cols_array_2d(m [4][3]f32) Affine3 {
	return affine3t_from_cols_array_2d[f32](m)
}

// affine3_from_cols_slice creates an Affine3 from the first twelve elements.
pub fn affine3_from_cols_slice(s []f32) Affine3 {
	return affine3t_from_cols_slice[f32](s)
}

// affine3_from_scale creates an Affine3 that scales by `scale`.
pub fn affine3_from_scale(scale Vec3) Affine3 {
	return affine3t_from_scale[f32](scale)
}

// affine3_from_axis_angle creates an Affine3 rotation around the unit `axis`.
pub fn affine3_from_axis_angle(axis Vec3, angle f32) Affine3 {
	return affine3t_from_axis_angle[f32](axis, angle)
}

// affine3_from_rotation_x creates an Affine3 rotation around x.
pub fn affine3_from_rotation_x(angle f32) Affine3 {
	return affine3t_from_rotation_x[f32](angle)
}

// affine3_from_rotation_y creates an Affine3 rotation around y.
pub fn affine3_from_rotation_y(angle f32) Affine3 {
	return affine3t_from_rotation_y[f32](angle)
}

// affine3_from_rotation_z creates an Affine3 rotation around z.
pub fn affine3_from_rotation_z(angle f32) Affine3 {
	return affine3t_from_rotation_z[f32](angle)
}

// affine3_from_translation creates an Affine3 translation.
pub fn affine3_from_translation(translation Vec3) Affine3 {
	return affine3t_from_translation[f32](translation)
}

// affine3_from_mat3 creates an Affine3 from a linear part.
pub fn affine3_from_mat3(mat3 Mat3) Affine3 {
	return affine3t_from_mat3[f32](mat3)
}

// affine3_from_mat3_translation creates an Affine3 from a linear part and a
// translation.
pub fn affine3_from_mat3_translation(mat3 Mat3, translation Vec3) Affine3 {
	return affine3t_from_mat3_translation[f32](mat3, translation)
}

// affine3_look_to_lh creates a left-handed Affine3 view transform (deprecated
// in glam 0.33; see `affine3t_look_to_lh`).
pub fn affine3_look_to_lh(eye Vec3, dir Vec3, up Vec3) Affine3 {
	return affine3t_look_to_lh[f32](eye, dir, up)
}

// affine3_look_to_rh creates a right-handed Affine3 view transform (deprecated
// in glam 0.33).
pub fn affine3_look_to_rh(eye Vec3, dir Vec3, up Vec3) Affine3 {
	return affine3t_look_to_rh[f32](eye, dir, up)
}

// affine3_look_at_lh creates a left-handed Affine3 view transform (deprecated
// in glam 0.33).
pub fn affine3_look_at_lh(eye Vec3, center Vec3, up Vec3) Affine3 {
	return affine3t_look_at_lh[f32](eye, center, up)
}

// affine3_look_at_rh creates a right-handed Affine3 view transform (deprecated
// in glam 0.33).
pub fn affine3_look_at_rh(eye Vec3, center Vec3, up Vec3) Affine3 {
	return affine3t_look_at_rh[f32](eye, center, up)
}

// --- DAffine3 wrappers -------------------------------------------------------------

// daffine3_from_cols creates a DAffine3 from the four columns of its 4×3 matrix.
pub fn daffine3_from_cols(x_axis DVec3, y_axis DVec3, z_axis DVec3, w_axis DVec3) DAffine3 {
	return affine3t_from_cols[f64](x_axis, y_axis, z_axis, w_axis)
}

// daffine3_from_cols_array creates a DAffine3 from twelve column-major elements.
pub fn daffine3_from_cols_array(m [12]f64) DAffine3 {
	return affine3t_from_cols_array[f64](m)
}

// daffine3_from_cols_array_2d creates a DAffine3 from four columns.
pub fn daffine3_from_cols_array_2d(m [4][3]f64) DAffine3 {
	return affine3t_from_cols_array_2d[f64](m)
}

// daffine3_from_cols_slice creates a DAffine3 from the first twelve elements.
pub fn daffine3_from_cols_slice(s []f64) DAffine3 {
	return affine3t_from_cols_slice[f64](s)
}

// daffine3_from_scale creates a DAffine3 that scales by `scale`.
pub fn daffine3_from_scale(scale DVec3) DAffine3 {
	return affine3t_from_scale[f64](scale)
}

// daffine3_from_quat creates a DAffine3 rotation from a unit quaternion.
pub fn daffine3_from_quat(rotation DQuat) DAffine3 {
	return affine3t_from_quat[f64](rotation)
}

// daffine3_from_axis_angle creates a DAffine3 rotation around the unit `axis`.
pub fn daffine3_from_axis_angle(axis DVec3, angle f64) DAffine3 {
	return affine3t_from_axis_angle[f64](axis, angle)
}

// daffine3_from_rotation_x creates a DAffine3 rotation around x.
pub fn daffine3_from_rotation_x(angle f64) DAffine3 {
	return affine3t_from_rotation_x[f64](angle)
}

// daffine3_from_rotation_y creates a DAffine3 rotation around y.
pub fn daffine3_from_rotation_y(angle f64) DAffine3 {
	return affine3t_from_rotation_y[f64](angle)
}

// daffine3_from_rotation_z creates a DAffine3 rotation around z.
pub fn daffine3_from_rotation_z(angle f64) DAffine3 {
	return affine3t_from_rotation_z[f64](angle)
}

// daffine3_from_translation creates a DAffine3 translation.
pub fn daffine3_from_translation(translation DVec3) DAffine3 {
	return affine3t_from_translation[f64](translation)
}

// daffine3_from_mat3 creates a DAffine3 from a linear part.
pub fn daffine3_from_mat3(mat3 DMat3) DAffine3 {
	return affine3t_from_mat3[f64](mat3)
}

// daffine3_from_mat3_translation creates a DAffine3 from a linear part and a
// translation.
pub fn daffine3_from_mat3_translation(mat3 DMat3, translation DVec3) DAffine3 {
	return affine3t_from_mat3_translation[f64](mat3, translation)
}

// daffine3_from_scale_rotation_translation creates a DAffine3 that scales,
// rotates, then translates.
pub fn daffine3_from_scale_rotation_translation(scale DVec3, rotation DQuat, translation DVec3) DAffine3 {
	return affine3t_from_scale_rotation_translation[f64](scale, rotation, translation)
}

// daffine3_from_rotation_translation creates a DAffine3 that rotates, then
// translates.
pub fn daffine3_from_rotation_translation(rotation DQuat, translation DVec3) DAffine3 {
	return affine3t_from_rotation_translation[f64](rotation, translation)
}

// daffine3_from_mat4 takes the affine part of a DMat4.
pub fn daffine3_from_mat4(m DMat4) DAffine3 {
	return affine3t_from_mat4[f64](m)
}

// daffine3_look_to_lh creates a left-handed DAffine3 view transform
// (deprecated in glam 0.33; see `affine3t_look_to_lh`).
pub fn daffine3_look_to_lh(eye DVec3, dir DVec3, up DVec3) DAffine3 {
	return affine3t_look_to_lh[f64](eye, dir, up)
}

// daffine3_look_to_rh creates a right-handed DAffine3 view transform
// (deprecated in glam 0.33).
pub fn daffine3_look_to_rh(eye DVec3, dir DVec3, up DVec3) DAffine3 {
	return affine3t_look_to_rh[f64](eye, dir, up)
}

// daffine3_look_at_lh creates a left-handed DAffine3 view transform
// (deprecated in glam 0.33).
pub fn daffine3_look_at_lh(eye DVec3, center DVec3, up DVec3) DAffine3 {
	return affine3t_look_at_lh[f64](eye, center, up)
}

// daffine3_look_at_rh creates a right-handed DAffine3 view transform
// (deprecated in glam 0.33).
pub fn daffine3_look_at_rh(eye DVec3, center DVec3, up DVec3) DAffine3 {
	return affine3t_look_at_rh[f64](eye, center, up)
}

// dmat4_from_affine3 converts a DAffine3 to a DMat4.
pub fn dmat4_from_affine3(a DAffine3) DMat4 {
	return mat4t_from_affine3[f64](a)
}

// dquat_from_affine3 creates a DQuat from the rotation in a DAffine3.
pub fn dquat_from_affine3(a DAffine3) DQuat {
	return quatt_from_affine3[f64](a)
}

pub const affine3_zero = Affine3{mat3_zero, vec3_zero}
pub const affine3_identity = Affine3{mat3_identity, vec3_zero}
pub const affine3_nan = Affine3{mat3_nan, vec3_nan}

pub const daffine3_zero = DAffine3{dmat3_zero, dvec3_zero}
pub const daffine3_identity = DAffine3{dmat3_identity, dvec3_zero}
pub const daffine3_nan = DAffine3{dmat3_nan, dvec3_nan}

// --- operators ------------------------------------------------------------------

// * composes two transforms: `a * b` applies `b` first, then `a`.
pub fn (a Affine3T[T]) * (b Affine3T[T]) Affine3T[T] {
	return Affine3T[T]{a.matrix3 * b.matrix3, a.matrix3.mul_vec3(b.translation) + a.translation}
}

// mul_mat4 is glam's `Affine3 * Mat4`: the transform as a 4×4 matrix times `m`.
pub fn (a Affine3T[T]) mul_mat4(m Mat4T[T]) Mat4T[T] {
	return mat4t_from_affine3[T](a) * m
}

// mul_affine3 is glam's `Mat4 * Affine3`: the matrix times the transform as
// a 4×4 matrix.
pub fn (m Mat4T[T]) mul_affine3(a Affine3T[T]) Mat4T[T] {
	return m * mat4t_from_affine3[T](a)
}

// --- accessors (glam's `Deref` to `Cols4`) ----------------------------------------

// x_axis returns the first column of the 4×3 matrix (glam's `a.x_axis`
// through `Deref`); write through `matrix3.x_axis`.
pub fn (a Affine3T[T]) x_axis() Vec3T[T] {
	return a.matrix3.x_axis
}

// y_axis returns the second column (glam's `a.y_axis`).
pub fn (a Affine3T[T]) y_axis() Vec3T[T] {
	return a.matrix3.y_axis
}

// z_axis returns the third column (glam's `a.z_axis`).
pub fn (a Affine3T[T]) z_axis() Vec3T[T] {
	return a.matrix3.z_axis
}

// w_axis returns the fourth column, the translation (glam's `a.w_axis`).
pub fn (a Affine3T[T]) w_axis() Vec3T[T] {
	return a.translation
}

// --- methods ------------------------------------------------------------------------

// to_cols_array returns the twelve elements in column-major order.
pub fn (a Affine3T[T]) to_cols_array() [12]T {
	x := a.matrix3.x_axis
	y := a.matrix3.y_axis
	z := a.matrix3.z_axis
	w := a.translation
	return [x.x, x.y, x.z, y.x, y.y, y.z, z.x, z.y, z.z, w.x, w.y, w.z]!
}

// to_cols_array_2d returns the four columns.
pub fn (a Affine3T[T]) to_cols_array_2d() [4][3]T {
	return [a.matrix3.x_axis.to_array(), a.matrix3.y_axis.to_array(), a.matrix3.z_axis.to_array(),
		a.translation.to_array()]!
}

// write_cols_to_slice writes the twelve elements in column-major order to
// the start of `s`; panics if it is shorter, as glam does.
pub fn (a Affine3T[T]) write_cols_to_slice(mut s []T) {
	if s.len < 12 {
		panic('write_cols_to_slice: expected at least 12 elements, got ${s.len}')
	}
	c := a.to_cols_array()
	for i in 0 .. 12 {
		s[i] = c[i]
	}
}

// to_scale_rotation_translation extracts the scale, rotation and
// translation. The determinant must be non-zero (`-d volery_math_assert`
// checks); a negative determinant gives a negative x scale.
pub fn (a Affine3T[T]) to_scale_rotation_translation() (Vec3T[T], QuatT[T], Vec3T[T]) {
	det := a.matrix3.determinant()
	$if volery_math_assert ? {
		assert det != 0, 'to_scale_rotation_translation: determinant is zero'
	}
	scale := Vec3T[T]{a.matrix3.x_axis.length() * s_signum(det), a.matrix3.y_axis.length(), a.matrix3.z_axis.length()}
	$if volery_math_assert ? {
		assert scale.cmpne(Vec3T[T]{}).all(), 'to_scale_rotation_translation: zero scale'
	}
	inv_scale := scale.recip()
	rotation := quatt_from_mat3[T](mat3t_from_cols[T](a.matrix3.x_axis.mul_scalar(inv_scale.x),
		a.matrix3.y_axis.mul_scalar(inv_scale.y), a.matrix3.z_axis.mul_scalar(inv_scale.z)))
	return scale, rotation, a.translation
}

// transform_point3 transforms the point `p` (linear part, then translation).
pub fn (a Affine3T[T]) transform_point3(p Vec3T[T]) Vec3T[T] {
	return a.matrix3.x_axis.mul_scalar(p.x) + a.matrix3.y_axis.mul_scalar(p.y) +
		a.matrix3.z_axis.mul_scalar(p.z) + a.translation
}

// transform_vector3 transforms the vector `v` (linear part only).
pub fn (a Affine3T[T]) transform_vector3(v Vec3T[T]) Vec3T[T] {
	return a.matrix3.x_axis.mul_scalar(v.x) + a.matrix3.y_axis.mul_scalar(v.y) +
		a.matrix3.z_axis.mul_scalar(v.z)
}

// is_finite reports whether every element is finite.
pub fn (a Affine3T[T]) is_finite() bool {
	return a.matrix3.is_finite() && a.translation.is_finite()
}

// is_nan reports whether any element is NaN.
pub fn (a Affine3T[T]) is_nan() bool {
	return a.matrix3.is_nan() || a.translation.is_nan()
}

// abs_diff_eq reports whether every element differs from `b`'s by at most
// `max_abs_diff`.
pub fn (a Affine3T[T]) abs_diff_eq(b Affine3T[T], max_abs_diff T) bool {
	return a.matrix3.abs_diff_eq(b.matrix3, max_abs_diff)
		&& a.translation.abs_diff_eq(b.translation, max_abs_diff)
}

// inverse returns the inverse transform; the linear part must be
// invertible (`-d volery_math_assert` checks, as `Mat3T.inverse` does).
pub fn (a Affine3T[T]) inverse() Affine3T[T] {
	matrix3 := a.matrix3.inverse()
	// Transform the negated translation by the inverse linear part.
	translation := matrix3.mul_vec3(a.translation).neg()
	return Affine3T[T]{matrix3, translation}
}

// as_affine3 converts to Affine3.
pub fn (a Affine3T[T]) as_affine3() Affine3 {
	return Affine3{a.matrix3.as_mat3(), a.translation.as_vec3()}
}

// as_daffine3 converts to DAffine3.
pub fn (a Affine3T[T]) as_daffine3() DAffine3 {
	return DAffine3{a.matrix3.as_dmat3(), a.translation.as_dvec3()}
}

// --- formatting -------------------------------------------------------------------

// str formats like glam's `Display`, one bracket per column:
// `[[1, 2, 3], [4, 5, 6], [7, 8, 9], [10, 11, 12]]`.
pub fn (a Affine3T[T]) str() string {
	return '[${a.matrix3.x_axis.str()}, ${a.matrix3.y_axis.str()}, ${a.matrix3.z_axis.str()}, ${a.translation.str()}]'
}

// str formats like glam's `Display`: `[[1, 2, 3], [4, 5, 6], [7, 8, 9], [10, 11, 12]]`.
pub fn (a Affine3) str() string {
	return Affine3T[f32](a).str()
}

// str formats like glam's `Display`: `[[1, 2, 3], [4, 5, 6], [7, 8, 9], [10, 11, 12]]`.
pub fn (a DAffine3) str() string {
	return Affine3T[f64](a).str()
}

// str_prec formats with `digits` decimals (glam's `{:.N}`).
pub fn (a Affine3T[T]) str_prec(digits int) string {
	return '[${a.matrix3.x_axis.str_prec(digits)}, ${a.matrix3.y_axis.str_prec(digits)}, ${a.matrix3.z_axis.str_prec(digits)}, ${a.translation.str_prec(digits)}]'
}
