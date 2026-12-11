module pbr

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.color
import volery.pkg.image
import volery.pkg.material
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shader
import volery.shaders.gen

fn standard_uniform_f32_at(bytes []u8, offset int) f32 {
	return unsafe { *(&f32(&bytes[offset])) }
}

fn test_standard_material_uses_registered_canonical_preparation() ! {
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	application.add_plugins(image.ImagePlugin{})
	application.add_plugins(mesh.MeshPlugin{})
	application.add_plugins(render.RenderPlugin{})
	application.add_plugins(PbrPlugin{})
	mut ctx := render.context()
	props := material_properties(material_type_of[StandardMaterial]())
	assert props.shader_module == 'pbr::render::standard_material'
	source := StandardMaterial{
		unlit:        true
		base_color:   color.linear_rgba(0.25, 0.5, 0.75, 0.4)
		alpha_mode:   .mask
		alpha_cutoff: 0.3
	}
	prepared := props.prepare(voidptr(&source), mut ctx)!
	assert prepared.material_type == props.material_type
	assert prepared.phase() == .alpha_mask
	assert prepared.uniforms.len == 1
	assert prepared.uniforms[0].binding == shader.ub_material_first
	assert prepared.uniforms[0].bytes.len == 688
	assert standard_uniform_f32_at(prepared.uniforms[0].bytes, 0) == 0.25
	assert standard_uniform_f32_at(prepared.uniforms[0].bytes, 12) == 0.4
	assert standard_uniform_f32_at(prepared.uniforms[0].bytes, 16) == 0.3
	assert standard_uniform_f32_at(prepared.uniforms[0].bytes, 24) == 1
	assert props.bind_view != none
	assert props.bind_mesh != none
	assert ctx.linear_3d
	// The render-asset callback must not bypass the registered adapter.
	render_asset := prepare_material_asset(&source, mut ctx)!
	assert render_asset.prepared.alpha_mode == material.AlphaMode.mask
	assert render_asset.prepared.uniforms[0].bytes == prepared.uniforms[0].bytes
}

fn test_standard_material_preparation_rejects_invalid_inputs() {
	mut ctx := render.RenderContext{}
	for invalid in [
		StandardMaterial{ anisotropy_strength: 1.5 },
		StandardMaterial{ clearcoat: -0.5 },
		StandardMaterial{ depth_bias: math.f32_nan },
		StandardMaterial{ max_parallax_layer_count: 257 },
		StandardMaterial{ relief_mapping_search_steps: 33 },
	] {
		if _ := prepare_standard_material(&invalid, mut ctx) {
			assert false, 'invalid physical input must not silently disappear'
		}
	}
}

fn test_standard_material_prepares_real_raster_and_extension_inputs() ! {
	mut ctx := render.RenderContext{}
	m := StandardMaterial{
		anisotropy_strength: 0.5
		clearcoat:           0.5
		specular_tint:       color.linear_rgb(1, 0.5, 0.25)
		double_sided:        true
		cull_mode:           .none
		depth_bias:          0.1
		alpha_mode:          .alpha_to_coverage
	}
	pm := prepare_standard_material(&m, mut ctx)!
	raster := pm.raster_state or { panic('material raster state missing') }
	if _ := raster.cull_mode {
		assert false, 'CullMode.none must disable face culling'
	}
	assert raster.depth_bias.effective_constant() == 0.1
	assert pm.phase() == .opaque
	assert mesh.attribute_tangent.id in pm.required_vertex_attributes
	assert pm.image_bindings.len == 12
}

fn test_standard_physical_uniform_and_emissive_exposure_weight() ! {
	mut ctx := render.RenderContext{}
	m := StandardMaterial{
		metallic:             0.75
		perceptual_roughness: 0.3
		reflectance:          0.4
		emissive:             color.LinearRgba{ red: 2, green: 3, blue: 4, alpha: 0.25 }
	}
	pm := prepare_standard_material(&m, mut ctx)!
	bytes := pm.uniforms[0].bytes
	assert bytes.len == 688
	assert standard_uniform_f32_at(bytes, 24) == 0
	assert standard_uniform_f32_at(bytes, 32) == 0.3
	assert standard_uniform_f32_at(bytes, 36) == 0.75
	assert standard_uniform_f32_at(bytes, 40) == 0.4
	assert standard_uniform_f32_at(bytes, 48) == 2
	assert standard_uniform_f32_at(bytes, 60) == 0.25
	radiance := math.Vec3{2, 4, 6}
	assert expose_physical_lighting(radiance, math.Vec4{10, 20, 30, 0}, 0.25) ==
		math.Vec3{10.5, 21, 31.5}
	assert expose_physical_lighting(radiance, math.Vec4{10, 20, 30, 1}, 0.25) ==
		math.Vec3{3, 6, 9}
}

fn test_standard_material_alpha_modes_preserve_canonical_phases() {
	assert standard_alpha_mode(.opaque).phase() == .opaque
	assert standard_alpha_mode(.mask).phase() == .alpha_mask
	for mode in [AlphaMode.blend, .premultiplied, .add, .multiply] {
		assert standard_alpha_mode(mode).phase() == .transparent
	}
}

fn test_standard_view_uniform_uses_extracted_exposure() {
	view := render.ExtractedView{
		clip_from_view:  math.mat4_identity
		world_from_view: math.mat4_identity
		exposure:        0.25
	}
	uniform := view_uniform(&view, 0)
	assert standard_uniform_f32_at(uniform.bytes(), 460) == 0.25
}

fn test_standard_generated_stage_view_mirror_and_lighting_abi() {
	t := gen.table()
	mut variants := []shader.ShaderVariant{}
	// Each optional vertex attribute alone, and all of them.
	optional := ['VERTEX_NORMALS', 'VERTEX_UVS_A', 'VERTEX_UVS_B', 'VERTEX_TANGENTS', 'VERTEX_COLORS',
		'MAY_DISCARD']
	mut sets := [][]shader.ShaderDefVal{}
	sets << [shader.def_bool('VERTEX_POSITIONS', true)]
	for o in optional {
		sets << [shader.def_bool('VERTEX_POSITIONS', true), shader.def_bool(o, true)]
	}
	sets << optional.map(shader.def_bool(it, true))
	sets[sets.len - 1] << shader.def_bool('VERTEX_POSITIONS', true)
	for d in shader.all_dialects() {
		for set in sets {
			mut defs := set.clone()
			if d == .glsl410 {
				defs << shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
			}
			variants << *(t.get('pbr::render::standard_material', d, defs) or { panic(err) })
		}
	}
	assert variants.len > 0
	for variant in variants {
		vertex_view := variant.uniform_blocks.filter(it.slot == shader.ub_view)
		fragment_view := variant.uniform_blocks.filter(it.slot == shader.ub_view_fragment)
		assert vertex_view.len == 1 && fragment_view.len == 1
		assert vertex_view[0].stage == .vertex && fragment_view[0].stage == .fragment
		assert vertex_view[0].size == 784 && fragment_view[0].size == vertex_view[0].size
		assert variant.uniform_blocks.any(it.slot == shader.ub_material_first && it.size == 688)
		assert variant.uniform_blocks.any(it.slot == physical_light_uniform_slot && it.size == 176)
		assert !variant.uniform_blocks.any(it.slot == 5)
		assert variant.views.any(it.slot == physical_light_view_slot && it.sample_type == .unfilterable_float)
		assert variant.samplers.any(it.slot == physical_light_sampler_slot && it.sampler_type == .nonfiltering)
		// Without the extension-image defs: 16 - 5 images.
		assert variant.views.filter(it.kind == .texture && it.stage == .fragment).len == 11
		assert !variant.views.any(it.slot == render.tonemapping_lut_view_slot)
		assert !variant.samplers.any(it.slot == render.tonemapping_lut_sampler_slot)
	}
}

// The extension images are declared only with their defs (T11c): each def
// adds its images, and all three give the full sixteen, still within GL 4.1.
fn test_standard_extension_image_defs_fit_gl41() {
	t := gen.table()
	base := [shader.def_bool('VERTEX_POSITIONS', true), shader.def_bool('VERTEX_NORMALS', true),
		shader.def_bool('VERTEX_UVS_A', true), shader.def_bool('VERTEX_TANGENTS', true)]
	cases := [
		[]string{},
		['PBR_ANISOTROPY_TEXTURE_SUPPORTED'],
		['PBR_MULTI_LAYER_MATERIAL_TEXTURES_SUPPORTED'],
		['PBR_SPECULAR_TEXTURES_SUPPORTED'],
		['PBR_ANISOTROPY_TEXTURE_SUPPORTED', 'PBR_MULTI_LAYER_MATERIAL_TEXTURES_SUPPORTED',
			'PBR_SPECULAR_TEXTURES_SUPPORTED'],
	]
	expected := [11, 12, 14, 12, 16]
	for i, names in cases {
		for d in [shader.Dialect.metal_macos, .glsl410] {
			mut defs := base.clone()
			defs << names.map(shader.def_bool(it, true))
			if d == .glsl410 {
				defs << shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)
			}
			v := t.get('pbr::render::standard_material', d, defs) or { panic(err) }
			assert v.views.filter(it.kind == .texture && it.stage == .fragment).len == expected[i]
			if d == .glsl410 {
				assert v.pairs.filter(it.stage == .fragment).len <= 16
			}
		}
	}
}

fn test_standard_material_defs_follow_its_extension_textures() {
	plain := StandardMaterial{}
	assert standard_material_defs(&plain).len == 0
	img := asset.Handle[image.Image]{}
	coat := StandardMaterial{
		clearcoat_normal_texture: MaterialTexture{
			handle: img
		}
		specular_color_texture:   MaterialTexture{
			handle: img
		}
	}
	names := standard_material_defs(&coat).map(it.name)
	assert names == ['PBR_MULTI_LAYER_MATERIAL_TEXTURES_SUPPORTED', 'PBR_SPECULAR_TEXTURES_SUPPORTED']
}
