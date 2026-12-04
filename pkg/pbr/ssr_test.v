module pbr

import volery.shaders.gen
import volery.pkg.environment
import volery.pkg.render
import volery.pkg.shader

// Screen-space reflections (T11m): Bevy's defaults and required prepasses.
fn test_ssr_defaults_and_required_prepasses() {
	s := ScreenSpaceReflections{}
	assert s.min_perceptual_roughness == SsrRange{0.08, 0.12}
	assert s.max_perceptual_roughness == SsrRange{0.55, 0.6}
	assert s.thickness == 0.25 && s.linear_steps == 10 && s.bisection_steps == 5
	assert s.use_secant && s.linear_march_exponent == 1
	assert s.edge_fadeout == SsrRange{}
	names := s.required().map(it.name)
	assert names.len == 2
	assert names.any(it.contains('DepthPrepass'))
	assert names.any(it.contains('DeferredPrepass'))
	_ = environment.DeferredPrepass{}
}

// The settings pack in the order of Bevy's `ScreenSpaceReflectionsUniform`,
// edge fade-out fully active before no longer active.
fn test_ssr_uniform_packing() {
	b := ScreenSpaceReflections{
		edge_fadeout: SsrRange{0.1, 0.2}
		use_secant:   false
	}.uniform_bytes()
	assert b.len == 48
	unsafe {
		f := &f32(&b[0])
		i := &i32(&b[0])
		assert f[0] == f32(0.08) && f[1] == f32(0.12)
		assert f[2] == f32(0.55) && f[3] == f32(0.6)
		assert f[4] == f32(0.2) && f[5] == f32(0.1)
		assert f[6] == f32(0.25) && i[7] == 10 && f[8] == 1 && i[9] == 5 && i[10] == 0
	}
}

// The SSR pass draws into the main pass and writes the G-buffer depth.
fn test_ssr_pipeline_writes_depth_into_the_view_target() {
	desc := ssr_pipeline(render.ViewTargetFormat{
		color: .rgba16_float
		depth: .depth32_float
	})
	depth := desc.depth_stencil?
	assert depth.depth_compare == .always && depth.depth_write_enabled
	assert desc.shader_module == 'pbr::ssr::ssr'
}

// The SSR program compiles on every dialect, GL 4.1 included, with the
// depth, G-buffer and pass ids in views 3-5, the lit image in view 20 with
// its sampler in slot 6, and the 48-byte settings in block 3.
fn test_ssr_program_compiles_on_every_dialect() {
	t := gen.table()
	for d in [shader.Dialect.metal_macos, .glsl410, .glsl430, .hlsl5] {
		v := t.get('pbr::ssr::ssr', d, []) or { panic('${d}: ${err}') }
		for slot in [3, 4, 5, ssr_color_view] {
			assert v.views.any(it.slot == slot && it.stage == .fragment), 'view ${slot} on ${d}'
		}
		assert v.samplers.any(it.slot == ssr_color_sampler), 'sampler on ${d}'
		assert v.uniform_blocks.any(it.slot == ssr_settings_block && it.size == 48), 'block on ${d}'
		_ = t.get('pbr::deferred::deferred_lighting', d, [
			shader.def_bool('DEFERRED_LIGHTING_OFFSCREEN', true),
		]) or { panic('${d}: ${err}') }
	}
}
