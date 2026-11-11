// glam 0.33's f32 `Mat4` (src/f32/scalar/mat4.rs for the maths): a
// column-major 4×4 f32 matrix whose columns are the 16-byte `Vec4`, so 64
// bytes and 16-byte aligned. The methods forward to `Mat4T[f32]` through
// by-value conversions, so the maths has one source (README, T4 convention).
// The constructor wrappers mirror the `dmat4_*` ones and the methods below
// the marker are generated from mat4.v's, euler.v's and affine3.v's
// signatures (README, T4b).
module math

// Mat4 is glam's 16-byte-aligned column-major 4×4 f32 matrix.
@[aligned: 16]
pub struct Mat4 {
pub mut:
	x_axis Vec4
	y_axis Vec4
	z_axis Vec4
	w_axis Vec4
}

fn (a Mat4) t() Mat4T[f32] {
	return Mat4T[f32]{a.x_axis.t(), a.y_axis.t(), a.z_axis.t(), a.w_axis.t()}
}

fn mat4_from_t(m Mat4T[f32]) Mat4 {
	return Mat4{vec4_from_t(m.x_axis), vec4_from_t(m.y_axis), vec4_from_t(m.z_axis), vec4_from_t(m.w_axis)}
}

// to_mat4t converts to the generic `Mat4T[f32]`, for generic code and the
// camera module; `Mat4T[f32].as_mat4()` converts back.
pub fn (a Mat4) to_mat4t() Mat4T[f32] {
	return a.t()
}

// as_mat4 converts to the SIMD-layout f32 Mat4 (glam's `DMat4::as_mat4`).
pub fn (a Mat4T[T]) as_mat4() Mat4 {
	return Mat4{a.x_axis.as_vec4(), a.y_axis.as_vec4(), a.z_axis.as_vec4(), a.w_axis.as_vec4()}
}

// --- constructors (module-level, as for every type) ------------------------

// mat4 creates a Mat4 from four columns.
pub fn mat4(x_axis Vec4, y_axis Vec4, z_axis Vec4, w_axis Vec4) Mat4 {
	return Mat4{x_axis, y_axis, z_axis, w_axis}
}

// mat4_from_cols creates a Mat4 from four columns.
pub fn mat4_from_cols(x_axis Vec4, y_axis Vec4, z_axis Vec4, w_axis Vec4) Mat4 {
	return Mat4{x_axis, y_axis, z_axis, w_axis}
}

// mat4_from_mat3a creates a Mat4 affine transform from a Mat3A.
pub fn mat4_from_mat3a(m Mat3A) Mat4 {
	return mat4_from_t(mat4t_from_mat3[f32](m.t()))
}

// mat4_sum adds all matrices in `ms` (glam's `Sum`).
pub fn mat4_sum(ms []Mat4) Mat4 {
	mut acc := mat4_zero
	for m in ms {
		acc = acc + m
	}
	return acc
}

// mat4_product multiplies all matrices in `ms` in order (glam's `Product`).
pub fn mat4_product(ms []Mat4) Mat4 {
	mut acc := mat4_identity
	for m in ms {
		acc = acc * m
	}
	return acc
}

// mat3_from_mat4 takes the upper-left 3×3 of a Mat4 (glam's `Mat3::from_mat4`).
pub fn mat3_from_mat4(m Mat4) Mat3 {
	return mat3t_from_mat4[f32](m.t())
}

// mat3_from_mat4_minor removes column `i` and row `j` of a Mat4; both must be
// below 4 (glam's `Mat3::from_mat4_minor`).
pub fn mat3_from_mat4_minor(m Mat4, i int, j int) Mat3 {
	return mat3t_from_mat4_minor[f32](m.t(), i, j)
}

// affine3_from_mat4 takes the affine part of a Mat4 (glam's `Affine3::from_mat4`).
pub fn affine3_from_mat4(m Mat4) Affine3 {
	return affine3t_from_mat4[f32](m.t())
}

// --- constants -----------------------------------------------------------------

pub const mat4_zero = Mat4{vec4_zero, vec4_zero, vec4_zero, vec4_zero}
pub const mat4_identity = Mat4{vec4_x, vec4_y, vec4_z, vec4_w}
pub const mat4_nan = Mat4{vec4_nan, vec4_nan, vec4_nan, vec4_nan}

// --- methods whose types differ from Mat4T's -----------------------------------

// col_mut returns a reference to column `index` (0 to 3); other indices panic.
pub fn (mut a Mat4) col_mut(index int) &Vec4 {
	return match index {
		0 { &a.x_axis }
		1 { &a.y_axis }
		2 { &a.z_axis }
		3 { &a.w_axis }
		else { panic('index out of bounds') }
	}
}

// set_row sets row `index` (0 to 3); other indices panic.
pub fn (mut a Mat4) set_row(index int, row Vec4) {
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

// to_scale_rotation_translation decomposes an affine transform into scale,
// rotation and translation (glam's `to_scale_rotation_translation`); the
// scale must be non-zero (`-d volery_math_assert` checks).
pub fn (a Mat4) to_scale_rotation_translation() (Vec3, Quat, Vec3) {
	scale, rotation, translation := a.t().to_scale_rotation_translation()
	return scale, quat_from_t(rotation), translation
}

// project_point3a transforms a Vec3A as a point with perspective divide.
pub fn (a Mat4) project_point3a(p Vec3A) Vec3A {
	return vec3a_from_t(a.t().project_point3(p.t()))
}

// transform_point3a transforms a Vec3A as a point (w = 1); the matrix must
// be affine.
pub fn (a Mat4) transform_point3a(p Vec3A) Vec3A {
	return vec3a_from_t(a.t().transform_point3(p.t()))
}

// transform_vector3a transforms a Vec3A as a direction (w = 0); the matrix
// must be affine.
pub fn (a Mat4) transform_vector3a(v Vec3A) Vec3A {
	return vec3a_from_t(a.t().transform_vector3(v.t()))
}

// str formats like glam's `Display`, one bracket per column.
pub fn (a Mat4) str() string {
	return a.t().str()
}

// --- constructor wrappers (mirroring the dmat4_* ones) ---------------------------

// mat4_from_rows creates a Mat4 from four rows.
pub fn mat4_from_rows(row0 Vec4, row1 Vec4, row2 Vec4, row3 Vec4) Mat4 {
	return mat4_from_t(mat4t_from_rows[f32](row0.t(), row1.t(), row2.t(), row3.t()))
}

// mat4_from_cols_array creates a Mat4 from elements in column-major order.
pub fn mat4_from_cols_array(m [16]f32) Mat4 {
	return mat4_from_t(mat4t_from_cols_array[f32](m))
}

// mat4_from_cols_array_2d creates a Mat4 from four column arrays.
pub fn mat4_from_cols_array_2d(m [4][4]f32) Mat4 {
	return mat4_from_t(mat4t_from_cols_array_2d[f32](m))
}

// mat4_from_rows_array creates a Mat4 from elements in row-major order.
pub fn mat4_from_rows_array(m [16]f32) Mat4 {
	return mat4_from_t(mat4t_from_rows_array[f32](m))
}

// mat4_from_diagonal creates a diagonal Mat4.
pub fn mat4_from_diagonal(diagonal Vec4) Mat4 {
	return mat4_from_t(mat4t_from_diagonal[f32](diagonal.t()))
}

// mat4_from_mat3 creates a Mat4 affine transform from a DMat3.
pub fn mat4_from_mat3(m Mat3) Mat4 {
	return mat4_from_t(mat4t_from_mat3[f32](m))
}

// mat4_from_mat3_translation creates a Mat4 affine transform from a DMat3
// and a translation.
pub fn mat4_from_mat3_translation(mat3 Mat3, translation Vec3) Mat4 {
	return mat4_from_t(mat4t_from_mat3_translation[f32](mat3, translation))
}

// mat4_from_quat creates a Mat4 rotation from a unit DQuat.
pub fn mat4_from_quat(rotation Quat) Mat4 {
	return mat4_from_t(mat4t_from_quat[f32](rotation.t()))
}

// mat4_from_rotation_translation creates a Mat4 that rotates, then translates.
pub fn mat4_from_rotation_translation(rotation Quat, translation Vec3) Mat4 {
	return mat4_from_t(mat4t_from_rotation_translation[f32](rotation.t(), translation))
}

// mat4_from_scale_rotation_translation creates a Mat4 that scales,
// rotates, then translates.
pub fn mat4_from_scale_rotation_translation(scale Vec3, rotation Quat, translation Vec3) Mat4 {
	return mat4_from_t(mat4t_from_scale_rotation_translation[f32](scale, rotation.t(), translation))
}

// mat4_from_translation creates a Mat4 affine translation.
pub fn mat4_from_translation(translation Vec3) Mat4 {
	return mat4_from_t(mat4t_from_translation[f32](translation))
}

// mat4_from_axis_angle creates a Mat4 rotating `angle` radians around the unit `axis`.
pub fn mat4_from_axis_angle(axis Vec3, angle f32) Mat4 {
	return mat4_from_t(mat4t_from_axis_angle[f32](axis, angle))
}

// mat4_from_rotation_x creates a Mat4 rotating `angle` radians around x.
pub fn mat4_from_rotation_x(angle f32) Mat4 {
	return mat4_from_t(mat4t_from_rotation_x[f32](angle))
}

// mat4_from_rotation_y creates a Mat4 rotating `angle` radians around y.
pub fn mat4_from_rotation_y(angle f32) Mat4 {
	return mat4_from_t(mat4t_from_rotation_y[f32](angle))
}

// mat4_from_rotation_z creates a Mat4 rotating `angle` radians around z.
pub fn mat4_from_rotation_z(angle f32) Mat4 {
	return mat4_from_t(mat4t_from_rotation_z[f32](angle))
}

// mat4_from_scale creates a Mat4 affine scale.
pub fn mat4_from_scale(scale Vec3) Mat4 {
	return mat4_from_t(mat4t_from_scale[f32](scale))
}

// mat4_from_cols_slice creates a Mat4 from a column-major slice.
pub fn mat4_from_cols_slice(s []f32) Mat4 {
	return mat4_from_t(mat4t_from_cols_slice[f32](s))
}

// mat4_from_rows_slice creates a Mat4 from a row-major slice.
pub fn mat4_from_rows_slice(s []f32) Mat4 {
	return mat4_from_t(mat4t_from_rows_slice[f32](s))
}

// mat4_look_to_lh creates a left-handed Mat4 view matrix (deprecated in glam).
pub fn mat4_look_to_lh(eye Vec3, dir Vec3, up Vec3) Mat4 {
	return mat4_from_t(mat4t_look_to_lh[f32](eye, dir, up))
}

// mat4_look_to_rh creates a right-handed Mat4 view matrix (deprecated in glam).
pub fn mat4_look_to_rh(eye Vec3, dir Vec3, up Vec3) Mat4 {
	return mat4_from_t(mat4t_look_to_rh[f32](eye, dir, up))
}

// mat4_look_at_lh creates a left-handed Mat4 view matrix (deprecated in glam).
pub fn mat4_look_at_lh(eye Vec3, center Vec3, up Vec3) Mat4 {
	return mat4_from_t(mat4t_look_at_lh[f32](eye, center, up))
}

// mat4_look_at_rh creates a right-handed Mat4 view matrix (deprecated in glam).
pub fn mat4_look_at_rh(eye Vec3, center Vec3, up Vec3) Mat4 {
	return mat4_from_t(mat4t_look_at_rh[f32](eye, center, up))
}

// mat4_frustum_rh_gl creates a right-handed OpenGL frustum (deprecated in glam).
pub fn mat4_frustum_rh_gl(left f32, right f32, bottom f32, top f32, z_near f32, z_far f32) Mat4 {
	return mat4_from_t(mat4t_frustum_rh_gl[f32](left, right, bottom, top, z_near, z_far))
}

// mat4_frustum_lh creates a left-handed [0, 1] frustum (deprecated in glam).
pub fn mat4_frustum_lh(left f32, right f32, bottom f32, top f32, z_near f32, z_far f32) Mat4 {
	return mat4_from_t(mat4t_frustum_lh[f32](left, right, bottom, top, z_near, z_far))
}

// mat4_frustum_rh creates a right-handed [0, 1] frustum (deprecated in glam).
pub fn mat4_frustum_rh(left f32, right f32, bottom f32, top f32, z_near f32, z_far f32) Mat4 {
	return mat4_from_t(mat4t_frustum_rh[f32](left, right, bottom, top, z_near, z_far))
}

// mat4_perspective_rh_gl creates a right-handed OpenGL perspective (deprecated in glam).
pub fn mat4_perspective_rh_gl(fov_y_radians f32, aspect_ratio f32, z_near f32, z_far f32) Mat4 {
	return mat4_from_t(mat4t_perspective_rh_gl[f32](fov_y_radians, aspect_ratio, z_near, z_far))
}

// mat4_perspective_lh creates a left-handed [0, 1] perspective (deprecated in glam).
pub fn mat4_perspective_lh(fov_y_radians f32, aspect_ratio f32, z_near f32, z_far f32) Mat4 {
	return mat4_from_t(mat4t_perspective_lh[f32](fov_y_radians, aspect_ratio, z_near, z_far))
}

// mat4_perspective_rh creates a right-handed [0, 1] perspective (deprecated in glam).
pub fn mat4_perspective_rh(fov_y_radians f32, aspect_ratio f32, z_near f32, z_far f32) Mat4 {
	return mat4_from_t(mat4t_perspective_rh[f32](fov_y_radians, aspect_ratio, z_near, z_far))
}

// mat4_perspective_infinite_lh creates a left-handed infinite perspective
// (deprecated in glam).
pub fn mat4_perspective_infinite_lh(fov_y_radians f32, aspect_ratio f32, z_near f32) Mat4 {
	return mat4_from_t(mat4t_perspective_infinite_lh[f32](fov_y_radians, aspect_ratio, z_near))
}

// mat4_perspective_infinite_reverse_lh creates a left-handed infinite
// reverse-depth perspective (deprecated in glam).
pub fn mat4_perspective_infinite_reverse_lh(fov_y_radians f32, aspect_ratio f32, z_near f32) Mat4 {
	return mat4_from_t(mat4t_perspective_infinite_reverse_lh[f32](fov_y_radians, aspect_ratio, z_near))
}

// mat4_perspective_infinite_rh creates a right-handed infinite perspective
// (deprecated in glam).
pub fn mat4_perspective_infinite_rh(fov_y_radians f32, aspect_ratio f32, z_near f32) Mat4 {
	return mat4_from_t(mat4t_perspective_infinite_rh[f32](fov_y_radians, aspect_ratio, z_near))
}

// mat4_perspective_infinite_reverse_rh creates a right-handed infinite
// reverse-depth perspective (deprecated in glam).
pub fn mat4_perspective_infinite_reverse_rh(fov_y_radians f32, aspect_ratio f32, z_near f32) Mat4 {
	return mat4_from_t(mat4t_perspective_infinite_reverse_rh[f32](fov_y_radians, aspect_ratio, z_near))
}

// mat4_orthographic_rh_gl creates a right-handed OpenGL orthographic
// projection (deprecated in glam).
pub fn mat4_orthographic_rh_gl(left f32, right f32, bottom f32, top f32, near f32, far f32) Mat4 {
	return mat4_from_t(mat4t_orthographic_rh_gl[f32](left, right, bottom, top, near, far))
}

// mat4_orthographic_lh creates a left-handed [0, 1] orthographic projection
// (deprecated in glam).
pub fn mat4_orthographic_lh(left f32, right f32, bottom f32, top f32, near f32, far f32) Mat4 {
	return mat4_from_t(mat4t_orthographic_lh[f32](left, right, bottom, top, near, far))
}

// mat4_orthographic_rh creates a right-handed [0, 1] orthographic
// projection (deprecated in glam).
pub fn mat4_orthographic_rh(left f32, right f32, bottom f32, top f32, near f32, far f32) Mat4 {
	return mat4_from_t(mat4t_orthographic_rh[f32](left, right, bottom, top, near, far))
}

// mat4_from_euler creates a Mat4 rotation from Euler angles in radians.
pub fn mat4_from_euler(order EulerRot, a f32, b f32, c f32) Mat4 {
	return mat4_from_t(mat4t_from_euler[f32](order, a, b, c))
}

// mat4_from_affine3 converts a DAffine3 to a Mat4.
pub fn mat4_from_affine3(a Affine3) Mat4 {
	return mat4_from_t(mat4t_from_affine3[f32](a))
}

// --- generated: forwarding to Mat4T[f32] -----------------------------------------

// + adds element-wise.
pub fn (a Mat4) + (b Mat4) Mat4 {
	return mat4_from_t(a.t() + b.t())
}

// - subtracts element-wise.
pub fn (a Mat4) - (b Mat4) Mat4 {
	return mat4_from_t(a.t() - b.t())
}

// * is the matrix product.
pub fn (a Mat4) * (b Mat4) Mat4 {
	return mat4_from_t(a.t() * b.t())
}

// neg negates every element (glam's unary `-`).
pub fn (a Mat4) neg() Mat4 {
	return mat4_from_t(a.t().neg())
}

// mul_mat4 is the matrix product `a * b`.
pub fn (a Mat4) mul_mat4(b Mat4) Mat4 {
	return mat4_from_t(a.t().mul_mat4(b.t()))
}

// add_mat4 adds element-wise (`a + b`).
pub fn (a Mat4) add_mat4(b Mat4) Mat4 {
	return mat4_from_t(a.t().add_mat4(b.t()))
}

// sub_mat4 subtracts element-wise (`a - b`).
pub fn (a Mat4) sub_mat4(b Mat4) Mat4 {
	return mat4_from_t(a.t().sub_mat4(b.t()))
}

// mul_vec4 transforms `v` (glam's `m * v`).
pub fn (a Mat4) mul_vec4(v Vec4) Vec4 {
	return vec4_from_t(a.t().mul_vec4(v.t()))
}

// mul_transpose_vec4 transforms `v` by the transpose (`transpose() * v`).
pub fn (a Mat4) mul_transpose_vec4(v Vec4) Vec4 {
	return vec4_from_t(a.t().mul_transpose_vec4(v.t()))
}

// mul_scalar multiplies every element by `s` (glam's `m * s`, `s * m`).
pub fn (a Mat4) mul_scalar(s f32) Mat4 {
	return mat4_from_t(a.t().mul_scalar(s))
}

// mul_diagonal_scale scales column i by `scale`'s component i (`m *
// from_diagonal(scale)`).
pub fn (a Mat4) mul_diagonal_scale(scale Vec4) Mat4 {
	return mat4_from_t(a.t().mul_diagonal_scale(scale.t()))
}

// div_scalar divides every element by `s` (glam's `m / s`).
pub fn (a Mat4) div_scalar(s f32) Mat4 {
	return mat4_from_t(a.t().div_scalar(s))
}

// rdiv_scalar divides `s` by every element (glam's `s / m`).
pub fn (a Mat4) rdiv_scalar(s f32) Mat4 {
	return mat4_from_t(a.t().rdiv_scalar(s))
}

// project_point3 transforms the point `p` (w = 1) and divides by the
// resulting w, for projective transforms.
pub fn (a Mat4) project_point3(p Vec3) Vec3 {
	return a.t().project_point3(p)
}

// transform_point3 applies the affine transform to the point `p` (w = 1),
// without a perspective divide (`-d volery_math_assert` checks that the last
// row is (0, 0, 0, 1)).
pub fn (a Mat4) transform_point3(p Vec3) Vec3 {
	return a.t().transform_point3(p)
}

// transform_vector3 applies the affine transform to the vector `v` (w = 0),
// ignoring the translation.
pub fn (a Mat4) transform_vector3(v Vec3) Vec3 {
	return a.t().transform_vector3(v)
}

// to_cols_array returns the elements in column-major order.
pub fn (a Mat4) to_cols_array() [16]f32 {
	return a.t().to_cols_array()
}

// to_cols_array_2d returns the columns as arrays.
pub fn (a Mat4) to_cols_array_2d() [4][4]f32 {
	return a.t().to_cols_array_2d()
}

// to_rows_array returns the elements in row-major order.
pub fn (a Mat4) to_rows_array() [16]f32 {
	return a.t().to_rows_array()
}

// write_cols_to_slice writes the elements in column-major order to the first
// 16 elements of `s`; panics if there are fewer.
pub fn (a Mat4) write_cols_to_slice(mut s []f32) {
	a.t().write_cols_to_slice(mut s)
}

// col returns column `index` (0 to 3); other indices panic.
pub fn (a Mat4) col(index int) Vec4 {
	return vec4_from_t(a.t().col(index))
}

// row returns row `index` (0 to 3); other indices panic.
pub fn (a Mat4) row(index int) Vec4 {
	return vec4_from_t(a.t().row(index))
}

// diagonal returns the diagonal elements.
pub fn (a Mat4) diagonal() Vec4 {
	return vec4_from_t(a.t().diagonal())
}

// is_finite reports whether every element is finite.
pub fn (a Mat4) is_finite() bool {
	return a.t().is_finite()
}

// is_nan reports whether any element is NaN.
pub fn (a Mat4) is_nan() bool {
	return a.t().is_nan()
}

// transpose swaps rows and columns.
pub fn (a Mat4) transpose() Mat4 {
	return mat4_from_t(a.t().transpose())
}

// determinant returns the determinant (cofactor expansion along the first
// column, as glam does).
pub fn (a Mat4) determinant() f32 {
	return a.t().determinant()
}

// inverse returns the inverse. A non-invertible matrix gives a non-finite
// result (`-d volery_math_assert` asserts).
pub fn (a Mat4) inverse() Mat4 {
	return mat4_from_t(a.t().inverse())
}

// try_inverse returns the inverse, or none if it is not finite.
pub fn (a Mat4) try_inverse() ?Mat4 {
	r := a.t().try_inverse() or { return none }
	return mat4_from_t(r)
}

// inverse_or_zero returns the inverse, or zero if it is not finite.
pub fn (a Mat4) inverse_or_zero() Mat4 {
	return mat4_from_t(a.t().inverse_or_zero())
}

// recip returns 1 / x for every element.
pub fn (a Mat4) recip() Mat4 {
	return mat4_from_t(a.t().recip())
}

// abs returns the absolute value of every element.
pub fn (a Mat4) abs() Mat4 {
	return mat4_from_t(a.t().abs())
}

// abs_diff_eq reports whether every element differs by at most `max_abs_diff`.
pub fn (a Mat4) abs_diff_eq(b Mat4, max_abs_diff f32) bool {
	return a.t().abs_diff_eq(b.t(), max_abs_diff)
}

// as_dmat4 converts to DMat4. (`as_mat4`, to the SIMD-layout f32 `Mat4`,
// arrives in T4b.)
pub fn (a Mat4) as_dmat4() DMat4 {
	return a.t().as_dmat4()
}

// str_prec formats with `digits` decimals (glam's `{:.N}`).
pub fn (a Mat4) str_prec(digits int) string {
	return a.t().str_prec(digits)
}

// to_euler returns the Euler angles (in radians) of the upper 3×3 rotation
// for the sequence `order`; `-d volery_math_assert` checks that its columns
// are normalized.
pub fn (m Mat4) to_euler(order EulerRot) (f32, f32, f32) {
	return m.t().to_euler(order)
}

// mul_affine3 is glam's `Mat4 * Affine3`: the matrix times the transform as
// a 4×4 matrix.
pub fn (m Mat4) mul_affine3(a Affine3) Mat4 {
	return mat4_from_t(m.t().mul_affine3(a))
}
