module feathers

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.feathers.palette
import volery.pkg.feathers.tokens
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.ui
import volery.pkg.ui_widgets
import volery.pkg.window

// Toggle switch tests (Bevy's Feathers has none).

fn toggle_switch_app() &app.App {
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

fn toggle_switch_click(mut a app.App, target ecs.Entity) {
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

fn test_toggle_switch_spawns_with_slide() {
	mut a := toggle_switch_app()
	mut c := a.world_mut().commands()
	sw := toggle_switch(mut c).id()
	a.world_mut().flush_commands()
	a.update()
	w := a.world()
	assert w.get[FeathersToggleSwitch](sw) != none
	assert w.get[ui_widgets.Checkbox](sw) != none
	assert w.get[FocusIndicator](sw) != none
	assert w.get[ui.Node](sw)?.width == size_toggle_width
	kids := w.children(sw)
	assert kids.len == 1
	assert w.get[ToggleSwitchSlide](kids[0]) != none
	assert w.get[ui.Node](kids[0])?.left == ui.percent(0)
	assert w.get[ThemeBackgroundColor](sw)?.token == tokens.switch_bg
	assert w.get[ui.BackgroundColor](sw)?.color == palette.gray_3
	assert w.get[ui.BackgroundColor](kids[0])?.color == palette.light_gray_1
}

fn test_toggle_switch_click_moves_slide() {
	mut a := toggle_switch_app()
	mut c := a.world_mut().commands()
	sw := toggle_switch(mut c).observe(ecs.observer(ui_widgets.CheckboxSelfUpdate{})).id()
	a.world_mut().flush_commands()
	a.update()
	toggle_switch_click(mut a, sw)
	a.update()
	mut w := a.world_mut()
	slide := w.children(sw)[0]
	assert w.get[ui.Checked](sw) != none
	assert w.get[ui.Node](slide)?.left == ui.percent(50)
	assert w.get[ThemeBackgroundColor](sw)?.token == tokens.switch_bg_checked
	assert w.get[ThemeBorderColor](sw)?.token == tokens.switch_border_checked
	assert w.get[ui.BackgroundColor](sw)?.color == palette.accent
	toggle_switch_click(mut a, sw)
	a.update()
	w = a.world_mut()
	assert w.get[ui.Checked](sw) == none
	assert w.get[ui.Node](slide)?.left == ui.percent(0)
	assert w.get[ThemeBackgroundColor](sw)?.token == tokens.switch_bg
}

fn test_toggle_switch_hover_and_disabled() {
	mut a := toggle_switch_app()
	mut c := a.world_mut().commands()
	sw := toggle_switch(mut c).id()
	a.world_mut().flush_commands()
	a.update()
	mut w := a.world_mut()
	slide := w.children(sw)[0]
	w.insert(sw, picking.Hovered{true})!
	a.update()
	assert w.get[ThemeBackgroundColor](sw)?.token == tokens.switch_bg_hover
	assert w.get[ui.BackgroundColor](sw)?.color == palette.gray_3.lighter(0.05)
	w.insert(sw, ui.Checked{})!
	a.update()
	assert w.get[ThemeBackgroundColor](sw)?.token == tokens.switch_bg_checked_hover
	assert w.get[ThemeBackgroundColor](slide)?.token == tokens.switch_slide_bg_checked_hover
	w.insert(sw, ui.InteractionDisabled{})!
	a.update()
	assert w.get[ThemeBackgroundColor](sw)?.token == tokens.switch_bg_checked_disabled
	assert w.get[ThemeBorderColor](sw)?.token == tokens.switch_border_checked_disabled
	assert w.get[ThemeBackgroundColor](slide)?.token == tokens.switch_slide_bg_checked_disabled
	assert w.get[ui.BackgroundColor](slide)?.color == palette.light_gray_1.with_alpha(0.4)
	cur := w.get[picking.EntityCursor](sw)?
	assert cur.eq_cursor_icon(window.CursorIcon(window.SystemCursorIcon.not_allowed))
	w.remove[ui.InteractionDisabled](sw)!
	a.update()
	assert w.get[ThemeBackgroundColor](sw)?.token == tokens.switch_bg_checked_hover
}
