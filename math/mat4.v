// 4×4 matrices: glam 0.33's `DMat4` (src/f64/dmat4.rs) and the scalar-math
// f32 `Mat4` (src/f32/scalar/mat4.rs; the two have the same operation order)
// as the generic `Mat4T[T]`. Column-major; conventions: math/README.md. glam's
// f32 `Mat4` is a SIMD-layout type (T4b) built on `Mat4T[f32]`, so there is
// no `Mat4` alias yet. Euler-angle conversions are in euler.v; `Affine3T`
// conversions (`mat4t_from_affine3`, `mul_affine3`) in affine3.v; `Vec3A` /
// `Mat3A` interop arrives in T4b. glam's non-deprecated view and projection
// constructors are the `volery.math.camera` module.
module math

// Mat4T is glam's column-major 4×4 matrix over f32 or f64; use the alias
// `DMat4` (glam's f32 `Mat4` is the SIMD-layout type, T4b).
pub struct Mat4T[T] {
pub mut:
	x_axis Vec4T[T]
	y_axis Vec4T[T]
	z_axis Vec4T[T]
	w_axis Vec4T[T]
}

// DMat4 is glam's `DMat4` (f64).
pub type DMat4 = Mat4T[f64]

// --- generic constructors (one per glam associated function) ------------------

// mat4t_from_cols creates a matrix from four column vectors.
pub fn mat4t_from_cols[T](x_axis Vec4T[T], y_axis Vec4T[T], z_axis Vec4T[T], w_axis Vec4T[T]) Mat4T[T] {
	return Mat4T[T]{x_axis, y_axis, z_axis, w_axis}
}

// mat4t_new creates a matrix from its elements in column-major order
// (glam's private `new`).
fn mat4t_new[T](m00 T, m01 T, m02 T, m03 T, m10 T, m11 T, m12 T, m13 T, m20 T, m21 T, m22 T, m23 T, m30 T, m31 T, m32 T, m33 T) Mat4T[T] {
	return Mat4T[T]{Vec4T[T]{m00, m01, m02, m03}, Vec4T[T]{m10, m11, m12, m13}, Vec4T[T]{m20, m21, m22, m23}, Vec4T[T]{m30, m31, m32, m33}}
}

// mat4t_from_rows creates a matrix from four row vectors.
pub fn mat4t_from_rows[T](row0 Vec4T[T], row1 Vec4T[T], row2 Vec4T[T], row3 Vec4T[T]) Mat4T[T] {
	return mat4t_new[T](row0.x, row1.x, row2.x, row3.x, row0.y, row1.y, row2.y, row3.y,
		row0.z, row1.z, row2.z, row3.z, row0.w, row1.w, row2.w, row3.w)
}

// mat4t_from_cols_array creates a matrix from 16 elements in column-major order.
pub fn mat4t_from_cols_array[T](m [16]T) Mat4T[T] {
	return mat4t_new[T](m[0], m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8], m[9], m[10],
		m[11], m[12], m[13], m[14], m[15])
}

// mat4t_from_cols_array_2d creates a matrix from four column arrays.
pub fn mat4t_from_cols_array_2d[T](m [4][4]T) Mat4T[T] {
	return Mat4T[T]{Vec4T[T]{m[0][0], m[0][1], m[0][2], m[0][3]}, Vec4T[T]{m[1][0], m[1][1], m[1][2], m[1][3]}, Vec4T[T]{m[2][0], m[2][1], m[2][2], m[2][3]}, Vec4T[T]{m[3][0], m[3][1], m[3][2], m[3][3]}}
}

// mat4t_from_rows_array creates a matrix from 16 elements in row-major order.
pub fn mat4t_from_rows_array[T](m [16]T) Mat4T[T] {
	return mat4t_new[T](m[0], m[4], m[8], m[12], m[1], m[5], m[9], m[13], m[2], m[6], m[10],
		m[14], m[3], m[7], m[11], m[15])
}

// mat4t_from_diagonal creates a matrix with `diagonal` on the diagonal and
// zeros elsewhere (a scale).
pub fn mat4t_from_diagonal[T](diagonal Vec4T[T]) Mat4T[T] {
	z := T(0)
	return mat4t_new[T](diagonal.x, z, z, z, z, diagonal.y, z, z, z, z, diagonal.z, z, z,
		z, z, diagonal.w)
}

// mat4t_from_mat3 creates an affine transform from the 3×3 linear part `m`.
pub fn mat4t_from_mat3[T](m Mat3T[T]) Mat4T[T] {
	return Mat4T[T]{m.x_axis.extend(T(0)), m.y_axis.extend(T(0)), m.z_axis.extend(T(0)), Vec4T[T]{T(0), T(0), T(0), T(1)}}
}

// mat4t_from_mat3_translation creates an affine transform from the 3×3
// linear part `mat3` and `translation` (`from_translation(t) * from_mat3(m)`).
pub fn mat4t_from_mat3_translation[T](mat3 Mat3T[T], translation Vec3T[T]) Mat4T[T] {
	return Mat4T[T]{mat3.x_axis.extend(T(0)), mat3.y_axis.extend(T(0)), mat3.z_axis.extend(T(0)), translation.extend(T(1))}
}

// mat4t_quat_to_axes is glam's private `quat_to_axes`: the rotation
// columns of the unit quaternion `rotation`.
fn mat4t_quat_to_axes[T](rotation QuatT[T]) (Vec4T[T], Vec4T[T], Vec4T[T]) {
	$if volery_math_assert ? {
		assert rotation.is_normalized(), 'from_quat: rotation is not normalized'
	}
	x, y, z, w := rotation.x, rotation.y, rotation.z, rotation.w
	x2 := x + x
	y2 := y + y
	z2 := z + z
	xx := x * x2
	xy := x * y2
	xz := x * z2
	yy := y * y2
	yz := y * z2
	zz := z * z2
	wx := w * x2
	wy := w * y2
	wz := w * z2
	return Vec4T[T]{T(1) - (yy + zz), xy + wz, xz - wy, T(0)}, Vec4T[T]{xy - wz, T(1) - (xx + zz), yz + wx, T(0)}, Vec4T[T]{xz + wy, yz - wx, T(1) - (xx + yy), T(0)}
}

// mat4t_from_quat creates an affine rotation from the unit quaternion
// `rotation`.
pub fn mat4t_from_quat[T](rotation QuatT[T]) Mat4T[T] {
	x_axis, y_axis, z_axis := mat4t_quat_to_axes[T](rotation)
	return Mat4T[T]{x_axis, y_axis, z_axis, Vec4T[T]{T(0), T(0), T(0), T(1)}}
}

// mat4t_from_rotation_translation creates an affine transform that rotates
// by the unit quaternion `rotation`, then translates.
pub fn mat4t_from_rotation_translation[T](rotation QuatT[T], translation Vec3T[T]) Mat4T[T] {
	x_axis, y_axis, z_axis := mat4t_quat_to_axes[T](rotation)
	return Mat4T[T]{x_axis, y_axis, z_axis, translation.extend(T(1))}
}

// mat4t_from_scale_rotation_translation creates an affine transform that
// scales, rotates by the unit quaternion `rotation`, then translates.
pub fn mat4t_from_scale_rotation_translation[T](scale Vec3T[T], rotation QuatT[T], translation Vec3T[T]) Mat4T[T] {
	x_axis, y_axis, z_axis := mat4t_quat_to_axes[T](rotation)
	return Mat4T[T]{x_axis.mul_scalar(scale.x), y_axis.mul_scalar(scale.y), z_axis.mul_scalar(scale.z), translation.extend(T(1))}
}

// mat4t_from_translation creates an affine translation.
pub fn mat4t_from_translation[T](translation Vec3T[T]) Mat4T[T] {
	return Mat4T[T]{Vec4T[T]{T(1), T(0), T(0), T(0)}, Vec4T[T]{T(0), T(1), T(0), T(0)}, Vec4T[T]{T(0), T(0), T(1), T(0)}, Vec4T[T]{translation.x, translation.y, translation.z, T(1)}}
}

// mat4t_from_axis_angle creates an affine rotation of `angle` radians around
// the unit `axis`.
pub fn mat4t_from_axis_angle[T](axis Vec3T[T], angle T) Mat4T[T] {
	$if volery_math_assert ? {
		assert axis.is_normalized(), 'from_axis_angle: axis is not normalized'
	}
	sin, cos := s_sin_cos(angle)
	axis_sin := axis.mul_scalar(sin)
	axis_sq := axis * axis
	omc := T(1) - cos
	xyomc := axis.x * axis.y * omc
	xzomc := axis.x * axis.z * omc
	yzomc := axis.y * axis.z * omc
	return Mat4T[T]{Vec4T[T]{axis_sq.x * omc + cos, xyomc + axis_sin.z, xzomc - axis_sin.y, T(0)}, Vec4T[T]{xyomc - axis_sin.z, axis_sq.y * omc +
		cos, yzomc + axis_sin.x, T(0)}, Vec4T[T]{xzomc + axis_sin.y, yzomc - axis_sin.x, axis_sq.z * omc +
		cos, T(0)}, Vec4T[T]{T(0), T(0), T(0), T(1)}}
}

// mat4t_from_rotation_x creates an affine rotation of `angle` radians around x.
pub fn mat4t_from_rotation_x[T](angle T) Mat4T[T] {
	sina, cosa := s_sin_cos(angle)
	return Mat4T[T]{Vec4T[T]{T(1), T(0), T(0), T(0)}, Vec4T[T]{T(0), cosa, sina, T(0)}, Vec4T[T]{T(0), -sina, cosa, T(0)}, Vec4T[T]{T(0), T(0), T(0), T(1)}}
}

// mat4t_from_rotation_y creates an affine rotation of `angle` radians around y.
pub fn mat4t_from_rotation_y[T](angle T) Mat4T[T] {
	sina, cosa := s_sin_cos(angle)
	return Mat4T[T]{Vec4T[T]{cosa, T(0), -sina, T(0)}, Vec4T[T]{T(0), T(1), T(0), T(0)}, Vec4T[T]{sina, T(0), cosa, T(0)}, Vec4T[T]{T(0), T(0), T(0), T(1)}}
}

// mat4t_from_rotation_z creates an affine rotation of `angle` radians around z.
pub fn mat4t_from_rotation_z[T](angle T) Mat4T[T] {
	sina, cosa := s_sin_cos(angle)
	return Mat4T[T]{Vec4T[T]{cosa, sina, T(0), T(0)}, Vec4T[T]{-sina, cosa, T(0), T(0)}, Vec4T[T]{T(0), T(0), T(1), T(0)}, Vec4T[T]{T(0), T(0), T(0), T(1)}}
}

// mat4t_from_scale creates an affine scale (`-d volery_math_assert` checks
// that a component is non-zero).
pub fn mat4t_from_scale[T](scale Vec3T[T]) Mat4T[T] {
	$if volery_math_assert ? {
		assert scale.cmpne(Vec3T[T]{}).any(), 'from_scale: scale is zero'
	}
	return Mat4T[T]{Vec4T[T]{scale.x, T(0), T(0), T(0)}, Vec4T[T]{T(0), scale.y, T(0), T(0)}, Vec4T[T]{T(0), T(0), scale.z, T(0)}, Vec4T[T]{T(0), T(0), T(0), T(1)}}
}

// mat4t_from_cols_slice creates a matrix from the first 16 elements in
// column-major order; panics if there are fewer, as glam does.
pub fn mat4t_from_cols_slice[T](s []T) Mat4T[T] {
	if s.len < 16 {
		panic('from_cols_slice: expected at least 16 elements, got ${s.len}')
	}
	return mat4t_new[T](s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8], s[9], s[10],
		s[11], s[12], s[13], s[14], s[15])
}

// mat4t_from_rows_slice creates a matrix from the first 16 elements in
// row-major order; panics if there are fewer.
pub fn mat4t_from_rows_slice[T](s []T) Mat4T[T] {
	if s.len < 16 {
		panic('from_rows_slice: expected at least 16 elements, got ${s.len}')
	}
	return mat4t_new[T](s[0], s[4], s[8], s[12], s[1], s[5], s[9], s[13], s[2], s[6], s[10],
		s[14], s[3], s[7], s[11], s[15])
}

// --- deprecated view and projection constructors ----------------------------------
//
// glam 0.33.1 deprecates these in favour of its `camera` module
// (`volery.math.camera`); they are kept, as glam keeps them, with glam's
// arithmetic.

// mat4t_look_to_lh creates a left-handed view matrix (+X right, +Y up, +Z
// forward) at `eye` looking in the unit direction `dir` with the unit `up`.
pub fn mat4t_look_to_lh[T](eye Vec3T[T], dir Vec3T[T], up Vec3T[T]) Mat4T[T] {
	return mat4t_look_to_rh[T](eye, dir.neg(), up)
}

// mat4t_look_to_rh creates a right-handed view matrix (+X right, +Y up, +Z
// back) at `eye` looking in the unit direction `dir` with the unit `up`.
pub fn mat4t_look_to_rh[T](eye Vec3T[T], dir Vec3T[T], up Vec3T[T]) Mat4T[T] {
	$if volery_math_assert ? {
		assert dir.is_normalized() && up.is_normalized()
	}
	f := dir
	s := f.cross(up).normalize()
	u := s.cross(f)
	return Mat4T[T]{Vec4T[T]{s.x, u.x, -f.x, T(0)}, Vec4T[T]{s.y, u.y, -f.y, T(0)}, Vec4T[T]{s.z, u.z, -f.z, T(0)}, Vec4T[T]{-eye.dot(s), -eye.dot(u), eye.dot(f), T(1)}}
}

// mat4t_look_at_lh creates a left-handed view matrix at `eye` looking at
// `center` with the unit `up`.
pub fn mat4t_look_at_lh[T](eye Vec3T[T], center Vec3T[T], up Vec3T[T]) Mat4T[T] {
	return mat4t_look_to_lh[T](eye, (center - eye).normalize(), up)
}

// mat4t_look_at_rh creates a right-handed view matrix at `eye` looking at
// `center` with the unit `up`.
pub fn mat4t_look_at_rh[T](eye Vec3T[T], center Vec3T[T], up Vec3T[T]) Mat4T[T] {
	return mat4t_look_to_rh[T](eye, (center - eye).normalize(), up)
}

// mat4t_frustum_rh_gl creates a right-handed perspective projection with
// depth range [-1, 1] (OpenGL's `glFrustum`).
pub fn mat4t_frustum_rh_gl[T](left T, right T, bottom T, top T, z_near T, z_far T) Mat4T[T] {
	inv_width := T(1) / (right - left)
	inv_height := T(1) / (top - bottom)
	inv_depth := T(1) / (z_far - z_near)
	a := (right + left) * inv_width
	b := (top + bottom) * inv_height
	c := -(z_far + z_near) * inv_depth
	d := -(T(2) * z_far * z_near) * inv_depth
	two_z_near := T(2) * z_near
	return Mat4T[T]{Vec4T[T]{two_z_near * inv_width, T(0), T(0), T(0)}, Vec4T[T]{T(0), two_z_near * inv_height, T(0), T(0)}, Vec4T[T]{a, b, c, T(-1)}, Vec4T[T]{T(0), T(0), d, T(0)}}
}

// mat4t_frustum_lh creates a left-handed perspective projection with depth
// range [0, 1].
pub fn mat4t_frustum_lh[T](left T, right T, bottom T, top T, z_near T, z_far T) Mat4T[T] {
	$if volery_math_assert ? {
		assert left != right && bottom != top
		assert z_near > 0 && z_far > 0 && z_near != z_far
	}
	inv_width := T(1) / (right - left)
	inv_height := T(1) / (top - bottom)
	inv_depth := T(1) / (z_far - z_near)
	a := (right + left) * inv_width
	b := (top + bottom) * inv_height
	c := z_far * inv_depth
	d := -(z_far * z_near) * inv_depth
	two_z_near := T(2) * z_near
	return Mat4T[T]{Vec4T[T]{two_z_near * inv_width, T(0), T(0), T(0)}, Vec4T[T]{T(0), two_z_near * inv_height, T(0), T(0)}, Vec4T[T]{a, b, c, T(1)}, Vec4T[T]{T(0), T(0), d, T(0)}}
}

// mat4t_frustum_rh creates a right-handed perspective projection with depth
// range [0, 1].
pub fn mat4t_frustum_rh[T](left T, right T, bottom T, top T, z_near T, z_far T) Mat4T[T] {
	$if volery_math_assert ? {
		assert left != right && bottom != top
		assert z_near > 0 && z_far > 0 && z_near != z_far
	}
	inv_width := T(1) / (right - left)
	inv_height := T(1) / (top - bottom)
	inv_depth := T(1) / (z_far - z_near)
	a := (right + left) * inv_width
	b := (top + bottom) * inv_height
	c := -z_far * inv_depth
	d := -(z_far * z_near) * inv_depth
	two_z_near := T(2) * z_near
	return Mat4T[T]{Vec4T[T]{two_z_near * inv_width, T(0), T(0), T(0)}, Vec4T[T]{T(0), two_z_near * inv_height, T(0), T(0)}, Vec4T[T]{a, b, c, T(-1)}, Vec4T[T]{T(0), T(0), d, T(0)}}
}

// mat4t_perspective_rh_gl creates a right-handed perspective projection with
// depth range [-1, 1] (OpenGL's `gluPerspective`).
pub fn mat4t_perspective_rh_gl[T](fov_y_radians T, aspect_ratio T, z_near T, z_far T) Mat4T[T] {
	inv_length := T(1) / (z_near - z_far)
	f := T(1) / s_tan(T(0.5) * fov_y_radians)
	a := f / aspect_ratio
	b := (z_near + z_far) * inv_length
	c := (T(2) * z_near * z_far) * inv_length
	return Mat4T[T]{Vec4T[T]{a, T(0), T(0), T(0)}, Vec4T[T]{T(0), f, T(0), T(0)}, Vec4T[T]{T(0), T(0), b, T(-1)}, Vec4T[T]{T(0), T(0), c, T(0)}}
}

// perspective_asserts is glam's `glam_assert!`s on a perspective projection.
fn perspective_asserts[T](fov_y_radians T, aspect_ratio T, z_near T) {
	$if volery_math_assert ? {
		assert fov_y_radians > 0 && fov_y_radians < T(3.14159265358979323846264338327950288)
		assert aspect_ratio != 0
		assert z_near > 0
	}
}

// mat4t_perspective_lh creates a left-handed perspective projection with
// depth range [0, 1].
pub fn mat4t_perspective_lh[T](fov_y_radians T, aspect_ratio T, z_near T, z_far T) Mat4T[T] {
	perspective_asserts[T](fov_y_radians, aspect_ratio, z_near)
	$if volery_math_assert ? {
		assert z_far > 0 && z_near != z_far
	}
	sin_fov, cos_fov := s_sin_cos(T(0.5) * fov_y_radians)
	h := cos_fov / sin_fov
	w := h / aspect_ratio
	r := z_far / (z_far - z_near)
	return Mat4T[T]{Vec4T[T]{w, T(0), T(0), T(0)}, Vec4T[T]{T(0), h, T(0), T(0)}, Vec4T[T]{T(0), T(0), r, T(1)}, Vec4T[T]{T(0), T(0), -r * z_near, T(0)}}
}

// mat4t_perspective_rh creates a right-handed perspective projection with
// depth range [0, 1].
pub fn mat4t_perspective_rh[T](fov_y_radians T, aspect_ratio T, z_near T, z_far T) Mat4T[T] {
	perspective_asserts[T](fov_y_radians, aspect_ratio, z_near)
	$if volery_math_assert ? {
		assert z_far > 0 && z_near != z_far
	}
	sin_fov, cos_fov := s_sin_cos(T(0.5) * fov_y_radians)
	h := cos_fov / sin_fov
	w := h / aspect_ratio
	r := z_far / (z_near - z_far)
	return Mat4T[T]{Vec4T[T]{w, T(0), T(0), T(0)}, Vec4T[T]{T(0), h, T(0), T(0)}, Vec4T[T]{T(0), T(0), r, T(-1)}, Vec4T[T]{T(0), T(0), r * z_near, T(0)}}
}

// mat4t_perspective_infinite_lh creates a left-handed perspective projection
// with depth range [0, 1] and an infinite far plane.
pub fn mat4t_perspective_infinite_lh[T](fov_y_radians T, aspect_ratio T, z_near T) Mat4T[T] {
	perspective_asserts[T](fov_y_radians, aspect_ratio, z_near)
	sin_fov, cos_fov := s_sin_cos(T(0.5) * fov_y_radians)
	h := cos_fov / sin_fov
	w := h / aspect_ratio
	return Mat4T[T]{Vec4T[T]{w, T(0), T(0), T(0)}, Vec4T[T]{T(0), h, T(0), T(0)}, Vec4T[T]{T(0), T(0), T(1), T(1)}, Vec4T[T]{T(0), T(0), -z_near, T(0)}}
}

// mat4t_perspective_infinite_reverse_lh creates a left-handed perspective
// projection with an infinite far plane and reversed depth (near → 1,
// infinity → 0).
pub fn mat4t_perspective_infinite_reverse_lh[T](fov_y_radians T, aspect_ratio T, z_near T) Mat4T[T] {
	perspective_asserts[T](fov_y_radians, aspect_ratio, z_near)
	sin_fov, cos_fov := s_sin_cos(T(0.5) * fov_y_radians)
	h := cos_fov / sin_fov
	w := h / aspect_ratio
	return Mat4T[T]{Vec4T[T]{w, T(0), T(0), T(0)}, Vec4T[T]{T(0), h, T(0), T(0)}, Vec4T[T]{T(0), T(0), T(0), T(1)}, Vec4T[T]{T(0), T(0), z_near, T(0)}}
}

// mat4t_perspective_infinite_rh creates a right-handed perspective
// projection with depth range [0, 1] and an infinite far plane.
pub fn mat4t_perspective_infinite_rh[T](fov_y_radians T, aspect_ratio T, z_near T) Mat4T[T] {
	perspective_asserts[T](fov_y_radians, aspect_ratio, z_near)
	f := T(1) / s_tan(T(0.5) * fov_y_radians)
	return Mat4T[T]{Vec4T[T]{f / aspect_ratio, T(0), T(0), T(0)}, Vec4T[T]{T(0), f, T(0), T(0)}, Vec4T[T]{T(0), T(0), T(-1), T(-1)}, Vec4T[T]{T(0), T(0), -z_near, T(0)}}
}

// mat4t_perspective_infinite_reverse_rh creates a right-handed perspective
// projection with an infinite far plane and reversed depth (near → 1,
// infinity → 0).
pub fn mat4t_perspective_infinite_reverse_rh[T](fov_y_radians T, aspect_ratio T, z_near T) Mat4T[T] {
	perspective_asserts[T](fov_y_radians, aspect_ratio, z_near)
	f := T(1) / s_tan(T(0.5) * fov_y_radians)
	return Mat4T[T]{Vec4T[T]{f / aspect_ratio, T(0), T(0), T(0)}, Vec4T[T]{T(0), f, T(0), T(0)}, Vec4T[T]{T(0), T(0), T(0), T(-1)}, Vec4T[T]{T(0), T(0), z_near, T(0)}}
}

// mat4t_orthographic_rh_gl creates a right-handed orthographic projection
// with depth range [-1, 1] (OpenGL's `glOrtho`).
pub fn mat4t_orthographic_rh_gl[T](left T, right T, bottom T, top T, near T, far T) Mat4T[T] {
	a := T(2) / (right - left)
	b := T(2) / (top - bottom)
	c := T(2) / (near - far)
	tx := -(right + left) / (right - left)
	ty := -(top + bottom) / (top - bottom)
	tz := -(far + near) / (far - near)
	return Mat4T[T]{Vec4T[T]{a, T(0), T(0), T(0)}, Vec4T[T]{T(0), b, T(0), T(0)}, Vec4T[T]{T(0), T(0), c, T(0)}, Vec4T[T]{tx, ty, tz, T(1)}}
}

// mat4t_orthographic_lh creates a left-handed orthographic projection with
// depth range [0, 1].
pub fn mat4t_orthographic_lh[T](left T, right T, bottom T, top T, near T, far T) Mat4T[T] {
	rcp_width := T(1) / (right - left)
	rcp_height := T(1) / (top - bottom)
	r := T(1) / (far - near)
	return Mat4T[T]{Vec4T[T]{rcp_width + rcp_width, T(0), T(0), T(0)}, Vec4T[T]{T(0), rcp_height +
		rcp_height, T(0), T(0)}, Vec4T[T]{T(0), T(0), r, T(0)}, Vec4T[T]{-(left + right) * rcp_width, -(top +
		bottom) * rcp_height, -r * near, T(1)}}
}

// mat4t_orthographic_rh creates a right-handed orthographic projection with
// depth range [0, 1].
pub fn mat4t_orthographic_rh[T](left T, right T, bottom T, top T, near T, far T) Mat4T[T] {
	rcp_width := T(1) / (right - left)
	rcp_height := T(1) / (top - bottom)
	r := T(1) / (near - far)
	return Mat4T[T]{Vec4T[T]{rcp_width + rcp_width, T(0), T(0), T(0)}, Vec4T[T]{T(0), rcp_height +
		rcp_height, T(0), T(0)}, Vec4T[T]{T(0), T(0), r, T(0)}, Vec4T[T]{-(left + right) * rcp_width, -(top +
		bottom) * rcp_height, r * near, T(1)}}
}

// mat4t_sum adds all matrices in `ms` (glam's `Sum`).
pub fn mat4t_sum[T](ms []Mat4T[T]) Mat4T[T] {
	mut acc := Mat4T[T]{}
	for m in ms {
		acc = acc + m
	}
	return acc
}

// mat4t_product multiplies all matrices in `ms` in order (glam's `Product`).
pub fn mat4t_product[T](ms []Mat4T[T]) Mat4T[T] {
	mut acc := mat4t_from_diagonal[T](Vec4T[T]{T(1), T(1), T(1), T(1)})
	for m in ms {
		acc = acc * m
	}
	return acc
}

// --- DMat4 constructors and constants -------------------------------------------
//
// glam's f32 `Mat4` wrappers (`mat4(…)`, `mat4_from_*`, `mat4_identity`, …)
// arrive with the SIMD-layout `Mat4` in T4b; the generic forms work on
// `Mat4T[f32]` now.

// dmat4 creates a DMat4 from four columns.
pub fn dmat4(x_axis DVec4, y_axis DVec4, z_axis DVec4, w_axis DVec4) DMat4 {
	return DMat4{x_axis, y_axis, z_axis, w_axis}
}

// dmat4_from_cols creates a DMat4 from four columns.
pub fn dmat4_from_cols(x_axis DVec4, y_axis DVec4, z_axis DVec4, w_axis DVec4) DMat4 {
	return DMat4{x_axis, y_axis, z_axis, w_axis}
}

// dmat4_from_rows creates a DMat4 from four rows.
pub fn dmat4_from_rows(row0 DVec4, row1 DVec4, row2 DVec4, row3 DVec4) DMat4 {
	return mat4t_from_rows[f64](row0, row1, row2, row3)
}

// dmat4_from_cols_array creates a DMat4 from elements in column-major order.
pub fn dmat4_from_cols_array(m [16]f64) DMat4 {
	return mat4t_from_cols_array[f64](m)
}

// dmat4_from_cols_array_2d creates a DMat4 from four column arrays.
pub fn dmat4_from_cols_array_2d(m [4][4]f64) DMat4 {
	return mat4t_from_cols_array_2d[f64](m)
}

// dmat4_from_rows_array creates a DMat4 from elements in row-major order.
pub fn dmat4_from_rows_array(m [16]f64) DMat4 {
	return mat4t_from_rows_array[f64](m)
}

// dmat4_from_diagonal creates a diagonal DMat4.
pub fn dmat4_from_diagonal(diagonal DVec4) DMat4 {
	return mat4t_from_diagonal[f64](diagonal)
}

// dmat4_from_mat3 creates a DMat4 affine transform from a DMat3.
pub fn dmat4_from_mat3(m DMat3) DMat4 {
	return mat4t_from_mat3[f64](m)
}

// dmat4_from_mat3_translation creates a DMat4 affine transform from a DMat3
// and a translation.
pub fn dmat4_from_mat3_translation(mat3 DMat3, translation DVec3) DMat4 {
	return mat4t_from_mat3_translation[f64](mat3, translation)
}

// dmat4_from_quat creates a DMat4 rotation from a unit DQuat.
pub fn dmat4_from_quat(rotation DQuat) DMat4 {
	return mat4t_from_quat[f64](rotation)
}

// dmat4_from_rotation_translation creates a DMat4 that rotates, then translates.
pub fn dmat4_from_rotation_translation(rotation DQuat, translation DVec3) DMat4 {
	return mat4t_from_rotation_translation[f64](rotation, translation)
}

// dmat4_from_scale_rotation_translation creates a DMat4 that scales,
// rotates, then translates.
pub fn dmat4_from_scale_rotation_translation(scale DVec3, rotation DQuat, translation DVec3) DMat4 {
	return mat4t_from_scale_rotation_translation[f64](scale, rotation, translation)
}

// dmat4_from_translation creates a DMat4 affine translation.
pub fn dmat4_from_translation(translation DVec3) DMat4 {
	return mat4t_from_translation[f64](translation)
}

// dmat4_from_axis_angle creates a DMat4 rotating `angle` radians around the unit `axis`.
pub fn dmat4_from_axis_angle(axis DVec3, angle f64) DMat4 {
	return mat4t_from_axis_angle[f64](axis, angle)
}

// dmat4_from_rotation_x creates a DMat4 rotating `angle` radians around x.
pub fn dmat4_from_rotation_x(angle f64) DMat4 {
	return mat4t_from_rotation_x[f64](angle)
}

// dmat4_from_rotation_y creates a DMat4 rotating `angle` radians around y.
pub fn dmat4_from_rotation_y(angle f64) DMat4 {
	return mat4t_from_rotation_y[f64](angle)
}

// dmat4_from_rotation_z creates a DMat4 rotating `angle` radians around z.
pub fn dmat4_from_rotation_z(angle f64) DMat4 {
	return mat4t_from_rotation_z[f64](angle)
}

// dmat4_from_scale creates a DMat4 affine scale.
pub fn dmat4_from_scale(scale DVec3) DMat4 {
	return mat4t_from_scale[f64](scale)
}

// dmat4_from_cols_slice creates a DMat4 from a column-major slice.
pub fn dmat4_from_cols_slice(s []f64) DMat4 {
	return mat4t_from_cols_slice[f64](s)
}

// dmat4_from_rows_slice creates a DMat4 from a row-major slice.
pub fn dmat4_from_rows_slice(s []f64) DMat4 {
	return mat4t_from_rows_slice[f64](s)
}

// dmat4_look_to_lh creates a left-handed DMat4 view matrix (deprecated in glam).
pub fn dmat4_look_to_lh(eye DVec3, dir DVec3, up DVec3) DMat4 {
	return mat4t_look_to_lh[f64](eye, dir, up)
}

// dmat4_look_to_rh creates a right-handed DMat4 view matrix (deprecated in glam).
pub fn dmat4_look_to_rh(eye DVec3, dir DVec3, up DVec3) DMat4 {
	return mat4t_look_to_rh[f64](eye, dir, up)
}

// dmat4_look_at_lh creates a left-handed DMat4 view matrix (deprecated in glam).
pub fn dmat4_look_at_lh(eye DVec3, center DVec3, up DVec3) DMat4 {
	return mat4t_look_at_lh[f64](eye, center, up)
}

// dmat4_look_at_rh creates a right-handed DMat4 view matrix (deprecated in glam).
pub fn dmat4_look_at_rh(eye DVec3, center DVec3, up DVec3) DMat4 {
	return mat4t_look_at_rh[f64](eye, center, up)
}

// dmat4_frustum_rh_gl creates a right-handed OpenGL frustum (deprecated in glam).
pub fn dmat4_frustum_rh_gl(left f64, right f64, bottom f64, top f64, z_near f64, z_far f64) DMat4 {
	return mat4t_frustum_rh_gl[f64](left, right, bottom, top, z_near, z_far)
}

// dmat4_frustum_lh creates a left-handed [0, 1] frustum (deprecated in glam).
pub fn dmat4_frustum_lh(left f64, right f64, bottom f64, top f64, z_near f64, z_far f64) DMat4 {
	return mat4t_frustum_lh[f64](left, right, bottom, top, z_near, z_far)
}

// dmat4_frustum_rh creates a right-handed [0, 1] frustum (deprecated in glam).
pub fn dmat4_frustum_rh(left f64, right f64, bottom f64, top f64, z_near f64, z_far f64) DMat4 {
	return mat4t_frustum_rh[f64](left, right, bottom, top, z_near, z_far)
}

// dmat4_perspective_rh_gl creates a right-handed OpenGL perspective (deprecated in glam).
pub fn dmat4_perspective_rh_gl(fov_y_radians f64, aspect_ratio f64, z_near f64, z_far f64) DMat4 {
	return mat4t_perspective_rh_gl[f64](fov_y_radians, aspect_ratio, z_near, z_far)
}

// dmat4_perspective_lh creates a left-handed [0, 1] perspective (deprecated in glam).
pub fn dmat4_perspective_lh(fov_y_radians f64, aspect_ratio f64, z_near f64, z_far f64) DMat4 {
	return mat4t_perspective_lh[f64](fov_y_radians, aspect_ratio, z_near, z_far)
}

// dmat4_perspective_rh creates a right-handed [0, 1] perspective (deprecated in glam).
pub fn dmat4_perspective_rh(fov_y_radians f64, aspect_ratio f64, z_near f64, z_far f64) DMat4 {
	return mat4t_perspective_rh[f64](fov_y_radians, aspect_ratio, z_near, z_far)
}

// dmat4_perspective_infinite_lh creates a left-handed infinite perspective
// (deprecated in glam).
pub fn dmat4_perspective_infinite_lh(fov_y_radians f64, aspect_ratio f64, z_near f64) DMat4 {
	return mat4t_perspective_infinite_lh[f64](fov_y_radians, aspect_ratio, z_near)
}

// dmat4_perspective_infinite_reverse_lh creates a left-handed infinite
// reverse-depth perspective (deprecated in glam).
pub fn dmat4_perspective_infinite_reverse_lh(fov_y_radians f64, aspect_ratio f64, z_near f64) DMat4 {
	return mat4t_perspective_infinite_reverse_lh[f64](fov_y_radians, aspect_ratio, z_near)
}

// dmat4_perspective_infinite_rh creates a right-handed infinite perspective
// (deprecated in glam).
pub fn dmat4_perspective_infinite_rh(fov_y_radians f64, aspect_ratio f64, z_near f64) DMat4 {
	return mat4t_perspective_infinite_rh[f64](fov_y_radians, aspect_ratio, z_near)
}

// dmat4_perspective_infinite_reverse_rh creates a right-handed infinite
// reverse-depth perspective (deprecated in glam).
pub fn dmat4_perspective_infinite_reverse_rh(fov_y_radians f64, aspect_ratio f64, z_near f64) DMat4 {
	return mat4t_perspective_infinite_reverse_rh[f64](fov_y_radians, aspect_ratio, z_near)
}

// dmat4_orthographic_rh_gl creates a right-handed OpenGL orthographic
// projection (deprecated in glam).
pub fn dmat4_orthographic_rh_gl(left f64, right f64, bottom f64, top f64, near f64, far f64) DMat4 {
	return mat4t_orthographic_rh_gl[f64](left, right, bottom, top, near, far)
}

// dmat4_orthographic_lh creates a left-handed [0, 1] orthographic projection
// (deprecated in glam).
pub fn dmat4_orthographic_lh(left f64, right f64, bottom f64, top f64, near f64, far f64) DMat4 {
	return mat4t_orthographic_lh[f64](left, right, bottom, top, near, far)
}

// dmat4_orthographic_rh creates a right-handed [0, 1] orthographic
// projection (deprecated in glam).
pub fn dmat4_orthographic_rh(left f64, right f64, bottom f64, top f64, near f64, far f64) DMat4 {
	return mat4t_orthographic_rh[f64](left, right, bottom, top, near, far)
}

pub const dmat4_zero = DMat4{dvec4_zero, dvec4_zero, dvec4_zero, dvec4_zero}
pub const dmat4_identity = DMat4{dvec4_x, dvec4_y, dvec4_z, dvec4_w}
pub const dmat4_nan = DMat4{dvec4_nan, dvec4_nan, dvec4_nan, dvec4_nan}

// --- operators --------------------------------------------------------------------

// + adds element-wise.
pub fn (a Mat4T[T]) + (b Mat4T[T]) Mat4T[T] {
	return Mat4T[T]{a.x_axis + b.x_axis, a.y_axis + b.y_axis, a.z_axis + b.z_axis, a.w_axis +
		b.w_axis}
}

// - subtracts element-wise.
pub fn (a Mat4T[T]) - (b Mat4T[T]) Mat4T[T] {
	return Mat4T[T]{a.x_axis - b.x_axis, a.y_axis - b.y_axis, a.z_axis - b.z_axis, a.w_axis - b.w_axis}
}

// * is the matrix product.
pub fn (a Mat4T[T]) * (b Mat4T[T]) Mat4T[T] {
	return Mat4T[T]{a.mul_vec4(b.x_axis), a.mul_vec4(b.y_axis), a.mul_vec4(b.z_axis), a.mul_vec4(b.w_axis)}
}

// neg negates every element (glam's unary `-`).
pub fn (a Mat4T[T]) neg() Mat4T[T] {
	return Mat4T[T]{a.x_axis.neg(), a.y_axis.neg(), a.z_axis.neg(), a.w_axis.neg()}
}

// mul_mat4 is the matrix product `a * b`.
pub fn (a Mat4T[T]) mul_mat4(b Mat4T[T]) Mat4T[T] {
	return a * b
}

// add_mat4 adds element-wise (`a + b`).
pub fn (a Mat4T[T]) add_mat4(b Mat4T[T]) Mat4T[T] {
	return a + b
}

// sub_mat4 subtracts element-wise (`a - b`).
pub fn (a Mat4T[T]) sub_mat4(b Mat4T[T]) Mat4T[T] {
	return a - b
}

// mul_vec4 transforms `v` (glam's `m * v`).
pub fn (a Mat4T[T]) mul_vec4(v Vec4T[T]) Vec4T[T] {
	mut res := a.x_axis.mul_scalar(v.x)
	res = res + a.y_axis.mul_scalar(v.y)
	res = res + a.z_axis.mul_scalar(v.z)
	res = res + a.w_axis.mul_scalar(v.w)
	return res
}

// mul_transpose_vec4 transforms `v` by the transpose (`transpose() * v`).
pub fn (a Mat4T[T]) mul_transpose_vec4(v Vec4T[T]) Vec4T[T] {
	return Vec4T[T]{a.x_axis.dot(v), a.y_axis.dot(v), a.z_axis.dot(v), a.w_axis.dot(v)}
}

// mul_scalar multiplies every element by `s` (glam's `m * s`, `s * m`).
pub fn (a Mat4T[T]) mul_scalar(s T) Mat4T[T] {
	return Mat4T[T]{a.x_axis.mul_scalar(s), a.y_axis.mul_scalar(s), a.z_axis.mul_scalar(s), a.w_axis.mul_scalar(s)}
}

// mul_diagonal_scale scales column i by `scale`'s component i (`m *
// from_diagonal(scale)`).
pub fn (a Mat4T[T]) mul_diagonal_scale(scale Vec4T[T]) Mat4T[T] {
	return Mat4T[T]{a.x_axis.mul_scalar(scale.x), a.y_axis.mul_scalar(scale.y), a.z_axis.mul_scalar(scale.z), a.w_axis.mul_scalar(scale.w)}
}

// div_scalar divides every element by `s` (glam's `m / s`).
pub fn (a Mat4T[T]) div_scalar(s T) Mat4T[T] {
	d := Vec4T[T]{s, s, s, s}
	return Mat4T[T]{a.x_axis / d, a.y_axis / d, a.z_axis / d, a.w_axis / d}
}

// rdiv_scalar divides `s` by every element (glam's `s / m`).
pub fn (a Mat4T[T]) rdiv_scalar(s T) Mat4T[T] {
	n := Vec4T[T]{s, s, s, s}
	return Mat4T[T]{n / a.x_axis, n / a.y_axis, n / a.z_axis, n / a.w_axis}
}

// project_point3 transforms the point `p` (w = 1) and divides by the
// resulting w, for projective transforms.
pub fn (a Mat4T[T]) project_point3(p Vec3T[T]) Vec3T[T] {
	mut res := a.x_axis.mul_scalar(p.x)
	res = a.y_axis.mul_scalar(p.y) + res
	res = a.z_axis.mul_scalar(p.z) + res
	res = a.w_axis + res
	res = res.div_scalar(res.w)
	return res.xyz()
}

// transform_point3 applies the affine transform to the point `p` (w = 1),
// without a perspective divide (`-d volery_math_assert` checks that the last
// row is (0, 0, 0, 1)).
pub fn (a Mat4T[T]) transform_point3(p Vec3T[T]) Vec3T[T] {
	$if volery_math_assert ? {
		assert a.row(3).abs_diff_eq(Vec4T[T]{T(0), T(0), T(0), T(1)}, T(1e-6))
	}
	mut res := a.x_axis.mul_scalar(p.x)
	res = a.y_axis.mul_scalar(p.y) + res
	res = a.z_axis.mul_scalar(p.z) + res
	res = a.w_axis + res
	return res.xyz()
}

// transform_vector3 applies the affine transform to the vector `v` (w = 0),
// ignoring the translation.
pub fn (a Mat4T[T]) transform_vector3(v Vec3T[T]) Vec3T[T] {
	$if volery_math_assert ? {
		assert a.row(3).abs_diff_eq(Vec4T[T]{T(0), T(0), T(0), T(1)}, T(1e-6))
	}
	mut res := a.x_axis.mul_scalar(v.x)
	res = a.y_axis.mul_scalar(v.y) + res
	res = a.z_axis.mul_scalar(v.z) + res
	return res.xyz()
}

// --- accessors --------------------------------------------------------------------

// to_cols_array returns the elements in column-major order.
pub fn (a Mat4T[T]) to_cols_array() [16]T {
	return [a.x_axis.x, a.x_axis.y, a.x_axis.z, a.x_axis.w, a.y_axis.x, a.y_axis.y, a.y_axis.z,
		a.y_axis.w, a.z_axis.x, a.z_axis.y, a.z_axis.z, a.z_axis.w, a.w_axis.x, a.w_axis.y, a.w_axis.z,
		a.w_axis.w]!
}

// to_cols_array_2d returns the columns as arrays.
pub fn (a Mat4T[T]) to_cols_array_2d() [4][4]T {
	return [a.x_axis.to_array(), a.y_axis.to_array(), a.z_axis.to_array(), a.w_axis.to_array()]!
}

// to_rows_array returns the elements in row-major order.
pub fn (a Mat4T[T]) to_rows_array() [16]T {
	return [a.x_axis.x, a.y_axis.x, a.z_axis.x, a.w_axis.x, a.x_axis.y, a.y_axis.y, a.z_axis.y,
		a.w_axis.y, a.x_axis.z, a.y_axis.z, a.z_axis.z, a.w_axis.z, a.x_axis.w, a.y_axis.w, a.z_axis.w,
		a.w_axis.w]!
}

// write_cols_to_slice writes the elements in column-major order to the first
// 16 elements of `s`; panics if there are fewer.
pub fn (a Mat4T[T]) write_cols_to_slice(mut s []T) {
	if s.len < 16 {
		panic('write_cols_to_slice: expected at least 16 elements, got ${s.len}')
	}
	s[0] = a.x_axis.x
	s[1] = a.x_axis.y
	s[2] = a.x_axis.z
	s[3] = a.x_axis.w
	s[4] = a.y_axis.x
	s[5] = a.y_axis.y
	s[6] = a.y_axis.z
	s[7] = a.y_axis.w
	s[8] = a.z_axis.x
	s[9] = a.z_axis.y
	s[10] = a.z_axis.z
	s[11] = a.z_axis.w
	s[12] = a.w_axis.x
	s[13] = a.w_axis.y
	s[14] = a.w_axis.z
	s[15] = a.w_axis.w
}

// col returns column `index` (0 to 3); other indices panic.
pub fn (a Mat4T[T]) col(index int) Vec4T[T] {
	return match index {
		0 { a.x_axis }
		1 { a.y_axis }
		2 { a.z_axis }
		3 { a.w_axis }
		else { panic('index out of bounds') }
	}
}

// col_mut returns a reference to column `index` (0 to 3); other indices panic.
pub fn (mut a Mat4T[T]) col_mut(index int) &Vec4T[T] {
	return match index {
		0 { &a.x_axis }
		1 { &a.y_axis }
		2 { &a.z_axis }
		3 { &a.w_axis }
		else { panic('index out of bounds') }
	}
}

// row returns row `index` (0 to 3); other indices panic.
pub fn (a Mat4T[T]) row(index int) Vec4T[T] {
	return match index {
		0 { Vec4T[T]{a.x_axis.x, a.y_axis.x, a.z_axis.x, a.w_axis.x} }
		1 { Vec4T[T]{a.x_axis.y, a.y_axis.y, a.z_axis.y, a.w_axis.y} }
		2 { Vec4T[T]{a.x_axis.z, a.y_axis.z, a.z_axis.z, a.w_axis.z} }
		3 { Vec4T[T]{a.x_axis.w, a.y_axis.w, a.z_axis.w, a.w_axis.w} }
		else { panic('index out of bounds') }
	}
}

// set_row sets row `index` (0 to 3); other indices panic.
pub fn (mut a Mat4T[T]) set_row(index int, row Vec4T[T]) {
	match index {
		0 {
			a.x_axis.x = row.x
			a.y_axis.x = row.y
			a.z_axis.x = row.z
			a.w_axis.x = row.w
		}
		1 {
			a.x_axis.y = row.x
			a.y_axis.y = row.y
			a.z_axis.y = row.z
			a.w_axis.y = row.w
		}
		2 {
			a.x_axis.z = row.x
			a.y_axis.z = row.y
			a.z_axis.z = row.z
			a.w_axis.z = row.w
		}
		3 {
			a.x_axis.w = row.x
			a.y_axis.w = row.y
			a.z_axis.w = row.z
			a.w_axis.w = row.w
		}
		else {
			panic('index out of bounds')
		}
	}
}

// diagonal returns the diagonal elements.
pub fn (a Mat4T[T]) diagonal() Vec4T[T] {
	return Vec4T[T]{a.x_axis.x, a.y_axis.y, a.z_axis.z, a.w_axis.w}
}

// --- maths ------------------------------------------------------------------------

// to_scale_rotation_translation decomposes an affine transform into scale,
// rotation and translation. A reflection gives a negative x scale. `-d
// volery_math_assert` checks that the last row is (0, 0, 0, 1) and that the
// upper 3×3 is invertible with non-zero scale.
pub fn (a Mat4T[T]) to_scale_rotation_translation() (Vec3T[T], QuatT[T], Vec3T[T]) {
	$if volery_math_assert ? {
		assert a.row(3).abs_diff_eq(Vec4T[T]{T(0), T(0), T(0), T(1)}, T(1e-6)), 'to_scale_rotation_translation: not affine'
	}
	r := mat3t_from_mat4[T](a)
	det := r.determinant()
	$if volery_math_assert ? {
		assert det != 0, 'to_scale_rotation_translation: determinant is zero'
	}
	scale := Vec3T[T]{r.x_axis.length() * s_signum(det), r.y_axis.length(), r.z_axis.length()}
	$if volery_math_assert ? {
		assert scale.cmpne(Vec3T[T]{}).all(), 'to_scale_rotation_translation: scale is zero'
	}
	inv_scale := scale.recip()
	rotation := quatt_from_rotation_axes[T](r.x_axis.mul_scalar(inv_scale.x), r.y_axis.mul_scalar(inv_scale.y),
		r.z_axis.mul_scalar(inv_scale.z))
	translation := a.w_axis.xyz()
	return scale, rotation, translation
}

// is_finite reports whether every element is finite.
pub fn (a Mat4T[T]) is_finite() bool {
	return a.x_axis.is_finite() && a.y_axis.is_finite() && a.z_axis.is_finite()
		&& a.w_axis.is_finite()
}

// is_nan reports whether any element is NaN.
pub fn (a Mat4T[T]) is_nan() bool {
	return a.x_axis.is_nan() || a.y_axis.is_nan() || a.z_axis.is_nan() || a.w_axis.is_nan()
}

// transpose swaps rows and columns.
pub fn (a Mat4T[T]) transpose() Mat4T[T] {
	return Mat4T[T]{a.row(0), a.row(1), a.row(2), a.row(3)}
}

// determinant returns the determinant (cofactor expansion along the first
// column, as glam does).
pub fn (a Mat4T[T]) determinant() T {
	m00, m01, m02, m03 := a.x_axis.x, a.x_axis.y, a.x_axis.z, a.x_axis.w
	m10, m11, m12, m13 := a.y_axis.x, a.y_axis.y, a.y_axis.z, a.y_axis.w
	m20, m21, m22, m23 := a.z_axis.x, a.z_axis.y, a.z_axis.z, a.z_axis.w
	m30, m31, m32, m33 := a.w_axis.x, a.w_axis.y, a.w_axis.z, a.w_axis.w

	a2323 := m22 * m33 - m23 * m32
	a1323 := m21 * m33 - m23 * m31
	a1223 := m21 * m32 - m22 * m31
	a0323 := m20 * m33 - m23 * m30
	a0223 := m20 * m32 - m22 * m30
	a0123 := m20 * m31 - m21 * m30

	return m00 * (m11 * a2323 - m12 * a1323 + m13 * a1223) - m01 * (m10 * a2323 - m12 * a0323 +
		m13 * a0223) + m02 * (m10 * a1323 - m11 * a0323 + m13 * a0123) - m03 * (m10 * a1223 - m11 * a0223 +
		m12 * a0123)
}

// inverse_raw computes the inverse without checking it (glam's
// `inverse_checked` body).
fn (a Mat4T[T]) inverse_raw() Mat4T[T] {
	m00, m01, m02, m03 := a.x_axis.x, a.x_axis.y, a.x_axis.z, a.x_axis.w
	m10, m11, m12, m13 := a.y_axis.x, a.y_axis.y, a.y_axis.z, a.y_axis.w
	m20, m21, m22, m23 := a.z_axis.x, a.z_axis.y, a.z_axis.z, a.z_axis.w
	m30, m31, m32, m33 := a.w_axis.x, a.w_axis.y, a.w_axis.z, a.w_axis.w

	coef00 := m22 * m33 - m32 * m23
	coef02 := m12 * m33 - m32 * m13
	coef03 := m12 * m23 - m22 * m13

	coef04 := m21 * m33 - m31 * m23
	coef06 := m11 * m33 - m31 * m13
	coef07 := m11 * m23 - m21 * m13

	coef08 := m21 * m32 - m31 * m22
	coef10 := m11 * m32 - m31 * m12
	coef11 := m11 * m22 - m21 * m12

	coef12 := m20 * m33 - m30 * m23
	coef14 := m10 * m33 - m30 * m13
	coef15 := m10 * m23 - m20 * m13

	coef16 := m20 * m32 - m30 * m22
	coef18 := m10 * m32 - m30 * m12
	coef19 := m10 * m22 - m20 * m12

	coef20 := m20 * m31 - m30 * m21
	coef22 := m10 * m31 - m30 * m11
	coef23 := m10 * m21 - m20 * m11

	fac0 := Vec4T[T]{coef00, coef00, coef02, coef03}
	fac1 := Vec4T[T]{coef04, coef04, coef06, coef07}
	fac2 := Vec4T[T]{coef08, coef08, coef10, coef11}
	fac3 := Vec4T[T]{coef12, coef12, coef14, coef15}
	fac4 := Vec4T[T]{coef16, coef16, coef18, coef19}
	fac5 := Vec4T[T]{coef20, coef20, coef22, coef23}

	vec0 := Vec4T[T]{m10, m00, m00, m00}
	vec1 := Vec4T[T]{m11, m01, m01, m01}
	vec2 := Vec4T[T]{m12, m02, m02, m02}
	vec3 := Vec4T[T]{m13, m03, m03, m03}

	inv0 := vec1 * fac0 - vec2 * fac1 + vec3 * fac2
	inv1 := vec0 * fac0 - vec2 * fac3 + vec3 * fac4
	inv2 := vec0 * fac1 - vec1 * fac3 + vec3 * fac5
	inv3 := vec0 * fac2 - vec1 * fac4 + vec2 * fac5

	sign_a := Vec4T[T]{T(1), T(-1), T(1), T(-1)}
	sign_b := Vec4T[T]{T(-1), T(1), T(-1), T(1)}

	inverse := Mat4T[T]{inv0 * sign_a, inv1 * sign_b, inv2 * sign_a, inv3 * sign_b}

	col0 := Vec4T[T]{inverse.x_axis.x, inverse.y_axis.x, inverse.z_axis.x, inverse.w_axis.x}

	dot0 := a.x_axis * col0
	dot1 := dot0.x + dot0.y + dot0.z + dot0.w
	return inverse.mul_scalar(T(1) / dot1)
}

// inverse returns the inverse. A non-invertible matrix gives a non-finite
// result (`-d volery_math_assert` asserts).
pub fn (a Mat4T[T]) inverse() Mat4T[T] {
	m := a.inverse_raw()
	$if volery_math_assert ? {
		assert m.is_finite(), 'inverse: result is not finite'
	}
	return m
}

// try_inverse returns the inverse, or none if it is not finite.
pub fn (a Mat4T[T]) try_inverse() ?Mat4T[T] {
	m := a.inverse_raw()
	if m.is_finite() {
		return m
	}
	return none
}

// inverse_or_zero returns the inverse, or zero if it is not finite.
pub fn (a Mat4T[T]) inverse_or_zero() Mat4T[T] {
	m := a.inverse_raw()
	return if m.is_finite() { m } else { Mat4T[T]{} }
}

// recip returns 1 / x for every element.
pub fn (a Mat4T[T]) recip() Mat4T[T] {
	return Mat4T[T]{a.x_axis.recip(), a.y_axis.recip(), a.z_axis.recip(), a.w_axis.recip()}
}

// abs returns the absolute value of every element.
pub fn (a Mat4T[T]) abs() Mat4T[T] {
	return Mat4T[T]{a.x_axis.abs(), a.y_axis.abs(), a.z_axis.abs(), a.w_axis.abs()}
}

// abs_diff_eq reports whether every element differs by at most `max_abs_diff`.
pub fn (a Mat4T[T]) abs_diff_eq(b Mat4T[T], max_abs_diff T) bool {
	return a.x_axis.abs_diff_eq(b.x_axis, max_abs_diff)
		&& a.y_axis.abs_diff_eq(b.y_axis, max_abs_diff)
		&& a.z_axis.abs_diff_eq(b.z_axis, max_abs_diff)
		&& a.w_axis.abs_diff_eq(b.w_axis, max_abs_diff)
}

// as_dmat4 converts to DMat4. (`as_mat4`, to the SIMD-layout f32 `Mat4`,
// arrives in T4b.)
pub fn (a Mat4T[T]) as_dmat4() DMat4 {
	return DMat4{a.x_axis.as_dvec4(), a.y_axis.as_dvec4(), a.z_axis.as_dvec4(), a.w_axis.as_dvec4()}
}

// --- formatting -------------------------------------------------------------------

// str formats like glam's `Display`, one bracket per column:
// `[[1, 2, 3, 4], [5, 6, 7, 8], [9, 10, 11, 12], [13, 14, 15, 16]]`.
pub fn (a Mat4T[T]) str() string {
	return '[${a.x_axis.str()}, ${a.y_axis.str()}, ${a.z_axis.str()}, ${a.w_axis.str()}]'
}

// str formats like glam's `Display`: `[[1, 2, 3, 4], …, [13, 14, 15, 16]]`.
pub fn (a DMat4) str() string {
	return Mat4T[f64](a).str()
}

// str_prec formats with `digits` decimals (glam's `{:.N}`).
pub fn (a Mat4T[T]) str_prec(digits int) string {
	return '[${a.x_axis.str_prec(digits)}, ${a.y_axis.str_prec(digits)}, ${a.z_axis.str_prec(digits)}, ${a.w_axis.str_prec(digits)}]'
}
