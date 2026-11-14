module render

import volery.shader
import volery.shaders.gen

// Tonemapping without a GPU: the embedded LUT files, shader defs per
// method, the colour grading uniform, and the generated variants.

fn test_embedded_luts_parse() {
	tony := parse_lut(tony_mc_mapface_lut_file()) or { panic(err) }
	assert tony.width == 48 && tony.height == 48 && tony.depth == 48
	assert tony.format == .rgb9e5_ufloat
	assert tony.texels.len == 48 * 48 * 48 * 4
	agx := parse_lut(agx_lut_file()) or { panic(err) }
	assert agx.width == 32 && agx.depth == 32
	assert agx.format == .rgba16_float
	assert agx.texels.len == 32 * 32 * 32 * 8
	blender := parse_lut(blender_filmic_lut_file()) or { panic(err) }
	assert blender.width == 64 && blender.depth == 64
	assert blender.format == .rgba16_float
	assert blender.texels.len == 64 * 64 * 64 * 8
	if _ := parse_lut('VLUT'.bytes()) {
		assert false, 'a truncated file must fail'
	}
}

fn names(defs []shader.ShaderDefVal) []string {
	return defs.map(it.name)
}

fn test_defs_per_method() {
	assert Tonemapping.default() == .tony_mc_mapface
	assert names(tonemapping_defs(.none, false)) == ['TONEMAP_METHOD_LINEAR']
	assert names(tonemapping_defs(.linear, true)) == ['TONEMAP_METHOD_LINEAR', 'DEBAND_DITHER']
	assert names(tonemapping_defs(.khronos_pbr_neutral, false)) == ['TONEMAP_METHOD_PBR_NEUTRAL']
	assert names(tonemapping_defs(.tony_mc_mapface, false)) == ['TONEMAP_METHOD_TONY_MC_MAPFACE']
	assert Tonemapping.agx.uses_lut() && Tonemapping.blender_filmic.uses_lut()
	assert !Tonemapping.aces_fitted.uses_lut()
	// Mesh pipelines: LDR views with tonemapping enabled only.
	assert names(tonemap_in_shader_defs(false, .agx, true)) == ['TONEMAP_IN_SHADER',
		'TONEMAP_METHOD_AGX', 'DEBAND_DITHER']
	assert tonemap_in_shader_defs(true, .agx, true).len == 0
	assert tonemap_in_shader_defs(false, .none, false).len == 0
	// The pass for `none` is a plain copy.
	mut g := ColorGrading{}
	g.global.hue = 1
	assert names(tonemapping_pass_defs(.none, true, g)) == ['TONEMAP_METHOD_LINEAR']
}

fn test_grading_defs_are_nested() {
	mut g := ColorGrading{}
	assert tonemapping_grading_defs(g).len == 0
	g.midtones.gain = 2
	assert names(tonemapping_grading_defs(g)) == ['SECTIONAL_COLOR_GRADING']
	g = ColorGrading{}
	g.global.tint = 0.1
	assert names(tonemapping_grading_defs(g)) == ['WHITE_BALANCE', 'SECTIONAL_COLOR_GRADING']
	g = ColorGrading{}
	g.global.hue = 0.5
	assert names(tonemapping_grading_defs(g)) == ['HUE_ROTATE', 'WHITE_BALANCE',
		'SECTIONAL_COLOR_GRADING']
}

fn close(a f32, b f32) bool {
	d := a - b
	return d < 1e-3 && d > -1e-3
}

fn test_color_grading_uniform() {
	g := ColorGrading{}
	f := g.uniform_floats()
	// A neutral white point gives (nearly) the identity balance.
	for c in 0 .. 3 {
		for r in 0 .. 3 {
			assert close(f[c * 4 + r], if c == r { 1 } else { 0 })
		}
	}
	assert f[12] == 1 && f[16] == 1 && f[20] == 1 && f[24] == 1 && f[28] == 0
	assert close(f[32], 0.2) && close(f[33], 0.7)
	assert f[34] == 0 && f[35] == 0 && f[36] == 1
	mut buf := []u8{len: 784}
	g.write_view_uniform(mut buf) or { panic(err) }
	assert buf[color_grading_offset + 36 * 4 + 3] == 0x3f // post_saturation 1.0
	mut short := []u8{len: 700}
	if _ := g.write_view_uniform(mut short) {
		assert false, 'a short buffer must fail'
	}
}

// Every def set the V side can ask for has a generated variant, in every
// dialect, with the LUT declared exactly for the LUT methods.
fn test_every_tonemapping_variant_exists() {
	all := gen.variants()
	table := shader.VariantTable.new(all)
	// The generated table holds the platform's dialects only.
	dialects := shader.all_dialects().filter(fn [all] (d shader.Dialect) bool {
		return all.any(it.dialect == d)
	})
	assert dialects.len > 0
	mut gradings := []ColorGrading{}
	gradings << ColorGrading{}
	mut g := ColorGrading{}
	g.shadows.lift = 0.1
	gradings << g
	g.global.temperature = 0.1
	gradings << g
	g.global.hue = 0.1
	gradings << g
	for method in [Tonemapping.none, .linear, .reinhard, .reinhard_luminance, .aces_fitted, .agx,
		.somewhat_boring_display_transform, .tony_mc_mapface, .blender_filmic, .khronos_pbr_neutral] {
		for deband in [false, true] {
			for gr in gradings {
				defs := tonemapping_pass_defs(method, deband, gr)
				for d in dialects {
					v := table.get('core_pipeline::tonemapping_frag', d, defs) or { panic(err) }
					assert v.views.any(it.slot == tonemapping_lut_view_slot) == method.uses_lut()
					assert v.uniform_blocks.any(it.slot == shader.ub_view_fragment && it.size >= color_grading_offset +
						color_grading_size)
				}
			}
		}
	}
}

// On sokol's dummy device the LUT textures are created; the pass itself
// needs a backend with shaders.
fn test_luts_on_dummy_device() {
	mut ctx := &RenderContext{}
	ctx.init_headless() or { panic(err) }
	luts := ctx.tonemapping_luts() or { panic(err) }
	assert luts.tony_mc_mapface.descriptor.dimension == .d3
	assert luts.tony_mc_mapface.descriptor.layers == 48
	assert luts.texture(.aces_fitted).descriptor.width == 32
	assert luts.texture(.blender_filmic).descriptor.width == 64
	again := ctx.tonemapping_luts() or { panic(err) }
	assert again.agx.image == luts.agx.image
}
