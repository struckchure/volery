module pbr

import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.shader
import volery.shaders.gen

fn (s ScreenSpaceAmbientOcclusion) counts_text() string {
	a, b := s.sample_counts()
	return '${a},${b}'
}

// Bevy's defaults, quality levels and required prepasses.
fn test_ssao_defaults_quality_and_required_prepasses() {
	s := ScreenSpaceAmbientOcclusion{}
	assert s.quality_level == .high
	assert s.radius == f32(0.5 * 1.457) && s.constant_object_thickness == f32(0.25)
	assert s.counts_text() == '3,3'
	assert ScreenSpaceAmbientOcclusion{
		quality_level: .low
	}.counts_text() == '1,2'
	assert ScreenSpaceAmbientOcclusion{
		quality_level: .medium
	}.counts_text() == '2,2'
	assert ScreenSpaceAmbientOcclusion{
		quality_level: .ultra
	}.counts_text() == '9,3'
	assert ScreenSpaceAmbientOcclusion{
		quality_level:          .custom
		slice_count:            5
		samples_per_slice_side: 2
	}.counts_text() == '5,2'
	mut world := ecs.World.new()
	view := world.spawn(ScreenSpaceAmbientOcclusion{})
	assert world.get[environment.DepthPrepass](view) != none
	assert world.get[environment.NormalPrepass](view) != none
}

// The three compute programs compile on every compute dialect, with both
// storage formats, and keep Bevy's slots: storage images for the depth
// MIPs, the noisy and denoised visibility and the depth differences.
fn test_ssao_compute_programs_compile() {
	t := gen.table()
	for d in [shader.Dialect.metal_macos, .glsl430, .hlsl5] {
		for r16 in [false, true] {
			mut defs := []shader.ShaderDefVal{}
			if r16 {
				defs << shader.def_bool('USE_R16FLOAT', true)
			}
			format := if r16 { 'r16f' } else { 'r32f' }
			pre := t.get('pbr::ssao::preprocess_depth', d, defs) or { panic('${d}: ${err}') }
			assert pre.workgroup_size == [8, 8, 1]
			assert pre.views.filter(it.kind == .storage_image).map('${it.slot}:${it.access_format}') == [
				'1:${format}',
				'2:${format}',
				'3:${format}',
				'4:${format}',
				'5:${format}',
			]
			mut ssao_defs := defs.clone()
			ssao_defs << shader.def_int('SLICE_COUNT', 3)
			ssao_defs << shader.def_int('SAMPLES_PER_SLICE_SIDE', 3)
			ssao := t.get('pbr::ssao::ssao', d, ssao_defs) or { panic('${d}: ${err}') }
			assert ssao.views.filter(it.kind == .storage_image).map('${it.slot}:${it.access_format}') == [
				'3:${format}',
				'4:r32ui',
			]
			assert ssao.views.any(it.slot == 0 && it.kind == .texture)
			assert ssao.views.any(it.slot == 1 && it.kind == .texture)
			assert ssao.uniform_blocks.any(it.slot == shader.ub_view)
			assert ssao.uniform_blocks.any(it.slot == 2 && it.size == 16)
			assert ssao.samplers.len == 2
			denoise := t.get('pbr::ssao::spatial_denoise', d, defs) or {
				panic('${d}: ${err}')
			}
			assert denoise.views.filter(it.kind == .storage_image).map('${it.slot}:${it.access_format}') == [
				'2:${format}',
			]
			assert denoise.views.any(it.slot == 1 && it.sample_type == .uint)
		}
	}
}

// The forward program with SSAO reads the visibility in view 6 (sampler 0).
fn test_ssao_standard_material_variant() {
	t := gen.table()
	for d in [shader.Dialect.metal_macos, .glsl430, .hlsl5] {
		defs := [shader.def_bool('VERTEX_POSITIONS', true), shader.def_bool('VERTEX_NORMALS', true),
			shader.def_bool('SCREEN_SPACE_AMBIENT_OCCLUSION', true)]
		v := t.get('pbr::render::standard_material', d, defs) or { panic('${d}: ${err}') }
		assert v.views.any(it.slot == ssao_view_slot && it.kind == .texture
			&& it.sample_type == .unfilterable_float)
		assert v.views.filter(it.kind == .texture && it.stage == .fragment).len == 12
	}
}
