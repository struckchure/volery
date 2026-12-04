module pbr

import volery.shaders.gen
import volery.pkg.material
import volery.pkg.render
import volery.pkg.shader

// Deferred rendering (T11j): which items go to the G-buffer.
fn test_renders_deferred_routes_opaque_and_masked_items_on_deferred_cameras() {
	assert OpaqueRendererMethod.forward.is_deferred(true) == false
	assert OpaqueRendererMethod.deferred.is_deferred(false)
	assert OpaqueRendererMethod.auto.is_deferred(true)
	assert !OpaqueRendererMethod.auto.is_deferred(false)
	assert renders_deferred(true, .opaque, .deferred, false)
	assert renders_deferred(true, .alpha_mask, .auto, true)
	// A forward camera, transparent items and forward materials stay forward.
	assert !renders_deferred(false, .opaque, .deferred, true)
	assert !renders_deferred(true, material.RenderPhaseType.transparent, .deferred, true)
	assert !renders_deferred(true, .transmissive, .deferred, true)
	assert !renders_deferred(true, .opaque, .forward, true)
	assert !renders_deferred(true, .opaque, .auto, false)
	assert DefaultOpaqueRendererMethod{}.method == .forward
	assert StandardMaterial{}.opaque_render_method == .auto
}

// The lighting pass covers the view and writes the G-buffer pass's depth.
fn test_deferred_lighting_pipeline_writes_depth_into_the_view_target() {
	desc := deferred_lighting_pipeline(render.ViewTargetFormat{
		color:        .rgba16_float
		depth:        .depth32_float
		sample_count: 1
	}, false)
	depth := desc.depth_stencil?
	assert depth.depth_compare == .always && depth.depth_write_enabled
	assert depth.format == .depth32_float
	fragment := desc.fragment?
	assert fragment.targets.map(it.format) == [render.TextureFormat.rgba16_float]
	// Off screen (for SSR): no depth attachment, the depth write compiled out.
	off := deferred_lighting_pipeline(render.ViewTargetFormat{
		color: .rgba16_float
		depth: .depth32_float
	}, true)
	assert off.depth_stencil == none
	assert off.shader_defs.any(it.name == 'DEFERRED_LIGHTING_OFFSCREEN')
}

// The G-buffer output of StandardMaterial and the lighting program compile on
// every dialect, GL 4.1 included; the lighting pass reads depth, the
// G-buffer and the pass ids in views 3-5.
fn test_deferred_programs_compile_on_every_dialect() {
	t := gen.table()
	for d in [shader.Dialect.metal_macos, .glsl410, .glsl430, .hlsl5] {
		lighting := t.get('pbr::deferred::deferred_lighting', d, []) or { panic('${d}: ${err}') }
		for slot in [3, 4, 5] {
			assert lighting.views.any(it.slot == slot && it.stage == .fragment), 'view ${slot} on ${d}'
		}
		_ = t.get('pbr::render::standard_material', d, [
			shader.def_bool('VERTEX_POSITIONS', true),
			shader.def_bool('VERTEX_NORMALS', true),
			shader.def_bool('DEFERRED_PREPASS', true),
		]) or { panic('${d}: ${err}') }
	}
}
