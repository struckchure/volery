// volery.pkg.math.dproj: Bevy 0.20's `bevy_math::dproj`, a re-export of glam's
// `dcamera::rh::proj::directx`: right-handed projections with depth in [0, 1] and y
// up (DirectX, Metal, WebGPU), returning a `DMat4` (f64). These are the
// projections Bevy's renderer uses. They forward to `volery.pkg.math.camera`'s
// `rh_directx_*` functions; the other conventions (OpenGL, Vulkan,
// left-handed) are there.
module dproj

import volery.pkg.math
import volery.pkg.math.camera

// perspective is a perspective projection: `vertical_fov` in radians,
// `aspect_ratio` = width / height, depth from `near` (0) to `far` (1).
pub fn perspective(vertical_fov f64, aspect_ratio f64, near f64, far f64) math.DMat4 {
	return camera.rh_directx_perspective(vertical_fov, aspect_ratio, near, far)
}

// perspective_infinite is a perspective projection with the far plane at
// infinity: depth from `near` (0) toward 1.
pub fn perspective_infinite(vertical_fov f64, aspect_ratio f64, near f64) math.DMat4 {
	return camera.rh_directx_perspective_infinite(vertical_fov, aspect_ratio, near)
}

// perspective_infinite_reverse is a reversed-depth infinite perspective
// projection: `near` maps to depth 1 and infinity to 0, for better depth
// precision. Bevy's 3D cameras use this one.
pub fn perspective_infinite_reverse(vertical_fov f64, aspect_ratio f64, near f64) math.DMat4 {
	return camera.rh_directx_perspective_infinite_reverse(vertical_fov, aspect_ratio, near)
}

// orthographic is an orthographic projection of the box [left, right] ×
// [bottom, top] × [-near, -far] onto clip space, depth from `near` (0) to
// `far` (1).
pub fn orthographic(left f64, right f64, bottom f64, top f64, near f64, far f64) math.DMat4 {
	return camera.rh_directx_orthographic(left, right, bottom, top, near, far)
}

// frustum is a perspective projection from the near-plane rectangle [left,
// right] × [bottom, top] at distance `near`, depth from `near` (0) to
// `far` (1).
pub fn frustum(left f64, right f64, bottom f64, top f64, near f64, far f64) math.DMat4 {
	return camera.rh_directx_frustum(left, right, bottom, top, near, far)
}
