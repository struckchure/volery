// volery.pkg.math.proj: Bevy 0.20's `bevy_math::proj`, a re-export of glam's
// `camera::rh::proj::directx`: right-handed projections with depth in [0, 1] and y
// up (DirectX, Metal, WebGPU), returning a `Mat4` (f32). These are the
// projections Bevy's renderer uses. They forward to `volery.pkg.math.camera`'s
// `rh_directx_*` functions; the other conventions (OpenGL, Vulkan,
// left-handed) are there.
module proj

import volery.pkg.math
import volery.pkg.math.camera

// perspective is a perspective projection: `vertical_fov` in radians,
// `aspect_ratio` = width / height, depth from `near` (0) to `far` (1).
pub fn perspective(vertical_fov f32, aspect_ratio f32, near f32, far f32) math.Mat4 {
	return camera.rh_directx_perspective(vertical_fov, aspect_ratio, near, far).as_mat4()
}

// perspective_infinite is a perspective projection with the far plane at
// infinity: depth from `near` (0) toward 1.
pub fn perspective_infinite(vertical_fov f32, aspect_ratio f32, near f32) math.Mat4 {
	return camera.rh_directx_perspective_infinite(vertical_fov, aspect_ratio, near).as_mat4()
}

// perspective_infinite_reverse is a reversed-depth infinite perspective
// projection: `near` maps to depth 1 and infinity to 0, for better depth
// precision. Bevy's 3D cameras use this one.
pub fn perspective_infinite_reverse(vertical_fov f32, aspect_ratio f32, near f32) math.Mat4 {
	return camera.rh_directx_perspective_infinite_reverse(vertical_fov, aspect_ratio, near).as_mat4()
}

// orthographic is an orthographic projection of the box [left, right] ×
// [bottom, top] × [-near, -far] onto clip space, depth from `near` (0) to
// `far` (1).
pub fn orthographic(left f32, right f32, bottom f32, top f32, near f32, far f32) math.Mat4 {
	return camera.rh_directx_orthographic(left, right, bottom, top, near, far).as_mat4()
}

// frustum is a perspective projection from the near-plane rectangle [left,
// right] × [bottom, top] at distance `near`, depth from `near` (0) to
// `far` (1).
pub fn frustum(left f32, right f32, bottom f32, top f32, near f32, far f32) math.Mat4 {
	return camera.rh_directx_frustum(left, right, bottom, top, near, far).as_mat4()
}
