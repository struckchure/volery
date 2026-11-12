// volery.pkg.math.camera: glam 0.33's `camera` and `dcamera` modules
// (src/camera/, src/dcamera/; generated from one template, so the f32 and f64
// code is identical) as generic functions over f32 and f64. They build view
// matrices (`look_at_*`, `look_to_*`) and projections (`perspective*`,
// `orthographic`, `frustum`), replacing the `Mat4T` / `Mat3T` constructors
// glam 0.33.1 deprecates.
//
// glam's module path becomes the function name: `camera::rh::view::look_at_mat4`
// is `camera.rh_look_at_mat4`, `camera::rh::proj::directx::perspective` is
// `camera.rh_directx_perspective`. The element type comes from the arguments:
// f32 arguments give `Mat4T[f32]`, f64 ones `DMat4`.
//
// | Prefix | View space |
// |---|---|
// | `rh_` | right-handed, Y up, X right, -Z forward |
// | `lh_` | left-handed, Y up, X right, +Z forward |
//
// | Projection | NDC Z | NDC Y |
// |---|---|---|
// | `opengl` | [-1, 1] | up |
// | `directx` | [0, 1] | up |
// | `vulkan` | [0, 1] | down |
//
// The `*_mat3a` and `*_affine3a` functions return the SIMD-layout `Mat3A` and
// `Affine3A` (f32 only, T4b and T4c). The generic functions
// return `Mat4T[f32]` / `QuatT[f32]` for f32: `.as_mat4()` / `.as_quat()`
// give the SIMD-layout types (README, T4 convention).
module camera

import volery.pkg.math
import volery.pkg.math.libm

const pi = 3.14159265358979323846264338327950288

// --- internal primitives (glam's camera_impl.rs) -----------------------------------

// look_to_axes4 is glam's `look_to_axes4::<RH>`: the view basis and the
// translation column.
fn look_to_axes4[T](rh bool, eye math.Vec3T[T], dir math.Vec3T[T], up math.Vec3T[T]) [4]math.Vec3T[T] {
	$if volery_math_assert ? {
		assert dir.is_normalized(), 'look_to: dir is not normalized'
		assert up.is_normalized(), 'look_to: up is not normalized'
	}
	f := if rh { dir } else { dir.neg() }
	s := f.cross(up).normalize()
	u := s.cross(f)
	return [math.Vec3T[T]{s.x, u.x, -f.x}, math.Vec3T[T]{s.y, u.y, -f.y},
		math.Vec3T[T]{s.z, u.z, -f.z}, math.Vec3T[T]{-eye.dot(s), -eye.dot(u), eye.dot(f)}]!
}

// look_to_axes3 is glam's `look_to_axes3::<RH>`: the view basis only.
fn look_to_axes3[T](rh bool, dir math.Vec3T[T], up math.Vec3T[T]) [3]math.Vec3T[T] {
	$if volery_math_assert ? {
		assert dir.is_normalized(), 'look_to: dir is not normalized'
		assert up.is_normalized(), 'look_to: up is not normalized'
	}
	f := if rh { dir } else { dir.neg() }
	s := f.cross(up).normalize()
	u := s.cross(f)
	return [math.Vec3T[T]{s.x, u.x, -f.x}, math.Vec3T[T]{s.y, u.y, -f.y},
		math.Vec3T[T]{s.z, u.z, -f.z}]!
}

fn look_to_mat4[T](rh bool, eye math.Vec3T[T], dir math.Vec3T[T], up math.Vec3T[T]) math.Mat4T[T] {
	axes := look_to_axes4[T](rh, eye, dir, up)
	return math.Mat4T[T]{axes[0].extend(T(0)), axes[1].extend(T(0)), axes[2].extend(T(0)), axes[3].extend(T(1))}
}

fn look_to_mat3[T](rh bool, dir math.Vec3T[T], up math.Vec3T[T]) math.Mat3T[T] {
	axes := look_to_axes3[T](rh, dir, up)
	return math.Mat3T[T]{axes[0], axes[1], axes[2]}
}

// look_to_quat is glam's `look_to_quat::<RH>`.
fn look_to_quat[T](rh bool, dir math.Vec3T[T], up math.Vec3T[T]) math.QuatT[T] {
	axes := look_to_axes3[T](rh, dir, up)
	return math.quatt_from_rotation_axes[T](axes[0], axes[1], axes[2])
}

// look_to_affine3 is glam's `look_to_affine3::<RH>`.
fn look_to_affine3[T](rh bool, eye math.Vec3T[T], dir math.Vec3T[T], up math.Vec3T[T]) math.Affine3T[T] {
	axes := look_to_axes4[T](rh, eye, dir, up)
	return math.Affine3T[T]{math.mat3t_from_cols[T](axes[0], axes[1], axes[2]), axes[3]}
}

fn v4[T](x T, y T, z T, w T) math.Vec4T[T] {
	return math.Vec4T[T]{x, y, z, w}
}

// perspective is glam's `perspective::<RH, ZO, YFLIP>`.
fn perspective[T](rh bool, zo bool, yflip bool, vertical_fov T, aspect_ratio T, near T, far T) math.Mat4T[T] {
	$if volery_math_assert ? {
		assert vertical_fov > 0 && vertical_fov < T(pi)
		assert aspect_ratio != 0
		assert near > 0 && far > 0 && near != far
	}
	sin_fov, cos_fov := sin_cos[T](T(0.5) * vertical_fov)
	h := cos_fov / sin_fov
	xx := h / aspect_ratio
	yy := if yflip { -h } else { h }
	z_range_inv := T(1) / (far - near)
	mut zz := T(0)
	mut tz := T(0)
	mut zw := T(0)
	if zo && !rh {
		zz, tz, zw = far * z_range_inv, -near * far * z_range_inv, T(1)
	} else if !zo && !rh {
		zz, tz, zw = (far + near) * z_range_inv, T(-2) * far * near * z_range_inv, T(1)
	} else if zo && rh {
		zz, tz, zw = -far * z_range_inv, -near * far * z_range_inv, T(-1)
	} else {
		zz, tz, zw = -(far + near) * z_range_inv, T(-2) * far * near * z_range_inv, T(-1)
	}
	return math.Mat4T[T]{v4(xx, T(0), T(0), T(0)), v4(T(0), yy, T(0), T(0)), v4(T(0), T(0),
		zz, zw), v4(T(0), T(0), tz, T(0))}
}

// perspective_infinite is glam's `perspective_infinite::<RH, ZO, YFLIP>`.
fn perspective_infinite[T](rh bool, zo bool, yflip bool, vertical_fov T, aspect_ratio T, near T) math.Mat4T[T] {
	$if volery_math_assert ? {
		assert vertical_fov > 0 && vertical_fov < T(pi)
		assert aspect_ratio != 0
		assert near > 0
	}
	sin_fov, cos_fov := sin_cos[T](T(0.5) * vertical_fov)
	h := cos_fov / sin_fov
	xx := h / aspect_ratio
	yy := if yflip { -h } else { h }
	zz := if rh { T(-1) } else { T(1) }
	zw := zz
	tz := if zo { -near } else { T(-2) * near }
	return math.Mat4T[T]{v4(xx, T(0), T(0), T(0)), v4(T(0), yy, T(0), T(0)), v4(T(0), T(0),
		zz, zw), v4(T(0), T(0), tz, T(0))}
}

// perspective_infinite_reverse is glam's
// `perspective_infinite_reverse::<RH, YFLIP>`.
fn perspective_infinite_reverse[T](rh bool, yflip bool, vertical_fov T, aspect_ratio T, near T) math.Mat4T[T] {
	$if volery_math_assert ? {
		assert vertical_fov > 0 && vertical_fov < T(pi)
		assert aspect_ratio != 0
		assert near > 0
	}
	sin_fov, cos_fov := sin_cos[T](T(0.5) * vertical_fov)
	h := cos_fov / sin_fov
	xx := h / aspect_ratio
	yy := if yflip { -h } else { h }
	zw := if rh { T(-1) } else { T(1) }
	tz := near
	return math.Mat4T[T]{v4(xx, T(0), T(0), T(0)), v4(T(0), yy, T(0), T(0)), v4(T(0), T(0),
		T(0), zw), v4(T(0), T(0), tz, T(0))}
}

// orthographic is glam's `orthographic::<RH, ZO, YFLIP>`.
fn orthographic[T](rh bool, zo bool, yflip bool, left T, right T, bottom T, top T, near T, far T) math.Mat4T[T] {
	$if volery_math_assert ? {
		assert left != right && bottom != top
		assert near != far
	}
	width_inv := T(1) / (right - left)
	height_inv := T(1) / (top - bottom)
	depth_inv := T(1) / (far - near)
	xx := width_inv + width_inv
	yy := if yflip { -(height_inv + height_inv) } else { height_inv + height_inv }
	zz := if rh && zo {
		-depth_inv
	} else if !rh && zo {
		depth_inv
	} else if rh && !zo {
		T(-2) * depth_inv
	} else {
		T(2) * depth_inv
	}
	tx := -(left + right) * width_inv
	ty := -(top + bottom) * height_inv
	tz := if zo { -near * depth_inv } else { -(far + near) * depth_inv }
	return math.Mat4T[T]{v4(xx, T(0), T(0), T(0)), v4(T(0), yy, T(0), T(0)), v4(T(0), T(0),
		zz, T(0)), v4(tx, ty, tz, T(1))}
}

// frustum is glam's `frustum::<RH, ZO, YFLIP>`.
fn frustum[T](rh bool, zo bool, yflip bool, left T, right T, bottom T, top T, near T, far T) math.Mat4T[T] {
	$if volery_math_assert ? {
		assert left != right && bottom != top
		assert near > 0 && far > 0 && near != far
	}
	inv_width := T(1) / (right - left)
	inv_height := T(1) / (top - bottom)
	inv_depth := T(1) / (far - near)
	two_near := T(2) * near
	xx := two_near * inv_width
	yy := if yflip { -two_near * inv_height } else { two_near * inv_height }
	zx := (right + left) * inv_width
	zy := if yflip { -(top + bottom) * inv_height } else { (top + bottom) * inv_height }
	mut zz := T(0)
	mut zw := T(0)
	mut tz := T(0)
	if rh && zo {
		zz, zw, tz = -far * inv_depth, T(-1), -(far * near) * inv_depth
	} else if !rh && zo {
		zz, zw, tz = far * inv_depth, T(1), -(far * near) * inv_depth
	} else if rh && !zo {
		zz, zw, tz = -(far + near) * inv_depth, T(-1), -(T(2) * far * near) * inv_depth
	} else {
		zz, zw, tz = (far + near) * inv_depth, T(1), -(T(2) * far * near) * inv_depth
	}
	return math.Mat4T[T]{v4(xx, T(0), T(0), T(0)), v4(T(0), yy, T(0), T(0)), v4(zx, zy, zz,
		zw), v4(T(0), T(0), tz, T(0))}
}

// sin_cos is glam's `math::sin_cos` on Volery's pure-V libm.
fn sin_cos[T](x T) (T, T) {
	$if T is f32 {
		return libm.sincosf(x)
	} $else $if T is f64 {
		return libm.sincos(x)
	} $else {
		$compile_error('volery.pkg.math.camera is defined for f32 and f64 only')
	}
}

// --- rh: right-handed view space (glam's camera::rh) -------------------------------

// rh_look_at_mat4 returns a right-handed view matrix at `eye` looking at
// `center` with the unit `up` (glam's `rh::view::look_at_mat4`).
pub fn rh_look_at_mat4[T](eye math.Vec3T[T], center math.Vec3T[T], up math.Vec3T[T]) math.Mat4T[T] {
	return rh_look_to_mat4[T](eye, (center - eye).normalize(), up)
}

// rh_look_to_mat4 returns a right-handed view matrix at `eye` looking in the
// unit direction `dir` with the unit `up`.
pub fn rh_look_to_mat4[T](eye math.Vec3T[T], dir math.Vec3T[T], up math.Vec3T[T]) math.Mat4T[T] {
	return look_to_mat4[T](true, eye, dir, up)
}

// rh_look_at_mat3 returns the right-handed view rotation from `eye` toward
// `center` with the unit `up`.
pub fn rh_look_at_mat3[T](eye math.Vec3T[T], center math.Vec3T[T], up math.Vec3T[T]) math.Mat3T[T] {
	return rh_look_to_mat3[T]((center - eye).normalize(), up)
}

// rh_look_to_mat3 returns the right-handed view rotation looking in the unit
// direction `dir` with the unit `up`.
pub fn rh_look_to_mat3[T](dir math.Vec3T[T], up math.Vec3T[T]) math.Mat3T[T] {
	return look_to_mat3[T](true, dir, up)
}

// rh_look_at_mat3a returns the right-handed view rotation from `eye` toward
// `center` with the unit `up`, as the SIMD-layout Mat3A (glam's
// `rh::view::look_at_mat3a`; f32 only).
pub fn rh_look_at_mat3a(eye math.Vec3, center math.Vec3, up math.Vec3) math.Mat3A {
	return rh_look_to_mat3a((center - eye).normalize(), up)
}

// rh_look_to_mat3a returns the right-handed view rotation looking in the
// unit direction `dir` with the unit `up`, as a Mat3A (f32 only).
pub fn rh_look_to_mat3a(dir math.Vec3, up math.Vec3) math.Mat3A {
	return look_to_mat3[f32](true, dir, up).to_mat3a()
}

// rh_look_at_quat returns the right-handed view rotation from `eye` toward
// `center` with the unit `up`, as a quaternion (glam's `rh::view::look_at_quat`).
pub fn rh_look_at_quat[T](eye math.Vec3T[T], center math.Vec3T[T], up math.Vec3T[T]) math.QuatT[T] {
	return rh_look_to_quat[T]((center - eye).normalize(), up)
}

// rh_look_to_quat returns the right-handed view rotation looking in the unit
// direction `dir` with the unit `up`, as a quaternion.
pub fn rh_look_to_quat[T](dir math.Vec3T[T], up math.Vec3T[T]) math.QuatT[T] {
	return look_to_quat[T](true, dir, up)
}

// rh_look_at_affine3 returns a right-handed view transform at `eye`
// looking at `center` with the unit `up` (glam's `rh::view::look_at_affine3`).
pub fn rh_look_at_affine3[T](eye math.Vec3T[T], center math.Vec3T[T], up math.Vec3T[T]) math.Affine3T[T] {
	return rh_look_to_affine3[T](eye, (center - eye).normalize(), up)
}

// rh_look_to_affine3 returns a right-handed view transform at `eye`
// looking in the unit direction `dir` with the unit `up`.
pub fn rh_look_to_affine3[T](eye math.Vec3T[T], dir math.Vec3T[T], up math.Vec3T[T]) math.Affine3T[T] {
	return look_to_affine3[T](true, eye, dir, up)
}

// rh_look_at_affine3a returns a right-handed view transform at `eye`
// looking at `center` with the unit `up`, as an Affine3A (glam's
// `rh::view::look_at_affine3a`; f32 only).
pub fn rh_look_at_affine3a(eye math.Vec3, center math.Vec3, up math.Vec3) math.Affine3A {
	return rh_look_to_affine3a(eye, (center - eye).normalize(), up)
}

// rh_look_to_affine3a returns a right-handed view transform at `eye`
// looking in the unit direction `dir` with the unit `up`, as an Affine3A.
pub fn rh_look_to_affine3a(eye math.Vec3, dir math.Vec3, up math.Vec3) math.Affine3A {
	return look_to_affine3[f32](true, eye, dir, up).to_affine3a()
}

// rh_opengl_perspective is an OpenGL perspective projection (NDC z in
// [-1, 1], y up) for right-handed view space (`gluPerspective`).
pub fn rh_opengl_perspective[T](vertical_fov T, aspect_ratio T, near T, far T) math.Mat4T[T] {
	return perspective[T](true, false, false, vertical_fov, aspect_ratio, near, far)
}

// rh_opengl_orthographic is an OpenGL orthographic projection for
// right-handed view space (`glOrtho`).
pub fn rh_opengl_orthographic[T](left T, right T, bottom T, top T, near T, far T) math.Mat4T[T] {
	return orthographic[T](true, false, false, left, right, bottom, top, near, far)
}

// rh_opengl_frustum is an OpenGL perspective projection from frustum bounds
// for right-handed view space (`glFrustum`).
pub fn rh_opengl_frustum[T](left T, right T, bottom T, top T, near T, far T) math.Mat4T[T] {
	return frustum[T](true, false, false, left, right, bottom, top, near, far)
}

// rh_vulkan_perspective is a Vulkan perspective projection (NDC z in [0, 1],
// y down) for right-handed view space.
pub fn rh_vulkan_perspective[T](vertical_fov T, aspect_ratio T, near T, far T) math.Mat4T[T] {
	return perspective[T](true, true, true, vertical_fov, aspect_ratio, near, far)
}

// rh_vulkan_perspective_infinite is a Vulkan perspective projection with an
// infinite far plane.
pub fn rh_vulkan_perspective_infinite[T](vertical_fov T, aspect_ratio T, near T) math.Mat4T[T] {
	return perspective_infinite[T](true, true, true, vertical_fov, aspect_ratio, near)
}

// rh_vulkan_perspective_infinite_reverse is a Vulkan perspective projection
// with an infinite far plane and reversed depth (near → 1, infinity → 0).
pub fn rh_vulkan_perspective_infinite_reverse[T](vertical_fov T, aspect_ratio T, near T) math.Mat4T[T] {
	return perspective_infinite_reverse[T](true, true, vertical_fov, aspect_ratio, near)
}

// rh_vulkan_orthographic is a Vulkan orthographic projection.
pub fn rh_vulkan_orthographic[T](left T, right T, bottom T, top T, near T, far T) math.Mat4T[T] {
	return orthographic[T](true, true, true, left, right, bottom, top, near, far)
}

// rh_vulkan_frustum is a Vulkan perspective projection from frustum bounds.
pub fn rh_vulkan_frustum[T](left T, right T, bottom T, top T, near T, far T) math.Mat4T[T] {
	return frustum[T](true, true, true, left, right, bottom, top, near, far)
}

// rh_directx_perspective is a DirectX / Metal / WebGPU perspective
// projection (NDC z in [0, 1], y up) for right-handed view space. Bevy
// re-exports glam's `rh::proj::directx` as `bevy_math::proj`.
pub fn rh_directx_perspective[T](vertical_fov T, aspect_ratio T, near T, far T) math.Mat4T[T] {
	return perspective[T](true, true, false, vertical_fov, aspect_ratio, near, far)
}

// rh_directx_perspective_infinite is a DirectX perspective projection with
// an infinite far plane.
pub fn rh_directx_perspective_infinite[T](vertical_fov T, aspect_ratio T, near T) math.Mat4T[T] {
	return perspective_infinite[T](true, true, false, vertical_fov, aspect_ratio, near)
}

// rh_directx_perspective_infinite_reverse is a DirectX perspective
// projection with an infinite far plane and reversed depth (near → 1,
// infinity → 0).
pub fn rh_directx_perspective_infinite_reverse[T](vertical_fov T, aspect_ratio T, near T) math.Mat4T[T] {
	return perspective_infinite_reverse[T](true, false, vertical_fov, aspect_ratio, near)
}

// rh_directx_orthographic is a DirectX orthographic projection.
pub fn rh_directx_orthographic[T](left T, right T, bottom T, top T, near T, far T) math.Mat4T[T] {
	return orthographic[T](true, true, false, left, right, bottom, top, near, far)
}

// rh_directx_frustum is a DirectX perspective projection from frustum bounds.
pub fn rh_directx_frustum[T](left T, right T, bottom T, top T, near T, far T) math.Mat4T[T] {
	return frustum[T](true, true, false, left, right, bottom, top, near, far)
}

// --- lh: left-handed view space (glam's camera::lh) --------------------------------

// lh_look_at_mat4 returns a left-handed view matrix at `eye` looking at
// `center` with the unit `up` (glam's `lh::view::look_at_mat4`).
pub fn lh_look_at_mat4[T](eye math.Vec3T[T], center math.Vec3T[T], up math.Vec3T[T]) math.Mat4T[T] {
	return lh_look_to_mat4[T](eye, (center - eye).normalize(), up)
}

// lh_look_to_mat4 returns a left-handed view matrix at `eye` looking in the
// unit direction `dir` with the unit `up`.
pub fn lh_look_to_mat4[T](eye math.Vec3T[T], dir math.Vec3T[T], up math.Vec3T[T]) math.Mat4T[T] {
	return look_to_mat4[T](false, eye, dir, up)
}

// lh_look_at_mat3 returns the left-handed view rotation from `eye` toward
// `center` with the unit `up`.
pub fn lh_look_at_mat3[T](eye math.Vec3T[T], center math.Vec3T[T], up math.Vec3T[T]) math.Mat3T[T] {
	return lh_look_to_mat3[T]((center - eye).normalize(), up)
}

// lh_look_to_mat3 returns the left-handed view rotation looking in the unit
// direction `dir` with the unit `up`.
pub fn lh_look_to_mat3[T](dir math.Vec3T[T], up math.Vec3T[T]) math.Mat3T[T] {
	return look_to_mat3[T](false, dir, up)
}

// lh_look_at_mat3a returns the left-handed view rotation from `eye` toward
// `center` with the unit `up`, as the SIMD-layout Mat3A (glam's
// `lh::view::look_at_mat3a`; f32 only).
pub fn lh_look_at_mat3a(eye math.Vec3, center math.Vec3, up math.Vec3) math.Mat3A {
	return lh_look_to_mat3a((center - eye).normalize(), up)
}

// lh_look_to_mat3a returns the left-handed view rotation looking in the
// unit direction `dir` with the unit `up`, as a Mat3A (f32 only).
pub fn lh_look_to_mat3a(dir math.Vec3, up math.Vec3) math.Mat3A {
	return look_to_mat3[f32](false, dir, up).to_mat3a()
}

// lh_look_at_quat returns the left-handed view rotation from `eye` toward
// `center` with the unit `up`, as a quaternion (glam's `lh::view::look_at_quat`).
pub fn lh_look_at_quat[T](eye math.Vec3T[T], center math.Vec3T[T], up math.Vec3T[T]) math.QuatT[T] {
	return lh_look_to_quat[T]((center - eye).normalize(), up)
}

// lh_look_to_quat returns the left-handed view rotation looking in the unit
// direction `dir` with the unit `up`, as a quaternion.
pub fn lh_look_to_quat[T](dir math.Vec3T[T], up math.Vec3T[T]) math.QuatT[T] {
	return look_to_quat[T](false, dir, up)
}

// lh_look_at_affine3 returns a left-handed view transform at `eye`
// looking at `center` with the unit `up` (glam's `lh::view::look_at_affine3`).
pub fn lh_look_at_affine3[T](eye math.Vec3T[T], center math.Vec3T[T], up math.Vec3T[T]) math.Affine3T[T] {
	return lh_look_to_affine3[T](eye, (center - eye).normalize(), up)
}

// lh_look_to_affine3 returns a left-handed view transform at `eye`
// looking in the unit direction `dir` with the unit `up`.
pub fn lh_look_to_affine3[T](eye math.Vec3T[T], dir math.Vec3T[T], up math.Vec3T[T]) math.Affine3T[T] {
	return look_to_affine3[T](false, eye, dir, up)
}

// lh_look_at_affine3a returns a left-handed view transform at `eye`
// looking at `center` with the unit `up`, as an Affine3A (glam's
// `lh::view::look_at_affine3a`; f32 only).
pub fn lh_look_at_affine3a(eye math.Vec3, center math.Vec3, up math.Vec3) math.Affine3A {
	return lh_look_to_affine3a(eye, (center - eye).normalize(), up)
}

// lh_look_to_affine3a returns a left-handed view transform at `eye`
// looking in the unit direction `dir` with the unit `up`, as an Affine3A.
pub fn lh_look_to_affine3a(eye math.Vec3, dir math.Vec3, up math.Vec3) math.Affine3A {
	return look_to_affine3[f32](false, eye, dir, up).to_affine3a()
}

// lh_opengl_perspective is an OpenGL perspective projection (NDC z in
// [-1, 1], y up) for left-handed view space.
pub fn lh_opengl_perspective[T](vertical_fov T, aspect_ratio T, near T, far T) math.Mat4T[T] {
	return perspective[T](false, false, false, vertical_fov, aspect_ratio, near, far)
}

// lh_opengl_orthographic is an OpenGL orthographic projection for
// left-handed view space.
pub fn lh_opengl_orthographic[T](left T, right T, bottom T, top T, near T, far T) math.Mat4T[T] {
	return orthographic[T](false, false, false, left, right, bottom, top, near, far)
}

// lh_opengl_frustum is an OpenGL perspective projection from frustum bounds
// for left-handed view space.
pub fn lh_opengl_frustum[T](left T, right T, bottom T, top T, near T, far T) math.Mat4T[T] {
	return frustum[T](false, false, false, left, right, bottom, top, near, far)
}

// lh_vulkan_perspective is a Vulkan perspective projection (NDC z in [0, 1],
// y down) for left-handed view space.
pub fn lh_vulkan_perspective[T](vertical_fov T, aspect_ratio T, near T, far T) math.Mat4T[T] {
	return perspective[T](false, true, true, vertical_fov, aspect_ratio, near, far)
}

// lh_vulkan_perspective_infinite is a Vulkan perspective projection with an
// infinite far plane.
pub fn lh_vulkan_perspective_infinite[T](vertical_fov T, aspect_ratio T, near T) math.Mat4T[T] {
	return perspective_infinite[T](false, true, true, vertical_fov, aspect_ratio, near)
}

// lh_vulkan_perspective_infinite_reverse is a Vulkan perspective projection
// with an infinite far plane and reversed depth.
pub fn lh_vulkan_perspective_infinite_reverse[T](vertical_fov T, aspect_ratio T, near T) math.Mat4T[T] {
	return perspective_infinite_reverse[T](false, true, vertical_fov, aspect_ratio, near)
}

// lh_vulkan_orthographic is a Vulkan orthographic projection.
pub fn lh_vulkan_orthographic[T](left T, right T, bottom T, top T, near T, far T) math.Mat4T[T] {
	return orthographic[T](false, true, true, left, right, bottom, top, near, far)
}

// lh_vulkan_frustum is a Vulkan perspective projection from frustum bounds.
pub fn lh_vulkan_frustum[T](left T, right T, bottom T, top T, near T, far T) math.Mat4T[T] {
	return frustum[T](false, true, true, left, right, bottom, top, near, far)
}

// lh_directx_perspective is a DirectX / Metal / WebGPU perspective
// projection (NDC z in [0, 1], y up) for left-handed view space.
pub fn lh_directx_perspective[T](vertical_fov T, aspect_ratio T, near T, far T) math.Mat4T[T] {
	return perspective[T](false, true, false, vertical_fov, aspect_ratio, near, far)
}

// lh_directx_perspective_infinite is a DirectX perspective projection with
// an infinite far plane.
pub fn lh_directx_perspective_infinite[T](vertical_fov T, aspect_ratio T, near T) math.Mat4T[T] {
	return perspective_infinite[T](false, true, false, vertical_fov, aspect_ratio, near)
}

// lh_directx_perspective_infinite_reverse is a DirectX perspective
// projection with an infinite far plane and reversed depth.
pub fn lh_directx_perspective_infinite_reverse[T](vertical_fov T, aspect_ratio T, near T) math.Mat4T[T] {
	return perspective_infinite_reverse[T](false, false, vertical_fov, aspect_ratio, near)
}

// lh_directx_orthographic is a DirectX orthographic projection.
pub fn lh_directx_orthographic[T](left T, right T, bottom T, top T, near T, far T) math.Mat4T[T] {
	return orthographic[T](false, true, false, left, right, bottom, top, near, far)
}

// lh_directx_frustum is a DirectX perspective projection from frustum bounds.
pub fn lh_directx_frustum[T](left T, right T, bottom T, top T, near T, far T) math.Mat4T[T] {
	return frustum[T](false, true, false, left, right, bottom, top, near, far)
}
