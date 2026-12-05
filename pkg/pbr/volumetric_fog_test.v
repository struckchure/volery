module pbr

import math as stdmath
import volery.shaders.gen
import volery.pkg.color
import volery.pkg.light
import volery.pkg.math
import volery.pkg.math.proj
import volery.pkg.render
import volery.pkg.shader

// Volumetric fog (T11w): Bevy's defaults.
fn test_volumetric_fog_defaults() {
	f := light.VolumetricFog{}
	assert f.step_count == 64 && f.ambient_intensity == 0.1 && f.jitter == 0
	assert f.ambient_color == color.color_white
	v := light.FogVolume{}
	assert v.density_factor == 0.1 && v.absorption == 0.3 && v.scattering == 0.3
	assert v.scattering_asymmetry == 0.5 && v.light_intensity == 1
	assert v.density_texture == none && v.density_texture_offset == math.Vec3{}
	assert v.required().len == 2
}

// Bevy's `orthographic_camera_outside_rotated_fog_volume`: a rotated fog
// volume that doesn't reach the near plane isn't interior.
fn test_orthographic_camera_outside_rotated_fog_volume() {
	clip_from_view := proj.orthographic(-5, 5, -5, 5, 1000, 0)
	world_from_local := math.mat4_from_rotation_translation(math.quat_from_rotation_y(stdmath.pi / 4),
		math.Vec3{1, 0, -2})
	assert !fog_volume_reaches_near_plane(world_from_local, clip_from_view)
}

fn fog_test_projection() math.Mat4 {
	return proj.perspective_infinite_reverse(f32(stdmath.pi / 4), 1, 0.1)
}

// A camera inside a volume draws the near-plane quad; outside it, the cube.
fn test_fog_volume_interior_and_hull_transform() {
	clip_from_view := fog_test_projection()
	world_from_view := math.mat4_from_translation(math.Vec3{0, 0, 10})
	inside := volumetric_fog_uniform(clip_from_view, world_from_view, light.VolumetricFog{},
		light.FogVolume{}, math.mat4_from_scale(math.Vec3{30, 30, 30}))
	assert inside.interior
	// The plane's corners land on the screen's corners at the near plane.
	corner := inside.clip_from_local.mul_vec4(math.Vec4{1, -1, 0, 1})
	assert stdmath.abs(corner.x / corner.w - 1) < 1e-5 && stdmath.abs(corner.y / corner.w + 1) < 1e-5
	assert stdmath.abs(corner.z / corner.w - 1) < 1e-5
	outside := volumetric_fog_uniform(clip_from_view, world_from_view, light.VolumetricFog{},
		light.FogVolume{}, math.mat4_identity)
	assert !outside.interior
	expected := clip_from_view * world_from_view.inverse()
	got := outside.clip_from_local.to_cols_array()
	for i, e in expected.to_cols_array() {
		assert stdmath.abs(got[i] - e) < 1e-4
	}
}

// The settings block: Bevy's `VolumetricFogUniform` fields in vec4s, the
// six inward face planes in view space and the bounding radius.
fn test_volumetric_fog_uniform_packing() {
	world_from_view := math.mat4_from_translation(math.Vec3{0, 0, 10})
	volume := light.FogVolume{
		fog_color:              color.Color(color.LinearRgba{0.5, 0.25, 1, 1})
		density_factor:         0.7
		absorption:             0.2
		scattering:             0.4
		scattering_asymmetry:   0.8
		light_intensity:        2
		density_texture_offset: math.Vec3{0.1, 0.2, 0.3}
	}
	fog := light.VolumetricFog{
		ambient_intensity: 0.25
		jitter:            0.5
		step_count:        32
	}
	u := volumetric_fog_uniform(fog_test_projection(), world_from_view, fog, volume,
		math.mat4_from_scale(math.Vec3{2, 2, 2}))
	assert u.fragment.len == 256
	unsafe {
		f := &f32(&u.fragment[0])
		// uvw_from_world maps the world origin to the cube's centre.
		assert f[12] == 0.5 && f[13] == 0.5 && f[14] == 0.5 && f[0] == 0.5
		// The +X face's plane: normal +X through x = -1, ten metres away
		// along -z in view space.
		assert stdmath.abs(f[16] - 1) < 1e-5 && stdmath.abs(f[19] - 1) < 1e-5
		// The +Z face's plane (normal +Z through local z = -0.5, view z = -11).
		assert stdmath.abs(f[32 + 2] - 1) < 1e-5 && stdmath.abs(f[32 + 3] - 11) < 1e-4
		assert f[40] == 0.5 && f[41] == 0.25 && f[42] == 1 && f[43] == 0.25
		assert f[44] == 1 && f[47] == 32
		// Bounding radius: half the cube's diagonal, scaled by 2.
		assert stdmath.abs(f[51] - f32(stdmath.sqrt(3))) < 1e-5
		assert f[52] == f32(0.2) && f[53] == f32(0.4) && f[54] == f32(0.7) && f[55] == f32(0.8)
		assert f[56] == f32(0.1) && f[58] == f32(0.3) && f[59] == 2 && f[60] == 0.5
	}
}

// The cube hull is 36 outward counter-clockwise vertices; the plane faces +z.
fn test_fog_hulls_face_outward() {
	cube := fog_cube_positions()
	assert cube.len == 108
	for t in 0 .. 12 {
		a := math.Vec3{cube[t * 9], cube[t * 9 + 1], cube[t * 9 + 2]}
		b := math.Vec3{cube[t * 9 + 3], cube[t * 9 + 4], cube[t * 9 + 5]}
		c := math.Vec3{cube[t * 9 + 6], cube[t * 9 + 7], cube[t * 9 + 8]}
		n := (b - a).cross(c - a)
		centre := (a + b + c).mul_scalar(f32(1) / 3)
		assert n.dot(centre) > 0
	}
	plane := fog_plane_positions()
	a := math.Vec3{plane[0], plane[1], plane[2]}
	b := math.Vec3{plane[3], plane[4], plane[5]}
	c := math.Vec3{plane[6], plane[7], plane[8]}
	assert (b - a).cross(c - a).z > 0
}

// Volumetric lights carry bit 2 in texel 3's y; contact shadows keep bit 1.
fn test_volumetric_light_flag_packing() ! {
	packed := pack_physical_lighting(PhysicalLighting{
		lights: [
			PhysicalLight{
				radiance:   math.Vec3{1, 1, 1}
				direction:  math.Vec3{0, 1, 0}
				volumetric: true
			},
			PhysicalLight{
				radiance:        math.Vec3{1, 1, 1}
				direction:       math.Vec3{0, 1, 0}
				volumetric:      true
				contact_shadows: true
			},
			PhysicalLight{
				radiance:        math.Vec3{1, 1, 1}
				direction:       math.Vec3{0, 1, 0}
				contact_shadows: true
			},
		]
	})!
	unsafe {
		f := &f32(&packed.texture.data[0])
		assert f[13] == 2 && f[16 + 13] == 3 && f[32 + 13] == 1
	}
}

// The pass runs in the `volumetric_fog` stage, first of all.
fn test_volumetric_fog_stage_runs_first() {
	assert render.pre_tonemapping_stages[0] == .volumetric_fog
	desc := volumetric_fog_pipeline(.rgba16_float, [])
	assert desc.depth_stencil == none
	blend := desc.fragment?.targets[0].blend?
	assert blend.color.src_factor == .one && blend.color.dst_factor == .one_minus_src_alpha
	assert blend.alpha.src_factor == .zero && blend.alpha.dst_factor == .one
}

// The fog program compiles on every dialect with each def: the hull
// transform in vertex block 2, the 256-byte settings in fragment block 3,
// the light table, shadows and depth in views 0, 1 and 3, the density
// texture in view 20 with its sampler in slot 6; within GL 4.1's sixteen
// images.
fn test_volumetric_fog_program_compiles_on_every_dialect() {
	t := gen.table()
	for d in shader.all_dialects() {
		for multisampled in [false, true] {
			for density in [false, true] {
				for pcss in [false, true] {
					defs := volumetric_fog_defs(multisampled, density, pcss)
					v := t.get(volumetric_fog_module, d, defs) or {
						panic('${d} ${multisampled} ${density} ${pcss}: ${err}')
					}
					assert v.uniform_blocks.any(it.slot == volumetric_fog_vertex_block
						&& it.stage == .vertex && it.size == 64), '${d}'
					assert v.uniform_blocks.any(it.slot == volumetric_fog_block
						&& it.stage == .fragment && it.size == 256), '${d}'
					for slot in [0, 1, volumetric_fog_depth_view] {
						assert v.views.any(it.slot == slot && it.stage == .fragment), 'view ${slot} on ${d}'
					}
					assert v.views.any(it.slot == volumetric_fog_density_view) == density
					assert v.samplers.any(it.slot == volumetric_fog_density_sampler) == density
					if d == .glsl410 {
						assert v.pairs.filter(it.stage == .fragment).len <= 16
					}
				}
			}
		}
	}
}
