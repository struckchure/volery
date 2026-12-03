module ui_render

import volery.pkg.app
import volery.pkg.render
import volery.pkg.shader
import volery.pkg.ui
import volery.pkg.ui_render.quads

// UI material pipeline tests: the descriptor of a registered material (Bevy's
// `UiMaterialPipeline::specialize`) and the CPU-only plugin set-up.

fn test_ui_material_pipeline_uses_the_ui_layout_and_the_material_program() {
	format := render.ViewTargetFormat{
		sample_count: 4
	}
	base := ui_pipeline(format)
	d := ui_material_pipeline(quads.UiMaterial{
		key:           'feathers::color_plane_hs'
		shader_module: 'feathers::color_plane'
		defs:          ['PLANE_HS']
	}, format)
	assert d.label == 'ui_material feathers::color_plane_hs'
	assert d.shader_module == 'feathers::color_plane'
	assert d.shader_defs == [shader.def('PLANE_HS')]
	assert base.shader_module == 'ui_render::ui' && base.shader_defs.len == 0
	assert d.vertex.buffers.len == 1
	assert d.vertex.buffers[0].array_stride == base.vertex.buffers[0].array_stride
	assert d.vertex.buffers[0].attributes.len == 9
	assert d.multisample.count == 4
	frag := d.fragment or { panic('no fragment state') }
	blend := frag.targets[0].blend or { panic('no blend') }
	assert blend == render.BlendState.alpha_blending()
	// Different materials or defs are different cached pipelines.
	assert d.key() != base.key()
	assert d.key() != ui_material_pipeline(quads.UiMaterial{
		key:           'feathers::color_plane_hl'
		shader_module: 'feathers::color_plane'
		defs:          ['PLANE_HL']
	}, format).key()
}

fn test_ui_render_plugin_without_renderer_keeps_registered_materials() {
	mut a := app.App.new()
	a.add_plugins(quads.UiMaterialPlugin{
		key:           'feathers::alpha_pattern'
		shader_module: 'feathers::alpha_pattern'
	})
	a.add_plugins(ui.UiPlugin{})
	a.add_plugins(UiRenderPlugin{})
	a.update()
	w := a.world_mut()
	assert w.resource_ptr[quads.UiMaterials]().get('feathers::alpha_pattern') != none
}
