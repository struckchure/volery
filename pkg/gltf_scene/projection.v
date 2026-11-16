// Module gltf_scene instantiates static decoded glTF scenes using existing ECS,
// transform, mesh, material, camera and light components.
module gltf_scene

import math as stdmath
import volery.pkg.camera
import volery.pkg.gltf
import volery.pkg.math
import volery.pkg.math.proj

// GltfPerspective preserves glTF's finite/infinite far plane and optional fixed
// aspect ratio. Both projection kinds use the engine's reverse-Z convention.
// An infinite projection still needs a finite distance for CPU frustum culling.
pub struct GltfPerspective {
pub mut:
	fov          f32
	near         f32
	zfar         ?f32
	fixed_aspect ?f32
	aspect_ratio f32 = 1
	culling_far  f32 = 1000
}

// get_clip_from_view preserves the authored depth range, with reverse Z.
pub fn (p GltfPerspective) get_clip_from_view() math.Mat4 {
	if far := p.zfar {
		return proj.perspective(p.fov, p.aspect_ratio, far, p.near)
	}
	return proj.perspective_infinite_reverse(p.fov, p.aspect_ratio, p.near)
}

// far is the authored far plane, or the explicit infinite-camera culling limit.
pub fn (p GltfPerspective) far() f32 {
	return p.zfar or { p.culling_far }
}

// get_frustum_corners uses the shared engine perspective geometry.
pub fn (p GltfPerspective) get_frustum_corners(z_near f32, z_far f32) []math.Vec3A {
	return camera.PerspectiveProjection{ fov: p.fov, aspect_ratio: p.aspect_ratio }.get_frustum_corners(z_near, z_far)
}

// update adapts only cameras without an authored fixed aspect ratio.
pub fn (mut p GltfPerspective) update(width f32, height f32) {
	p.aspect_ratio = p.fixed_aspect or {
		ratio := math.aspect_ratio(width, height) or { panic(err) }
		ratio.ratio()
	}
}

fn camera_projection(source gltf.GltfCamera, infinite_culling_far f32) !camera.Projection {
	if !finite(source.znear) || source.znear < 0 {
		return error('gltf_scene: invalid camera near plane')
	}
	if source.type == 'perspective' {
		if source.znear == 0 || !finite(source.yfov) || source.yfov <= 0 || source.yfov >= stdmath.pi {
			return error('gltf_scene: invalid perspective camera')
		}
		if far := source.zfar {
			if !finite(far) || far <= source.znear {
				return error('gltf_scene: invalid camera far plane')
			}
		} else if !finite(infinite_culling_far) || infinite_culling_far <= source.znear {
			return error('gltf_scene: infinite camera requires culling_far > near')
		}
		aspect := source.aspect_ratio or { f32(1) }
		if !finite(aspect) || aspect <= 0 {
			return error('gltf_scene: invalid camera aspect ratio')
		}
		return camera.Projection.custom(GltfPerspective{
			fov:          source.yfov
			near:         source.znear
			zfar:         source.zfar
			fixed_aspect: source.aspect_ratio
			aspect_ratio: aspect
			culling_far:  infinite_culling_far
		})
	}
	if source.type != 'orthographic' || !finite(source.xmag) || !finite(source.ymag)
		|| source.xmag <= 0 || source.ymag <= 0 || !finite(2 * source.xmag) || !finite(2 * source.ymag) {
		return error('gltf_scene: invalid orthographic camera')
	}
	far := source.zfar or { return error('gltf_scene: orthographic camera requires zfar') }
	if !finite(far) || far <= source.znear {
		return error('gltf_scene: invalid camera far plane')
	}
	return camera.Projection.from_orthographic(camera.OrthographicProjection{
		near:         source.znear
		far:          far
		area:         math.rect(-source.xmag, -source.ymag, source.xmag, source.ymag)
		scaling_mode: camera.ScalingMode{ kind: .fixed, a: 2 * source.xmag, b: 2 * source.ymag }
	})
}

fn finite(value f32) bool {
	return !stdmath.is_nan(value) && !stdmath.is_inf(value, 0)
}
