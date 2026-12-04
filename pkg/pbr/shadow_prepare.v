module pbr

import math as stdmath
import volery.pkg.camera
import volery.pkg.light
import volery.pkg.math
import volery.pkg.render

pub const shadow_uniform_slot = 4
pub const shadow_view_slot = 1
pub const shadow_sampler_slot = 1

// Direction points FROM the emitter. light_index addresses the exact physical
// snapshot, never an independently culled or sorted list.
pub struct ShadowRequest {
pub:
	light_index int
	kind        int
	position    math.Vec3
	direction   math.Vec3
	near        f32 = 0.1
	range       f32 = 20
	outer_angle f32 = 0.785398
	depth_bias  f32 = 0.02
	normal_bias f32 = 1.8
	// soft_size is Bevy's `soft_shadow_size`: the light size for PCSS (the
	// directional light's own, a point or spot light's radius); 0 is off.
	soft_size f32
	map_size  int = 1024
	cascades  light.CascadeShadowConfig
	filter    light.ShadowFilteringMethod = .gaussian
	layers    camera.RenderLayers
}

// ShadowUniform is the UB4 fragment ABI (7184 bytes, std140).
// meta: far split, world depth bias, world normal bias/texel, filter.
// extra.x: cascade overlap, extra.y: a cascade's world texel size (PCSS).
// layers: base, count, kind, PCSS light size per physical light.
pub struct ShadowUniform {
pub mut:
	matrices [32]math.Mat4
	meta     [32][4]f32
	extra    [32][4]f32
	layers   [256][4]f32
	options  [4]f32 // reserved
}

// bytes borrows the std140 UB4 fragment payload; the uniform must remain alive
// and unchanged through the tracked draw that consumes this slice.
pub fn (u &ShadowUniform) bytes() []u8 {
	return unsafe { (&u8(u)).vbytes(int(sizeof(ShadowUniform))) }
}

struct ShadowPlan {
mut:
	uniform       ShadowUniform
	size          int = 1
	count         int
	directional   []bool
	caster_layers []camera.RenderLayers
}

// plan_shadows ports the preserved atlas/math algorithm, with no GPU access.
fn plan_shadows(view &render.ExtractedView, requests []ShadowRequest) !ShadowPlan {
	mut plan := ShadowPlan{}
	for request in requests {
		if request.map_size <= 0 || request.map_size > 2048 {
			return error('shadow: map size exceeds portable 2048 texture limit')
		}
		if request.map_size > plan.size {
			plan.size = request.map_size
		}
	}
	mut atlas := light.new_shadow_atlas(plan.size, 32, 2048, 256)!
	mut used := map[int]bool{}
	for request in requests {
		if request.filter == .temporal {
			return error('shadow: temporal filtering requires temporal accumulation')
		}
		if request.light_index < 0 || request.light_index >= 256 || request.kind !in [
			0,
			1,
			2,
		]
			|| request.light_index in used
			|| !math.Vec3{request.depth_bias, request.normal_bias, request.soft_size}.is_finite()
			|| request.depth_bias < 0 || request.normal_bias < 0 || request.soft_size < 0 {
			return error('shadow: invalid or duplicate light request')
		}
		used[request.light_index] = true
		count := if request.kind == 0 {
			request.cascades.num_cascades
		} else if request.kind == 1 {
			6
		} else {
			1
		}
		base := atlas.reserve(count)!
		mut matrices := []math.Mat4{}
		mut far_bounds := []f32{len: count, init: request.range}
		mut normal_scales := []f32{len: count}
		mut texel_sizes := []f32{len: count}
		if request.kind == 0 {
			far_bounds = request.cascades.bounds()!
			mut near := request.cascades.minimum_distance
			for i, far in far_bounds {
				corners := shadow_slice_corners(view, near, far)!
				cascade := light.stabilized_shadow_cascade(corners, request.direction, atlas.size, near, far)!
				matrices << cascade.clip_from_world
				normal_scales[i] = request.normal_bias * f32(stdmath.sqrt2) * cascade.texel_size
				texel_sizes[i] = cascade.texel_size
				near = far * (1 - request.cascades.overlap_proportion)
			}
		} else if request.kind == 1 {
			matrices = light.point_shadow_matrices(request.position, request.near, request.range)!
			for i in 0 .. count {
				normal_scales[i] = request.normal_bias * 2 * f32(stdmath.sqrt2) / f32(atlas.size)
			}
		} else {
			matrices << light.spot_shadow_matrix(request.position, request.direction, request.outer_angle, request.near, request.range)!
			normal_scales[0] = request.normal_bias * 2 * f32(stdmath.tan(request.outer_angle)) * f32(stdmath.sqrt2) / f32(atlas.size)
		}
		for i, matrix in matrices {
			plan.uniform.matrices[base + i] = matrix
			plan.uniform.meta[base + i] = [far_bounds[i], request.depth_bias, normal_scales[i],
				f32(int(request.filter))]!
			plan.uniform.extra[base + i] = [request.cascades.overlap_proportion, texel_sizes[i],
				0, 0]!
			plan.directional << (request.kind == 0)
			plan.caster_layers << request.layers
		}
		plan.uniform.layers[request.light_index] = [f32(base), f32(count), f32(request.kind),
			request.soft_size]!
	}
	plan.count = atlas.used
	return plan
}

fn shadow_slice_corners(view &render.ExtractedView, near f32, far f32) ![]math.Vec3 {
	view_from_world := view.world_from_view.inverse()
	inverse := (view.clip_from_view * view_from_world).inverse()
	if !inverse.is_finite() {
		return error('shadow: singular camera matrix')
	}
	mut result := []math.Vec3{}
	for distance in [near, far] {
		for y in [f32(-1), 1] {
			for x in [f32(-1), 1] {
				a := inverse.project_point3(math.Vec3{x, y, 1})
				b := inverse.project_point3(math.Vec3{x, y, 0.0001})
				za := -view_from_world.transform_point3(a).z
				zb := -view_from_world.transform_point3(b).z
				if stdmath.abs(zb - za) < 0.000001 {
					return error('shadow: degenerate camera slice')
				}
				result << a + (b - a).mul_scalar((distance - za) / (zb - za))
			}
		}
	}
	return result
}
