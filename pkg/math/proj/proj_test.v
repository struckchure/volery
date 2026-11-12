// volery.pkg.math.proj is Bevy's `bevy_math::proj` (glam's
// `camera::rh::proj::directx`): each function equals the `volery.pkg.math.camera`
// one it forwards to (whose glam tests are in camera/camera_test.v), and the
// reversed infinite perspective Bevy's 3D cameras use maps the near plane to
// depth 1.
module proj

import volery.pkg.math
import volery.pkg.math.camera

fn test_proj_forwards_to_camera_rh_directx() {
	fov, ar, near, far := f32(1.2), f32(16.0 / 9.0), f32(0.1), f32(100)
	assert perspective(fov, ar, near, far).to_mat4t() == camera.rh_directx_perspective(fov,
		ar, near, far)
	assert perspective_infinite(fov, ar, near).to_mat4t() == camera.rh_directx_perspective_infinite(fov,
		ar, near)
	assert perspective_infinite_reverse(fov, ar, near).to_mat4t() == camera.rh_directx_perspective_infinite_reverse(fov,
		ar, near)
	assert orthographic(-2, 2, -1, 1, near, far).to_mat4t() == camera.rh_directx_orthographic(f32(-2),
		2, -1, 1, near, far)
	assert frustum(-2, 2, -1, 1, near, far).to_mat4t() == camera.rh_directx_frustum(f32(-2),
		2, -1, 1, near, far)
}

fn test_proj_depth_range() {
	near := f32(0.5)
	// Right-handed: the camera looks down -z.
	p := perspective_infinite_reverse(f32(1.0), f32(1.5), near)
	at_near := p.project_point3(math.vec3(0, 0, -near))
	assert absf(at_near.z - 1) <= 1e-6
	far_away := p.project_point3(math.vec3(0, 0, -1e6))
	assert far_away.z > 0 && far_away.z < 1e-6
	q := perspective(f32(1.0), f32(1.5), near, f32(10))
	assert absf(q.project_point3(math.vec3(0, 0, -near)).z) <= 1e-6
	assert absf(q.project_point3(math.vec3(0, 0, -10)).z - 1) <= 1e-6
}

fn absf(x f32) f32 {
	return if x < 0 { -x } else { x }
}
