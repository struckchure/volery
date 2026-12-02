module feathers

import math as fmath
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.feathers.palette
import volery.pkg.feathers.tokens
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_widgets
import volery.pkg.window

// Disclosure toggle tests (Bevy's Feathers has none).

fn disclosure_toggle_app() &app.App {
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

fn disclosure_toggle_click(mut a app.App, target ecs.Entity) {
	mut w := a.world_mut()
	w.trigger(picking.PointerPress{
		entity: target
	})
	w.trigger(picking.PointerClick{
		entity: target
	})
	w.trigger(picking.PointerRelease{
		entity: target
	})
	a.update()
}

fn test_disclosure_toggle_spawns_with_chevron() {
	mut a := disclosure_toggle_app()
	mut c := a.world_mut().commands()
	t := disclosure_toggle(mut c).id()
	a.world_mut().flush_commands()
	a.update()
	w := a.world()
	assert w.get[FeathersDisclosureToggle](t) != none
	assert w.get[ui_widgets.Checkbox](t) != none
	assert w.get[input_focus.TabIndex](t) != none
	assert w.get[ui.UiTransform](t)?.rotation == 0
	kids := w.children(t)
	assert kids.len == 1
	assert w.get[ThemedIcon](kids[0]) != none
	assert w.get[text.TextColor](kids[0])?.color == palette.white
}

fn test_disclosure_toggle_rotates_when_checked() {
	mut a := disclosure_toggle_app()
	mut c := a.world_mut().commands()
	t := disclosure_toggle(mut c).observe(ecs.observer(ui_widgets.CheckboxSelfUpdate{})).id()
	a.world_mut().flush_commands()
	a.update()
	disclosure_toggle_click(mut a, t)
	a.update()
	mut w := a.world_mut()
	assert w.get[ui.Checked](t) != none
	assert w.get[ui.UiTransform](t)?.rotation == f32(fmath.pi / 2)
	disclosure_toggle_click(mut a, t)
	a.update()
	w = a.world_mut()
	assert w.get[ui.Checked](t) == none
	assert w.get[ui.UiTransform](t)?.rotation == 0
}

fn test_disclosure_toggle_disabled_dims_icon() {
	mut a := disclosure_toggle_app()
	mut c := a.world_mut().commands()
	t := disclosure_toggle(mut c).id()
	a.world_mut().flush_commands()
	a.update()
	mut w := a.world_mut()
	w.insert(t, ui.InteractionDisabled{})!
	a.update()
	a.update()
	assert w.get[InheritableThemeTextColor](t)?.token == tokens.button_text_disabled
	icon_ent := w.children(t)[0]
	assert w.get[text.TextColor](icon_ent)?.color == palette.light_gray_1.with_alpha(0.4)
	w.remove[ui.InteractionDisabled](t)!
	a.update()
	assert w.get[InheritableThemeTextColor](t)?.token == tokens.button_text
}
