module pbr

import math as stdmath
import volery.pkg.color
import volery.pkg.shader
import volery.shaders.gen

// Bevy's `split_range` tests: remainders go to the first ranges, never more
// ranges than items.
fn test_split_range_matches_bevy() {
	assert split_range(0, 10, 3) == [[0, 4]!, [4, 7]!, [7, 10]!]
	assert split_range(0, 2, 5) == [[0, 1]!, [1, 2]!]
	assert split_range(3, 9, 1) == [[3, 9]!]
	assert split_range(0, 8, 4) == [[0, 2]!, [2, 4]!, [4, 6]!, [6, 8]!]
	assert split_range(0, 0, 3).len == 0
}

// Quality levels are Bevy's key values and tap counts; the key's quality
// field round-trips.
fn test_quality_keys_and_taps() {
	assert ScreenSpaceTransmissionQuality.low.blur_taps() == 4
	assert ScreenSpaceTransmissionQuality.medium.blur_taps() == 8
	assert ScreenSpaceTransmissionQuality.high.blur_taps() == 16
	assert ScreenSpaceTransmissionQuality.ultra.blur_taps() == 32
	for q in [ScreenSpaceTransmissionQuality.low, .medium, .high, .ultra] {
		k := transmissive_view_key(ScreenSpaceTransmission{ quality: q })
		assert k.has(mesh_key_view_transmission_texture)
		assert k.specular_transmission_quality() == q
	}
	assert ScreenSpaceTransmission{}.steps == 1
	assert ScreenSpaceTransmission{}.quality == .medium
}

// Bevy's defaults, key bits, defs and phase; the uniform's two new rows.
fn test_material_transmission_key_defs_and_uniform() ! {
	plain := StandardMaterial{}
	assert plain.ior == 1.5 && stdmath.is_inf(plain.attenuation_distance, 1)
	assert !plain.uses_screen_space_specular_transmission()
	assert standard_material_defs(&plain).len == 0
	glass := StandardMaterial{
		specular_transmission: 0.9
		diffuse_transmission:  1
		thickness:             1.8
		ior:                   1.33
		attenuation_distance:  2
		attenuation_color:     color.linear_rgba(0.5, 0.25, 1, 1)
	}
	base := plain.pipeline_key(1)!
	key := glass.pipeline_key(1)!
	assert key == base | (u64(1) << 29) | (u64(1) << 30)
	paper := StandardMaterial{
		diffuse_transmission: 0.6
	}
	assert paper.pipeline_key(1)! == base | (u64(1) << 29)
	assert standard_material_defs(&glass).map(it.name) == [
		'STANDARD_MATERIAL_DIFFUSE_TRANSMISSION',
		'STANDARD_MATERIAL_SPECULAR_TRANSMISSION',
		'STANDARD_MATERIAL_DIFFUSE_OR_SPECULAR_TRANSMISSION',
	]
	assert standard_material_defs(&paper).map(it.name) == [
		'STANDARD_MATERIAL_DIFFUSE_TRANSMISSION',
		'STANDARD_MATERIAL_DIFFUSE_OR_SPECULAR_TRANSMISSION',
	]
	u := standard_material_uniform(&glass)!
	assert u.transmission == [f32(0.9), 1, 1.8, 1.33]!
	assert u.attenuation == [f32(0.5), 0.25, 1, 2]!
	// An infinite distance (Bevy's default) packs as 0: no attenuation.
	assert standard_material_uniform(&plain)!.attenuation[3] == 0
	assert sizeof(StandardMaterialUniform) == 688
	// The transmissive phase, whatever the alpha mode (Bevy's
	// `reads_view_transmission_texture` before the alpha mode).
	assert PreparedMaterial{
		reads_view_transmission_texture: true
		alpha_mode:                      .blend
	}.phase() == .transmissive
	assert PreparedMaterial{
		alpha_mode: .blend
	}.phase() == .transparent
	validate_standard_inputs(&glass)!
	if _ := validate_standard_inputs(&StandardMaterial{ specular_transmission: 1.5 }) {
		assert false
	}
	if _ := validate_standard_inputs(&StandardMaterial{ thickness: -1 }) {
		assert false
	}
}

fn transmission_test_defs(view_texture bool, diffuse bool) []shader.ShaderDefVal {
	mut defs := [shader.def_bool('VERTEX_POSITIONS', true), shader.def_bool('VERTEX_NORMALS', true),
		shader.def_bool('STANDARD_MATERIAL_SPECULAR_TRANSMISSION', true),
		shader.def_bool('STANDARD_MATERIAL_DIFFUSE_OR_SPECULAR_TRANSMISSION', true)]
	if diffuse {
		defs << shader.def_bool('STANDARD_MATERIAL_DIFFUSE_TRANSMISSION', true)
	}
	if view_texture {
		defs << shader.def_bool('VIEW_TRANSMISSION_TEXTURE', true)
		defs << shader.def_int('SCREEN_SPACE_SPECULAR_TRANSMISSION_BLUR_TAPS', 16)
	}
	return defs
}

// The transmissive variants compile on every dialect: the view transmission
// texture in view 10 (fragment), the mesh transform in flat outputs, the
// depth-prepass rejection; without the view texture only the environment
// is refracted and view 10 is unused. On GL 4.1 a plain transmissive
// material with the depth prepass stays within sixteen images.
fn test_transmission_variants_on_every_dialect() {
	t := gen.table()
	for d in shader.all_dialects() {
		for view_texture in [true, false] {
			for diffuse in [true, false] {
				mut defs := transmission_test_defs(view_texture, diffuse)
				if d == .glsl410 {
					defs << shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
				}
				v := t.get('pbr::render::standard_material', d, defs) or {
					panic('${d} ${view_texture} ${diffuse}: ${err}')
				}
				views := v.views.filter(it.slot == view_transmission_texture_slot)
				if view_texture {
					assert views.len == 1 && views[0].stage == .fragment
				} else {
					assert views.len == 0
				}
			}
		}
		mut prepass := transmission_test_defs(true, true)
		prepass << shader.def_bool('DEPTH_PREPASS', true)
		if d == .glsl410 {
			prepass << shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
		}
		v := t.get('pbr::render::standard_material', d, prepass) or { panic('${d}: ${err}') }
		assert v.views.any(it.slot == view_transmission_texture_slot)
		assert v.views.any(it.slot == 3) // prepass depth
		if d == .glsl410 {
			assert v.pairs.filter(it.stage == .fragment).len <= 16
		}
	}
}

// Diffuse transmission alone needs no view texture (Bevy's opaque phase).
fn test_diffuse_transmission_variant_without_view_texture() {
	t := gen.table()
	defs := [shader.def_bool('VERTEX_POSITIONS', true), shader.def_bool('VERTEX_NORMALS', true),
		shader.def_bool('STANDARD_MATERIAL_DIFFUSE_TRANSMISSION', true),
		shader.def_bool('STANDARD_MATERIAL_DIFFUSE_OR_SPECULAR_TRANSMISSION', true),
		shader.def_bool('AREA_LIGHT_LUTS', true), shader.def_bool('LIGHT_TEXTURES', true)]
	for d in shader.all_dialects() {
		mut all := defs.clone()
		if d == .glsl410 {
			all << shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
		}
		v := t.get('pbr::render::standard_material', d, all) or { panic('${d}: ${err}') }
		assert !v.views.any(it.slot == view_transmission_texture_slot)
	}
}
