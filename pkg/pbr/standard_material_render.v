module pbr

import math as stdmath
import volery.pkg.app
import volery.pkg.anti_alias
import volery.pkg.environment_render
import volery.pkg.material
import volery.pkg.post_process
import volery.pkg.render
import volery.pkg.shader

// PbrPlugin registers StandardMaterial with the canonical generic material
// pipeline and per-view physical light preparation. It owns no device, pass,
// pipeline cache or presentation.
pub struct PbrPlugin {}

// build registers the concrete adapter with the existing material pipeline.
pub fn (p PbrPlugin) build(mut a app.App) {
	mut ctx := render.context()
	ctx.linear_3d = true
	if !a.is_plugin_added[environment_render.EnvironmentPlugin]() {
		a.add_plugins(environment_render.EnvironmentPlugin{})
	}
	if !a.is_plugin_added[PhysicalLightingPlugin]() {
		a.add_plugins(PhysicalLightingPlugin{})
	}
	if !a.is_plugin_added[ShadowPlugin]() { a.add_plugins(ShadowPlugin{}) }
	if !a.is_plugin_added[PrepassPlugin]() { a.add_plugins(PrepassPlugin{}) }
	if !a.is_plugin_added[DeferredPlugin]() { a.add_plugins(DeferredPlugin{}) }
	if !a.is_plugin_added[SkinningPlugin]() { a.add_plugins(SkinningPlugin{}) }
	if !a.is_plugin_added[ScreenSpaceAmbientOcclusionPlugin]() {
		a.add_plugins(ScreenSpaceAmbientOcclusionPlugin{})
	}
	if !a.is_plugin_added[ScreenSpaceReflectionsPlugin]() {
		a.add_plugins(ScreenSpaceReflectionsPlugin{})
	}
	if !a.is_plugin_added[VolumetricFogPlugin]() {
		a.add_plugins(VolumetricFogPlugin{})
	}
	if !a.is_plugin_added[OrderIndependentTransparencyPlugin]() {
		a.add_plugins(OrderIndependentTransparencyPlugin{})
	}
	if !a.is_plugin_added[AtmospherePlugin]() {
		a.add_plugins(AtmospherePlugin{})
	}
	if !a.is_plugin_added[post_process.BloomPlugin]() { a.add_plugins(post_process.BloomPlugin{}) }
	if !a.is_plugin_added[post_process.MotionBlurPlugin]() {
		a.add_plugins(post_process.MotionBlurPlugin{})
	}
	if !a.is_plugin_added[post_process.DepthOfFieldPlugin]() {
		a.add_plugins(post_process.DepthOfFieldPlugin{})
	}
	if !a.is_plugin_added[post_process.EffectStackPlugin]() {
		a.add_plugins(post_process.EffectStackPlugin{})
	}
	if !a.is_plugin_added[anti_alias.AntiAliasPlugin]() {
		a.add_plugins(anti_alias.AntiAliasPlugin{})
	}
	a.add_plugins(MaterialPlugin[StandardMaterial]{
		shader_module: standard_material_module
		prepare:       prepare_standard_material
		bind_view:     bind_standard_view
		bind_mesh:     bind_standard_mesh
	})
	if !a.is_plugin_added[ForwardDecalPlugin]() {
		a.add_plugins(ForwardDecalPlugin{})
	}
}

// Full I4 UB3: 43 std140 vec4s/688B, first four retain the constant-slice offsets.
// The rest are normal/occlusion/face controls, specular tint/encoding, thirteen
// two-row UV transforms, extensions/parallax/lightmap/flags, five CURRENT
// extended-image sampler descriptors and transmission (specular, diffuse,
// thickness, IOR; attenuation colour and distance, 0 when infinite). No view/light/shadow/environment data is
// duplicated here. Per-view/per-mesh patches never mutate the prepared asset.
struct StandardMaterialUniform {
mut:
	base_color       [4]f32
	alpha            [4]f32
	surface          [4]f32
	emissive         [4]f32
	normal_occlusion [4]f32
	specular         [4]f32
	uv_rows          [26][4]f32
	extensions       [4]f32
	parallax         [4]f32
	lightmap_info    [4]f32
	extension_flags  [4]f32
	extra_samplers   [5][4]f32
	transmission     [4]f32
	attenuation      [4]f32
}

fn standard_material_uniform(m &StandardMaterial) !StandardMaterialUniform {
	c := m.base_color.to_linear()
	tint := m.specular_tint.to_linear()
	attenuation := m.attenuation_color.to_linear()
	// Bevy's ATTENUATION_ENABLED flag is a finite distance; 0 here.
	distance := if stdmath.is_inf(m.attenuation_distance, 0) {
		f32(0)
	} else {
		m.attenuation_distance
	}
	return StandardMaterialUniform{
		base_color:       [c.red, c.green, c.blue, c.alpha]!
		alpha:            [m.alpha_cutoff, f32(m.alpha_mode), if m.unlit { f32(1) } else { f32(0) },
			f32(0)]!
		surface:          [m.perceptual_roughness, m.metallic, m.reflectance, f32(0)]!
		emissive:         [m.emissive.red, m.emissive.green, m.emissive.blue, m.emissive.alpha]!
		normal_occlusion: [m.normal_map_scale, if m.flip_normal_map_y { f32(-1) } else { f32(1) },
			m.occlusion_strength, if m.double_sided { f32(1) } else { f32(0) }]!
		specular:         [tint.red, tint.green, tint.blue, f32(m.specular_texture_encoding)]!
		uv_rows:          standard_uv_rows(m)!
		extensions:       [m.anisotropy_strength, m.anisotropy_rotation, m.clearcoat,
			m.clearcoat_perceptual_roughness]!
		parallax:         [m.parallax_depth_scale, m.max_parallax_layer_count,
			f32(m.relief_mapping_search_steps), f32(m.parallax_mapping_method)]!
		lightmap_info:    [m.lightmap_exposure, f32(0), f32(0), f32(0)]!
		extension_flags:  [m.clearcoat_normal_scale, if m.fog_enabled { f32(1) } else { f32(0) },
			f32(0), f32(0)]!
		transmission:     [m.specular_transmission, m.diffuse_transmission, m.thickness, m.ior]!
		attenuation:      [attenuation.red, attenuation.green, attenuation.blue, distance]!
	}
}

// Map explicitly: the data enum and renderer enum are independent contracts.
fn standard_alpha_mode(mode AlphaMode) material.AlphaMode {
	return match mode {
		.opaque { .opaque }
		.mask { .mask }
		.blend { .blend }
		.premultiplied { .premultiplied }
		.add { .add }
		.multiply { .multiply }
		.alpha_to_coverage { .alpha_to_coverage }
	}
}

// standard_material_module is StandardMaterial's forward program (Bevy's `pbr.wesl`).
const standard_material_module = 'pbr::render::standard_material'

fn prepare_standard_material(m &StandardMaterial, mut _ render.RenderContext) !PreparedMaterial {
	validate_standard_inputs(m)!
	bindings := standard_image_bindings(m)!
	u := standard_material_uniform(m)!
	bytes := unsafe { (&u8(&u)).vbytes(int(sizeof(StandardMaterialUniform))).clone() }
	return PreparedMaterial{
		uniforms:                        [
			material.UniformBlock{
				binding: shader.ub_material_first
				bytes:   bytes
			},
		]
		bind_group:                      render.BindGroup.new([], [])
		image_bindings:                  bindings
		required_vertex_attributes:      standard_required_attributes(m)
		raster_state:                    MaterialRasterState{
			cull_mode:  match m.cull_mode {
				.back { ?render.Face(.back) }
				.front { ?render.Face(.front) }
				.none { none }
			}
			depth_bias: render.DepthBiasState{ constant_f32: m.depth_bias }
		}
		// Feature values are dynamic uniforms in one superset shader; only the
		// extension images are declared per material (GL 4.1's image budget).
		shader_defs:                     standard_material_defs(m)
		alpha_mode:                      standard_alpha_mode(m.alpha_mode)
		opaque_method:                   m.opaque_render_method
		// Bevy's `reads_view_transmission_texture`: the transmissive phase.
		reads_view_transmission_texture: m.uses_screen_space_specular_transmission()
	}
}

// standard_material_defs declares the extension images the material uses,
// with Bevy's def names for its texture features (`pbr_anisotropy_texture`,
// `pbr_multi_layer_material_textures`, `pbr_specular_textures`). Bevy sets
// them for every material when the feature is on; Volery sets them only for
// materials with those textures, which keeps a plain material within GL
// 4.1's sixteen images with room for the view inputs Phase 11 adds.
fn standard_material_defs(m &StandardMaterial) []shader.ShaderDefVal {
	mut defs := []shader.ShaderDefVal{}
	if _ := m.anisotropy_texture {
		defs << shader.def_bool('PBR_ANISOTROPY_TEXTURE_SUPPORTED', true)
	}
	mut coat := false
	if _ := m.clearcoat_texture { coat = true }
	if _ := m.clearcoat_roughness_texture { coat = true }
	if _ := m.clearcoat_normal_texture { coat = true }
	if coat {
		defs << shader.def_bool('PBR_MULTI_LAYER_MATERIAL_TEXTURES_SUPPORTED', true)
	}
	if _ := m.specular_color_texture {
		defs << shader.def_bool('PBR_SPECULAR_TEXTURES_SUPPORTED', true)
	}
	// Bevy's transmission defs (`StandardMaterial::specialize`).
	diffuse := m.diffuse_transmission > 0
	specular := m.uses_screen_space_specular_transmission()
	if diffuse {
		defs << shader.def_bool('STANDARD_MATERIAL_DIFFUSE_TRANSMISSION', true)
	}
	if specular {
		defs << shader.def_bool('STANDARD_MATERIAL_SPECULAR_TRANSMISSION', true)
	}
	if diffuse || specular {
		defs << shader.def_bool('STANDARD_MATERIAL_DIFFUSE_OR_SPECULAR_TRANSMISSION', true)
	}
	return defs
}
