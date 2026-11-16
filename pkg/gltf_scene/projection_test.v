module gltf_scene

import math as stdmath
import volery.pkg.gltf
import volery.pkg.math

fn clip_depth(projection math.Mat4, distance f32) f32 {
	v := projection.mul_vec4(math.Vec4{0, 0, -distance, 1})
	return v.z / v.w
}

fn test_gltf_perspective_preserves_finite_far_and_fixed_aspect() ! {
	mut projection := camera_projection(gltf.GltfCamera{
		type:         'perspective'
		yfov:         1
		znear:        0.2
		zfar:         f32(25)
		aspect_ratio: f32(2)
	}, 1000)!
	m := projection.get_clip_from_view()
	assert stdmath.abs(clip_depth(m, 0.2) - 1) < 0.00001
	assert stdmath.abs(clip_depth(m, 25)) < 0.00001
	projection.update(100, 100)
	assert projection.get_clip_from_view() == m
	assert projection.far() == 25
}

fn test_gltf_infinite_perspective_and_fixed_orthographic() ! {
	mut projection := camera_projection(gltf.GltfCamera{ type: 'perspective', yfov: 1, znear: 0.1 }, 250)!
	assert projection.far() == 250
	projection.update(200, 100)
	m := projection.get_clip_from_view()
	assert stdmath.abs(m.y_axis.y / m.x_axis.x - 2) < 0.00001
	assert stdmath.abs(clip_depth(m, 1000000)) < 0.00001
	mut ortho := camera_projection(gltf.GltfCamera{ type: 'orthographic', xmag: 2, ymag: 3, znear: 1, zfar: f32(11) }, 1000)!
	before := ortho.get_clip_from_view()
	assert before.x_axis.x == 0.5
	assert stdmath.abs(before.y_axis.y - f32(1) / 3) < 0.00001
	assert stdmath.abs(clip_depth(before, 1) - 1) < 0.00001
	assert stdmath.abs(clip_depth(before, 11)) < 0.00001
	ortho.update(500, 100)
	assert ortho.get_clip_from_view() == before
}

fn test_orthographic_preflight_rejects_unsupported_or_overflowing_magnitudes() {
	for magnitude in [f32(-1), 0, 3e38] {
		if _ := camera_projection(gltf.GltfCamera{
			type:  'orthographic'
			xmag:  magnitude
			ymag:  1
			znear: 1
			zfar:  f32(10)
		}, 1000) {
			assert false
		}
	}
}
