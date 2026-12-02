module feathers

import volery.pkg.app
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.ui
import volery.pkg.ui_render.quads
import volery.pkg.ui_widgets
import volery.pkg.window

// Alpha pattern tests (Bevy's Feathers has none).

fn alpha_pattern_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(input_focus.InputFocusPlugin{})
	a.add_plugins(input_focus.InputDispatchPlugin{})
	a.add_plugins(ui_widgets.UiWidgetsPlugins{})
	a.add_plugins(FeathersCorePlugin{})
	a.insert_resource(UiTheme{create_dark_theme()})
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	a.update()
	return a
}

// The Feathers plugins register every Feathers UI material.
fn test_feathers_registers_ui_materials() {
	a := alpha_pattern_app()
	mats := a.world().resource[quads.UiMaterials]()
	m := mats.get(alpha_pattern_material) or { panic('alpha pattern not registered') }
	assert m.shader_module == 'feathers::alpha_pattern'
	assert m.defs.len == 0
	rb := mats.get('feathers::color_plane_rb') or { panic('color plane not registered') }
	assert rb.shader_module == 'feathers::color_plane'
	assert rb.defs == ['PLANE_RB']
	okhl := mats.get('feathers::color_plane_okhl') or { panic('color plane not registered') }
	assert okhl.defs == ['PLANE_OKHL']
	for plane in all_color_planes {
		assert mats.get(plane.material_key()) != none
	}
	wheel := mats.get(color_wheel_material) or { panic('color wheel not registered') }
	assert wheel.shader_module == 'feathers::color_wheel'
	assert mats.materials.len == 9
}

// `AlphaPattern` brings the alpha pattern material node (Bevy's
// `on_add_alpha_pattern` fills in the material).
fn test_alpha_pattern_requires_material_node() {
	mut a := alpha_pattern_app()
	mut w := a.world_mut()
	e := w.spawn(AlphaPattern{})
	m := w.get[quads.MaterialNode](e) or { panic('no material node') }
	assert m.material == alpha_pattern_material
	assert m.params == [f32(0), 0, 0, 0]!
	assert w.get[ui.Node](e) != none
}
