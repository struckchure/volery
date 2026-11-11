// 3×3 matrices: glam 0.33's `Mat3` and `DMat3` (src/f32/mat3.rs,
// src/f64/dmat3.rs; the two differ only in `Vec3A` / `Mat3A`) as the generic
// `Mat3T[T]`. Column-major; conventions: math/README.md. Euler-angle
// conversions are in euler.v, `Affine2T` ones (`mat3t_from_affine2`,
// `mul_affine2`) in affine2.v; `Vec3A` / `Mat3A` interop arrives in T4b.
module math

// Mat3T is glam's column-major 3×3 matrix over f32 or f64; use the aliases
// `Mat3`, `DMat3`.
pub struct Mat3T[T] {
pub mut:
	x_axis Vec3T[T]
	y_axis Vec3T[T]
	z_axis Vec3T[T]
}

// Mat3 is glam's `Mat3` (f32, 36 bytes).
pub type Mat3 = Mat3T[f32]

// DMat3 is glam's `DMat3` (f64).
pub type DMat3 = Mat3T[f64]

// --- generic constructors (one per glam associated function) ------------------

// mat3t_from_cols creates a matrix from three column vectors.
pub fn mat3t_from_cols[T](x_axis Vec3T[T], y_axis Vec3T[T], z_axis Vec3T[T]) Mat3T[T] {
	return Mat3T[T]{x_axis, y_axis, z_axis}
}

// mat3t_new creates a matrix from its elements in column-major order
// (glam's private `new`).
fn mat3t_new[T](m00 T, m01 T, m02 T, m10 T, m11 T, m12 T, m20 T, m21 T, m22 T) Mat3T[T] {
	return Mat3T[T]{Vec3T[T]{m00, m01, m02}, Vec3T[T]{m10, m11, m12}, Vec3T[T]{m20, m21, m22}}
}

// mat3t_from_rows creates a matrix from three row vectors.
pub fn mat3t_from_rows[T](row0 Vec3T[T], row1 Vec3T[T], row2 Vec3T[T]) Mat3T[T] {
	return mat3t_new[T](row0.x, row1.x, row2.x, row0.y, row1.y, row2.y, row0.z, row1.z,
		row2.z)
}

// mat3t_from_cols_array creates a matrix from nine elements in column-major order.
pub fn mat3t_from_cols_array[T](m [9]T) Mat3T[T] {
	return mat3t_new[T](m[0], m[1], m[2], m[3], m[4], m[5], m[6], m[7], m[8])
}

// mat3t_from_cols_array_2d creates a matrix from three column arrays.
pub fn mat3t_from_cols_array_2d[T](m [3][3]T) Mat3T[T] {
	return Mat3T[T]{Vec3T[T]{m[0][0], m[0][1], m[0][2]}, Vec3T[T]{m[1][0], m[1][1], m[1][2]}, Vec3T[T]{m[2][0], m[2][1], m[2][2]}}
}

// mat3t_from_rows_array creates a matrix from nine elements in row-major order.
pub fn mat3t_from_rows_array[T](m [9]T) Mat3T[T] {
	return mat3t_new[T](m[0], m[3], m[6], m[1], m[4], m[7], m[2], m[5], m[8])
}

// mat3t_from_diagonal creates a matrix with `diagonal` on the diagonal and
// zeros elsewhere (a scale).
pub fn mat3t_from_diagonal[T](diagonal Vec3T[T]) Mat3T[T] {
	return mat3t_new[T](diagonal.x, T(0), T(0), T(0), diagonal.y, T(0), T(0), T(0), diagonal.z)
}

// mat3t_from_axis_angle creates a rotation of `angle` radians around the
// unit `axis`.
pub fn mat3t_from_axis_angle[T](axis Vec3T[T], angle T) Mat3T[T] {
	$if volery_math_assert ? {
		assert axis.is_normalized(), 'from_axis_angle: axis is not normalized'
	}
	sin, cos := s_sin_cos(angle)
	s := axis.mul_scalar(sin)
	sq := axis * axis
	x, y, z := axis.x, axis.y, axis.z
	omc := T(1) - cos
	xyomc := x * y * omc
	xzomc := x * z * omc
	yzomc := y * z * omc
	return Mat3T[T]{Vec3T[T]{sq.x * omc + cos, xyomc + s.z, xzomc - s.y}, Vec3T[T]{xyomc - s.z, sq.y * omc +
		cos, yzomc + s.x}, Vec3T[T]{xzomc + s.y, yzomc - s.x, sq.z * omc + cos}}
}

// mat3t_from_rotation_x creates a rotation of `angle` radians around x.
pub fn mat3t_from_rotation_x[T](angle T) Mat3T[T] {
	sina, cosa := s_sin_cos(angle)
	return Mat3T[T]{Vec3T[T]{T(1), T(0), T(0)}, Vec3T[T]{T(0), cosa, sina}, Vec3T[T]{T(0), -sina, cosa}}
}

// mat3t_from_rotation_y creates a rotation of `angle` radians around y.
pub fn mat3t_from_rotation_y[T](angle T) Mat3T[T] {
	sina, cosa := s_sin_cos(angle)
	return Mat3T[T]{Vec3T[T]{cosa, T(0), -sina}, Vec3T[T]{T(0), T(1), T(0)}, Vec3T[T]{sina, T(0), cosa}}
}

// mat3t_from_rotation_z creates a rotation of `angle` radians around z.
pub fn mat3t_from_rotation_z[T](angle T) Mat3T[T] {
	sina, cosa := s_sin_cos(angle)
	return Mat3T[T]{Vec3T[T]{cosa, sina, T(0)}, Vec3T[T]{-sina, cosa, T(0)}, Vec3T[T]{T(0), T(0), T(1)}}
}

// mat3t_from_translation creates a 2D affine translation.
pub fn mat3t_from_translation[T](translation Vec2T[T]) Mat3T[T] {
	return Mat3T[T]{Vec3T[T]{T(1), T(0), T(0)}, Vec3T[T]{T(0), T(1), T(0)}, Vec3T[T]{translation.x, translation.y, T(1)}}
}

// mat3t_from_angle creates a 2D affine rotation of `angle` radians.
pub fn mat3t_from_angle[T](angle T) Mat3T[T] {
	sin, cos := s_sin_cos(angle)
	return Mat3T[T]{Vec3T[T]{cos, sin, T(0)}, Vec3T[T]{-sin, cos, T(0)}, Vec3T[T]{T(0), T(0), T(1)}}
}

// mat3t_from_scale_angle_translation creates a 2D affine transform that
// scales, rotates by `angle` radians, then translates.
pub fn mat3t_from_scale_angle_translation[T](scale Vec2T[T], angle T, translation Vec2T[T]) Mat3T[T] {
	sin, cos := s_sin_cos(angle)
	return Mat3T[T]{Vec3T[T]{cos * scale.x, sin * scale.x, T(0)}, Vec3T[T]{-sin * scale.y, cos * scale.y, T(0)}, Vec3T[T]{translation.x, translation.y, T(1)}}
}

// mat3t_from_scale creates a 2D affine scale (`-d volery_math_assert`
// checks that a component is non-zero).
pub fn mat3t_from_scale[T](scale Vec2T[T]) Mat3T[T] {
	$if volery_math_assert ? {
		assert scale.cmpne(Vec2T[T]{}).any(), 'from_scale: scale is zero'
	}
	return Mat3T[T]{Vec3T[T]{scale.x, T(0), T(0)}, Vec3T[T]{T(0), scale.y, T(0)}, Vec3T[T]{T(0), T(0), T(1)}}
}

// mat3t_from_quat creates a rotation matrix from the unit quaternion
// `rotation`.
pub fn mat3t_from_quat[T](rotation QuatT[T]) Mat3T[T] {
	$if volery_math_assert ? {
		assert rotation.is_normalized(), 'from_quat: rotation is not normalized'
	}
	x2 := rotation.x + rotation.x
	y2 := rotation.y + rotation.y
	z2 := rotation.z + rotation.z
	xx := rotation.x * x2
	xy := rotation.x * y2
	xz := rotation.x * z2
	yy := rotation.y * y2
	yz := rotation.y * z2
	zz := rotation.z * z2
	wx := rotation.w * x2
	wy := rotation.w * y2
	wz := rotation.w * z2
	return Mat3T[T]{Vec3T[T]{T(1) - (yy + zz), xy + wz, xz - wy}, Vec3T[T]{xy - wz, T(1) - (xx + zz), yz + wx}, Vec3T[T]{xz + wy, yz - wx, T(1) - (xx + yy)}}
}

// mat3t_from_mat2 embeds `m` in the upper-left 2×2, with 1 at (2, 2).
pub fn mat3t_from_mat2[T](m Mat2T[T]) Mat3T[T] {
	return Mat3T[T]{m.x_axis.extend(T(0)), m.y_axis.extend(T(0)), Vec3T[T]{T(0), T(0), T(1)}}
}

// mat3t_from_mat4 takes the upper-left 3×3 of `m` (drops the last row and
// column).
pub fn mat3t_from_mat4[T](m Mat4T[T]) Mat3T[T] {
	return Mat3T[T]{m.x_axis.xyz(), m.y_axis.xyz(), m.z_axis.xyz()}
}

// mat3t_from_mat4_minor takes the 3×3 minor of `m` without column `i` and
// row `j` (each 0 to 3); other indices panic, as in glam.
pub fn mat3t_from_mat4_minor[T](m Mat4T[T], i int, j int) Mat3T[T] {
	if j < 0 || j > 3 {
		panic('index out of bounds')
	}
	return match i {
		0 { Mat3T[T]{vec4_drop(m.y_axis, j), vec4_drop(m.z_axis, j), vec4_drop(m.w_axis, j)} }
		1 { Mat3T[T]{vec4_drop(m.x_axis, j), vec4_drop(m.z_axis, j), vec4_drop(m.w_axis, j)} }
		2 { Mat3T[T]{vec4_drop(m.x_axis, j), vec4_drop(m.y_axis, j), vec4_drop(m.w_axis, j)} }
		3 { Mat3T[T]{vec4_drop(m.x_axis, j), vec4_drop(m.y_axis, j), vec4_drop(m.z_axis, j)} }
		else { panic('index out of bounds') }
	}
}

// vec4_drop returns `v` without component `j` (glam's `yzw`, `xzw`, `xyw`
// and `xyz` swizzles in `from_mat4_minor`).
fn vec4_drop[T](v Vec4T[T], j int) Vec3T[T] {
	return match j {
		0 { Vec3T[T]{v.y, v.z, v.w} }
		1 { Vec3T[T]{v.x, v.z, v.w} }
		2 { Vec3T[T]{v.x, v.y, v.w} }
		else { Vec3T[T]{v.x, v.y, v.z} }
	}
}

// mat3t_from_cols_slice creates a matrix from the first nine elements in
// column-major order; panics if there are fewer, as glam does.
pub fn mat3t_from_cols_slice[T](s []T) Mat3T[T] {
	if s.len < 9 {
		panic('from_cols_slice: expected at least 9 elements, got ${s.len}')
	}
	return mat3t_new[T](s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7], s[8])
}

// mat3t_from_rows_slice creates a matrix from the first nine elements in
// row-major order; panics if there are fewer.
pub fn mat3t_from_rows_slice[T](s []T) Mat3T[T] {
	if s.len < 9 {
		panic('from_rows_slice: expected at least 9 elements, got ${s.len}')
	}
	return mat3t_new[T](s[0], s[3], s[6], s[1], s[4], s[7], s[2], s[5], s[8])
}

// mat3t_look_to_lh creates a left-handed view rotation looking in the unit
// direction `dir` with the unit `up`. glam deprecates it in favour of its
// `camera` module (T3b).
pub fn mat3t_look_to_lh[T](dir Vec3T[T], up Vec3T[T]) Mat3T[T] {
	return mat3t_look_to_rh[T](dir.neg(), up)
}

// mat3t_look_to_rh creates a right-handed view rotation looking in the unit
// direction `dir` with the unit `up`.
pub fn mat3t_look_to_rh[T](dir Vec3T[T], up Vec3T[T]) Mat3T[T] {
	$if volery_math_assert ? {
		assert dir.is_normalized() && up.is_normalized()
	}
	f := dir
	s := f.cross(up).normalize()
	u := s.cross(f)
	return Mat3T[T]{Vec3T[T]{s.x, u.x, -f.x}, Vec3T[T]{s.y, u.y, -f.y}, Vec3T[T]{s.z, u.z, -f.z}}
}

// mat3t_look_at_lh creates a left-handed view rotation from `eye` toward
// `center` with the unit `up`.
pub fn mat3t_look_at_lh[T](eye Vec3T[T], center Vec3T[T], up Vec3T[T]) Mat3T[T] {
	return mat3t_look_to_lh[T]((center - eye).normalize(), up)
}

// mat3t_look_at_rh creates a right-handed view rotation from `eye` toward
// `center` with the unit `up`.
pub fn mat3t_look_at_rh[T](eye Vec3T[T], center Vec3T[T], up Vec3T[T]) Mat3T[T] {
	return mat3t_look_to_rh[T]((center - eye).normalize(), up)
}

// mat3t_sum adds all matrices in `ms` (glam's `Sum`).
pub fn mat3t_sum[T](ms []Mat3T[T]) Mat3T[T] {
	mut acc := Mat3T[T]{}
	for m in ms {
		acc = acc + m
	}
	return acc
}

// mat3t_product multiplies all matrices in `ms` in order (glam's `Product`).
pub fn mat3t_product[T](ms []Mat3T[T]) Mat3T[T] {
	mut acc := mat3t_from_diagonal[T](Vec3T[T]{T(1), T(1), T(1)})
	for m in ms {
		acc = acc * m
	}
	return acc
}

// --- Mat3 and DMat3 constructors and constants -------------------------------------

// mat3 creates a Mat3 from three columns.
pub fn mat3(x_axis Vec3, y_axis Vec3, z_axis Vec3) Mat3 {
	return Mat3{x_axis, y_axis, z_axis}
}

// dmat3 creates a DMat3 from three columns.
pub fn dmat3(x_axis DVec3, y_axis DVec3, z_axis DVec3) DMat3 {
	return DMat3{x_axis, y_axis, z_axis}
}

// mat3_from_cols creates a Mat3 from three columns.
pub fn mat3_from_cols(x_axis Vec3, y_axis Vec3, z_axis Vec3) Mat3 {
	return Mat3{x_axis, y_axis, z_axis}
}

// dmat3_from_cols creates a DMat3 from three columns.
pub fn dmat3_from_cols(x_axis DVec3, y_axis DVec3, z_axis DVec3) DMat3 {
	return DMat3{x_axis, y_axis, z_axis}
}

// mat3_from_rows creates a Mat3 from three rows.
pub fn mat3_from_rows(row0 Vec3, row1 Vec3, row2 Vec3) Mat3 {
	return mat3t_from_rows[f32](row0, row1, row2)
}

// dmat3_from_rows creates a DMat3 from three rows.
pub fn dmat3_from_rows(row0 DVec3, row1 DVec3, row2 DVec3) DMat3 {
	return mat3t_from_rows[f64](row0, row1, row2)
}

// mat3_from_cols_array creates a Mat3 from elements in column-major order.
pub fn mat3_from_cols_array(m [9]f32) Mat3 {
	return mat3t_from_cols_array[f32](m)
}

// dmat3_from_cols_array creates a DMat3 from elements in column-major order.
pub fn dmat3_from_cols_array(m [9]f64) DMat3 {
	return mat3t_from_cols_array[f64](m)
}

// mat3_from_cols_array_2d creates a Mat3 from three column arrays.
pub fn mat3_from_cols_array_2d(m [3][3]f32) Mat3 {
	return mat3t_from_cols_array_2d[f32](m)
}

// dmat3_from_cols_array_2d creates a DMat3 from three column arrays.
pub fn dmat3_from_cols_array_2d(m [3][3]f64) DMat3 {
	return mat3t_from_cols_array_2d[f64](m)
}

// mat3_from_rows_array creates a Mat3 from elements in row-major order.
pub fn mat3_from_rows_array(m [9]f32) Mat3 {
	return mat3t_from_rows_array[f32](m)
}

// dmat3_from_rows_array creates a DMat3 from elements in row-major order.
pub fn dmat3_from_rows_array(m [9]f64) DMat3 {
	return mat3t_from_rows_array[f64](m)
}

// mat3_from_diagonal creates a diagonal Mat3.
pub fn mat3_from_diagonal(diagonal Vec3) Mat3 {
	return mat3t_from_diagonal[f32](diagonal)
}

// dmat3_from_diagonal creates a diagonal DMat3.
pub fn dmat3_from_diagonal(diagonal DVec3) DMat3 {
	return mat3t_from_diagonal[f64](diagonal)
}

// mat3_from_axis_angle creates a Mat3 rotating `angle` radians around the unit `axis`.
pub fn mat3_from_axis_angle(axis Vec3, angle f32) Mat3 {
	return mat3t_from_axis_angle[f32](axis, angle)
}

// dmat3_from_axis_angle creates a DMat3 rotating `angle` radians around the unit `axis`.
pub fn dmat3_from_axis_angle(axis DVec3, angle f64) DMat3 {
	return mat3t_from_axis_angle[f64](axis, angle)
}

// mat3_from_rotation_x creates a Mat3 rotating `angle` radians around x.
pub fn mat3_from_rotation_x(angle f32) Mat3 {
	return mat3t_from_rotation_x[f32](angle)
}

// dmat3_from_rotation_x creates a DMat3 rotating `angle` radians around x.
pub fn dmat3_from_rotation_x(angle f64) DMat3 {
	return mat3t_from_rotation_x[f64](angle)
}

// mat3_from_rotation_y creates a Mat3 rotating `angle` radians around y.
pub fn mat3_from_rotation_y(angle f32) Mat3 {
	return mat3t_from_rotation_y[f32](angle)
}

// dmat3_from_rotation_y creates a DMat3 rotating `angle` radians around y.
pub fn dmat3_from_rotation_y(angle f64) DMat3 {
	return mat3t_from_rotation_y[f64](angle)
}

// mat3_from_rotation_z creates a Mat3 rotating `angle` radians around z.
pub fn mat3_from_rotation_z(angle f32) Mat3 {
	return mat3t_from_rotation_z[f32](angle)
}

// dmat3_from_rotation_z creates a DMat3 rotating `angle` radians around z.
pub fn dmat3_from_rotation_z(angle f64) DMat3 {
	return mat3t_from_rotation_z[f64](angle)
}

// mat3_from_translation creates a Mat3 2D affine translation.
pub fn mat3_from_translation(translation Vec2) Mat3 {
	return mat3t_from_translation[f32](translation)
}

// dmat3_from_translation creates a DMat3 2D affine translation.
pub fn dmat3_from_translation(translation DVec2) DMat3 {
	return mat3t_from_translation[f64](translation)
}

// mat3_from_angle creates a Mat3 2D affine rotation of `angle` radians.
pub fn mat3_from_angle(angle f32) Mat3 {
	return mat3t_from_angle[f32](angle)
}

// dmat3_from_angle creates a DMat3 2D affine rotation of `angle` radians.
pub fn dmat3_from_angle(angle f64) DMat3 {
	return mat3t_from_angle[f64](angle)
}

// mat3_from_scale_angle_translation creates a Mat3 2D affine transform.
pub fn mat3_from_scale_angle_translation(scale Vec2, angle f32, translation Vec2) Mat3 {
	return mat3t_from_scale_angle_translation[f32](scale, angle, translation)
}

// dmat3_from_scale_angle_translation creates a DMat3 2D affine transform.
pub fn dmat3_from_scale_angle_translation(scale DVec2, angle f64, translation DVec2) DMat3 {
	return mat3t_from_scale_angle_translation[f64](scale, angle, translation)
}

// mat3_from_scale creates a Mat3 2D affine scale.
pub fn mat3_from_scale(scale Vec2) Mat3 {
	return mat3t_from_scale[f32](scale)
}

// dmat3_from_scale creates a DMat3 2D affine scale.
pub fn dmat3_from_scale(scale DVec2) DMat3 {
	return mat3t_from_scale[f64](scale)
}

// dmat3_from_quat creates a DMat3 rotation from a unit DQuat.
pub fn dmat3_from_quat(rotation DQuat) DMat3 {
	return mat3t_from_quat[f64](rotation)
}

// dmat3_from_mat2 embeds a DMat2 in a DMat3. (`mat3_from_mat2` takes the
// SIMD-layout f32 `Mat2` and arrives in T4b; `mat3t_from_mat2[f32]` works now.)
pub fn dmat3_from_mat2(m DMat2) DMat3 {
	return mat3t_from_mat2[f64](m)
}

// dmat3_from_mat4 takes the upper-left 3×3 of a DMat4. (`mat3_from_mat4`
// takes the SIMD-layout f32 `Mat4` and arrives in T4b; `mat3t_from_mat4[f32]`
// works now.)
pub fn dmat3_from_mat4(m DMat4) DMat3 {
	return mat3t_from_mat4[f64](m)
}

// dmat3_from_mat4_minor takes the 3×3 minor of a DMat4 without column `i`
// and row `j`.
pub fn dmat3_from_mat4_minor(m DMat4, i int, j int) DMat3 {
	return mat3t_from_mat4_minor[f64](m, i, j)
}

// mat3_from_cols_slice creates a Mat3 from a column-major slice.
pub fn mat3_from_cols_slice(s []f32) Mat3 {
	return mat3t_from_cols_slice[f32](s)
}

// dmat3_from_cols_slice creates a DMat3 from a column-major slice.
pub fn dmat3_from_cols_slice(s []f64) DMat3 {
	return mat3t_from_cols_slice[f64](s)
}

// mat3_from_rows_slice creates a Mat3 from a row-major slice.
pub fn mat3_from_rows_slice(s []f32) Mat3 {
	return mat3t_from_rows_slice[f32](s)
}

// dmat3_from_rows_slice creates a DMat3 from a row-major slice.
pub fn dmat3_from_rows_slice(s []f64) DMat3 {
	return mat3t_from_rows_slice[f64](s)
}

// mat3_look_to_lh creates a left-handed Mat3 view rotation.
pub fn mat3_look_to_lh(dir Vec3, up Vec3) Mat3 {
	return mat3t_look_to_lh[f32](dir, up)
}

// dmat3_look_to_lh creates a left-handed DMat3 view rotation.
pub fn dmat3_look_to_lh(dir DVec3, up DVec3) DMat3 {
	return mat3t_look_to_lh[f64](dir, up)
}

// mat3_look_to_rh creates a right-handed Mat3 view rotation.
pub fn mat3_look_to_rh(dir Vec3, up Vec3) Mat3 {
	return mat3t_look_to_rh[f32](dir, up)
}

// dmat3_look_to_rh creates a right-handed DMat3 view rotation.
pub fn dmat3_look_to_rh(dir DVec3, up DVec3) DMat3 {
	return mat3t_look_to_rh[f64](dir, up)
}

// mat3_look_at_lh creates a left-handed Mat3 view rotation from `eye` toward `center`.
pub fn mat3_look_at_lh(eye Vec3, center Vec3, up Vec3) Mat3 {
	return mat3t_look_at_lh[f32](eye, center, up)
}

// dmat3_look_at_lh creates a left-handed DMat3 view rotation from `eye` toward `center`.
pub fn dmat3_look_at_lh(eye DVec3, center DVec3, up DVec3) DMat3 {
	return mat3t_look_at_lh[f64](eye, center, up)
}

// mat3_look_at_rh creates a right-handed Mat3 view rotation from `eye` toward `center`.
pub fn mat3_look_at_rh(eye Vec3, center Vec3, up Vec3) Mat3 {
	return mat3t_look_at_rh[f32](eye, center, up)
}

// dmat3_look_at_rh creates a right-handed DMat3 view rotation from `eye` toward `center`.
pub fn dmat3_look_at_rh(eye DVec3, center DVec3, up DVec3) DMat3 {
	return mat3t_look_at_rh[f64](eye, center, up)
}

pub const mat3_zero = Mat3{vec3_zero, vec3_zero, vec3_zero}
pub const mat3_identity = Mat3{vec3_x, vec3_y, vec3_z}
pub const mat3_nan = Mat3{vec3_nan, vec3_nan, vec3_nan}

pub const dmat3_zero = DMat3{dvec3_zero, dvec3_zero, dvec3_zero}
pub const dmat3_identity = DMat3{dvec3_x, dvec3_y, dvec3_z}
pub const dmat3_nan = DMat3{dvec3_nan, dvec3_nan, dvec3_nan}

// --- operators --------------------------------------------------------------------

// + adds element-wise.
pub fn (a Mat3T[T]) + (b Mat3T[T]) Mat3T[T] {
	return Mat3T[T]{a.x_axis + b.x_axis, a.y_axis + b.y_axis, a.z_axis + b.z_axis}
}

// - subtracts element-wise.
pub fn (a Mat3T[T]) - (b Mat3T[T]) Mat3T[T] {
	return Mat3T[T]{a.x_axis - b.x_axis, a.y_axis - b.y_axis, a.z_axis - b.z_axis}
}

// * is the matrix product.
pub fn (a Mat3T[T]) * (b Mat3T[T]) Mat3T[T] {
	return Mat3T[T]{a.mul_vec3(b.x_axis), a.mul_vec3(b.y_axis), a.mul_vec3(b.z_axis)}
}

// neg negates every element (glam's unary `-`).
pub fn (a Mat3T[T]) neg() Mat3T[T] {
	return Mat3T[T]{a.x_axis.neg(), a.y_axis.neg(), a.z_axis.neg()}
}

// mul_mat3 is the matrix product `a * b`.
pub fn (a Mat3T[T]) mul_mat3(b Mat3T[T]) Mat3T[T] {
	return a * b
}

// add_mat3 adds element-wise (`a + b`).
pub fn (a Mat3T[T]) add_mat3(b Mat3T[T]) Mat3T[T] {
	return a + b
}

// sub_mat3 subtracts element-wise (`a - b`).
pub fn (a Mat3T[T]) sub_mat3(b Mat3T[T]) Mat3T[T] {
	return a - b
}

// mul_vec3 transforms `v` (glam's `m * v`).
pub fn (a Mat3T[T]) mul_vec3(v Vec3T[T]) Vec3T[T] {
	mut res := a.x_axis.mul_scalar(v.x)
	res = res + a.y_axis.mul_scalar(v.y)
	res = res + a.z_axis.mul_scalar(v.z)
	return res
}

// mul_transpose_vec3 transforms `v` by the transpose (`transpose() * v`).
pub fn (a Mat3T[T]) mul_transpose_vec3(v Vec3T[T]) Vec3T[T] {
	return Vec3T[T]{a.x_axis.dot(v), a.y_axis.dot(v), a.z_axis.dot(v)}
}

// mul_scalar multiplies every element by `s` (glam's `m * s`, `s * m`).
pub fn (a Mat3T[T]) mul_scalar(s T) Mat3T[T] {
	return Mat3T[T]{a.x_axis.mul_scalar(s), a.y_axis.mul_scalar(s), a.z_axis.mul_scalar(s)}
}

// div_scalar divides every element by `s` (glam's `m / s`).
pub fn (a Mat3T[T]) div_scalar(s T) Mat3T[T] {
	d := Vec3T[T]{s, s, s}
	return Mat3T[T]{a.x_axis / d, a.y_axis / d, a.z_axis / d}
}

// rdiv_scalar divides `s` by every element (glam's `s / m`).
pub fn (a Mat3T[T]) rdiv_scalar(s T) Mat3T[T] {
	n := Vec3T[T]{s, s, s}
	return Mat3T[T]{n / a.x_axis, n / a.y_axis, n / a.z_axis}
}

// mul_diagonal_scale scales column i by `scale`'s component i (`m *
// from_diagonal(scale)`).
pub fn (a Mat3T[T]) mul_diagonal_scale(scale Vec3T[T]) Mat3T[T] {
	return Mat3T[T]{a.x_axis.mul_scalar(scale.x), a.y_axis.mul_scalar(scale.y), a.z_axis.mul_scalar(scale.z)}
}

// transform_point2 applies the 2D affine transform to the point `p`
// (`-d volery_math_assert` checks that the last row is (0, 0, 1)).
pub fn (a Mat3T[T]) transform_point2(p Vec2T[T]) Vec2T[T] {
	$if volery_math_assert ? {
		assert a.row(2).abs_diff_eq(Vec3T[T]{T(0), T(0), T(1)}, T(1e-6))
	}
	return Mat2T[T]{a.x_axis.xy(), a.y_axis.xy()}.mul_vec2(p) + a.z_axis.xy()
}

// transform_vector2 applies the 2D affine transform to the vector `v`,
// ignoring the translation.
pub fn (a Mat3T[T]) transform_vector2(v Vec2T[T]) Vec2T[T] {
	$if volery_math_assert ? {
		assert a.row(2).abs_diff_eq(Vec3T[T]{T(0), T(0), T(1)}, T(1e-6))
	}
	return Mat2T[T]{a.x_axis.xy(), a.y_axis.xy()}.mul_vec2(v)
}

// --- accessors --------------------------------------------------------------------

// to_cols_array returns the elements in column-major order.
pub fn (a Mat3T[T]) to_cols_array() [9]T {
	return [a.x_axis.x, a.x_axis.y, a.x_axis.z, a.y_axis.x, a.y_axis.y, a.y_axis.z, a.z_axis.x,
		a.z_axis.y, a.z_axis.z]!
}

// to_cols_array_2d returns the columns as arrays.
pub fn (a Mat3T[T]) to_cols_array_2d() [3][3]T {
	return [a.x_axis.to_array(), a.y_axis.to_array(), a.z_axis.to_array()]!
}

// to_rows_array returns the elements in row-major order.
pub fn (a Mat3T[T]) to_rows_array() [9]T {
	return [a.x_axis.x, a.y_axis.x, a.z_axis.x, a.x_axis.y, a.y_axis.y, a.z_axis.y, a.x_axis.z,
		a.y_axis.z, a.z_axis.z]!
}

// write_cols_to_slice writes the elements in column-major order to the first
// nine elements of `s`; panics if there are fewer.
pub fn (a Mat3T[T]) write_cols_to_slice(mut s []T) {
	if s.len < 9 {
		panic('write_cols_to_slice: expected at least 9 elements, got ${s.len}')
	}
	s[0] = a.x_axis.x
	s[1] = a.x_axis.y
	s[2] = a.x_axis.z
	s[3] = a.y_axis.x
	s[4] = a.y_axis.y
	s[5] = a.y_axis.z
	s[6] = a.z_axis.x
	s[7] = a.z_axis.y
	s[8] = a.z_axis.z
}

// col returns column `index` (0 to 2); other indices panic.
pub fn (a Mat3T[T]) col(index int) Vec3T[T] {
	return match index {
		0 { a.x_axis }
		1 { a.y_axis }
		2 { a.z_axis }
		else { panic('index out of bounds') }
	}
}

// col_mut returns a reference to column `index` (0 to 2); other indices panic.
pub fn (mut a Mat3T[T]) col_mut(index int) &Vec3T[T] {
	return match index {
		0 { &a.x_axis }
		1 { &a.y_axis }
		2 { &a.z_axis }
		else { panic('index out of bounds') }
	}
}

// row returns row `index` (0 to 2); other indices panic.
pub fn (a Mat3T[T]) row(index int) Vec3T[T] {
	return match index {
		0 { Vec3T[T]{a.x_axis.x, a.y_axis.x, a.z_axis.x} }
		1 { Vec3T[T]{a.x_axis.y, a.y_axis.y, a.z_axis.y} }
		2 { Vec3T[T]{a.x_axis.z, a.y_axis.z, a.z_axis.z} }
		else { panic('index out of bounds') }
	}
}

// set_row sets row `index` (0 to 2); other indices panic.
pub fn (mut a Mat3T[T]) set_row(index int, row Vec3T[T]) {
	match index {
		0 {
			a.x_axis.x = row.x
			a.y_axis.x = row.y
			a.z_axis.x = row.z
		}
		1 {
			a.x_axis.y = row.x
			a.y_axis.y = row.y
			a.z_axis.y = row.z
		}
		2 {
			a.x_axis.z = row.x
			a.y_axis.z = row.y
			a.z_axis.z = row.z
		}
		else {
			panic('index out of bounds')
		}
	}
}

// diagonal returns the diagonal elements.
pub fn (a Mat3T[T]) diagonal() Vec3T[T] {
	return Vec3T[T]{a.x_axis.x, a.y_axis.y, a.z_axis.z}
}

// --- maths ------------------------------------------------------------------------

// is_finite reports whether every element is finite.
pub fn (a Mat3T[T]) is_finite() bool {
	return a.x_axis.is_finite() && a.y_axis.is_finite() && a.z_axis.is_finite()
}

// is_nan reports whether any element is NaN.
pub fn (a Mat3T[T]) is_nan() bool {
	return a.x_axis.is_nan() || a.y_axis.is_nan() || a.z_axis.is_nan()
}

// transpose swaps rows and columns.
pub fn (a Mat3T[T]) transpose() Mat3T[T] {
	return Mat3T[T]{Vec3T[T]{a.x_axis.x, a.y_axis.x, a.z_axis.x}, Vec3T[T]{a.x_axis.y, a.y_axis.y, a.z_axis.y}, Vec3T[T]{a.x_axis.z, a.y_axis.z, a.z_axis.z}}
}

// determinant returns the determinant (`x · (y × z)`).
pub fn (a Mat3T[T]) determinant() T {
	return a.x_axis.dot(a.y_axis.cross(a.z_axis))
}

// inverse_raw computes the inverse without checking it (glam's
// `inverse_checked` body).
fn (a Mat3T[T]) inverse_raw() Mat3T[T] {
	tmp0 := a.y_axis.cross(a.z_axis)
	tmp1 := a.z_axis.cross(a.x_axis)
	tmp2 := a.x_axis.cross(a.y_axis)
	d := T(1) / a.x_axis.dot(tmp0)
	inv_det := Vec3T[T]{d, d, d}
	return Mat3T[T]{tmp0 * inv_det, tmp1 * inv_det, tmp2 * inv_det}.transpose()
}

// inverse returns the inverse. A non-invertible matrix gives a non-finite
// result (`-d volery_math_assert` asserts).
pub fn (a Mat3T[T]) inverse() Mat3T[T] {
	m := a.inverse_raw()
	$if volery_math_assert ? {
		assert m.is_finite(), 'inverse: result is not finite'
	}
	return m
}

// try_inverse returns the inverse, or none if it is not finite.
pub fn (a Mat3T[T]) try_inverse() ?Mat3T[T] {
	m := a.inverse_raw()
	if m.is_finite() {
		return m
	}
	return none
}

// inverse_or_zero returns the inverse, or zero if it is not finite.
pub fn (a Mat3T[T]) inverse_or_zero() Mat3T[T] {
	m := a.inverse_raw()
	return if m.is_finite() { m } else { Mat3T[T]{} }
}

// recip returns 1 / x for every element.
pub fn (a Mat3T[T]) recip() Mat3T[T] {
	return Mat3T[T]{a.x_axis.recip(), a.y_axis.recip(), a.z_axis.recip()}
}

// abs returns the absolute value of every element.
pub fn (a Mat3T[T]) abs() Mat3T[T] {
	return Mat3T[T]{a.x_axis.abs(), a.y_axis.abs(), a.z_axis.abs()}
}

// abs_diff_eq reports whether every element differs by at most `max_abs_diff`.
pub fn (a Mat3T[T]) abs_diff_eq(b Mat3T[T], max_abs_diff T) bool {
	return a.x_axis.abs_diff_eq(b.x_axis, max_abs_diff)
		&& a.y_axis.abs_diff_eq(b.y_axis, max_abs_diff)
		&& a.z_axis.abs_diff_eq(b.z_axis, max_abs_diff)
}

// as_mat3 converts to Mat3.
pub fn (a Mat3T[T]) as_mat3() Mat3 {
	return Mat3{a.x_axis.as_vec3(), a.y_axis.as_vec3(), a.z_axis.as_vec3()}
}

// as_dmat3 converts to DMat3.
pub fn (a Mat3T[T]) as_dmat3() DMat3 {
	return DMat3{a.x_axis.as_dvec3(), a.y_axis.as_dvec3(), a.z_axis.as_dvec3()}
}

// --- formatting -------------------------------------------------------------------

// str formats like glam's `Display`, one bracket per column:
// `[[1, 2, 3], [4, 5, 6], [7, 8, 9]]`.
pub fn (a Mat3T[T]) str() string {
	return '[${a.x_axis.str()}, ${a.y_axis.str()}, ${a.z_axis.str()}]'
}

// str formats like glam's `Display`: `[[1, 2, 3], [4, 5, 6], [7, 8, 9]]`.
pub fn (a Mat3) str() string {
	return Mat3T[f32](a).str()
}

// str formats like glam's `Display`: `[[1, 2, 3], [4, 5, 6], [7, 8, 9]]`.
pub fn (a DMat3) str() string {
	return Mat3T[f64](a).str()
}

// str_prec formats with `digits` decimals (glam's `{:.N}`).
pub fn (a Mat3T[T]) str_prec(digits int) string {
	return '[${a.x_axis.str_prec(digits)}, ${a.y_axis.str_prec(digits)}, ${a.z_axis.str_prec(digits)}]'
}
