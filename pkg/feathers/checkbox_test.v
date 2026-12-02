module feathers

import math as fmath
import volery.pkg.app
import volery.pkg.camera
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

// Checkbox tests (Bevy's Feathers has none).

fn checkbox_app() &app.App {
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

fn checkbox_click(mut a app.App, target ecs.Entity) {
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

// checkbox_parts returns the checkbox's outline and mark.
fn checkbox_parts(w &ecs.World, cb ecs.Entity) (ecs.Entity, ecs.Entity) {
	outline := w.children(cb)[0]
	return outline, w.children(outline)[0]
}

// checkbox_visibility reads an entity's `Visibility` (comparing a
// dereferenced enum option inline miscompiles).
fn checkbox_visibility(w &ecs.World, e ecs.Entity) camera.Visibility {
	v := w.get[camera.Visibility](e) or { return camera.Visibility.visible }
	return *v
}

fn test_checkbox_spawns_parts_and_caption() {
	mut a := checkbox_app()
	mut c := a.world_mut().commands()
	cb := checkbox(mut c, caption: text_caption('Check me')).id()
	a.world_mut().flush_commands()
	a.update()
	w := a.world()
	assert w.get[FeathersCheckbox](cb) != none
	assert w.get[ui_widgets.Checkbox](cb) != none
	assert w.get[CheckboxFrame](cb) != none
	assert w.get[input_focus.TabIndex](cb) != none
	kids := w.children(cb)
	assert kids.len == 2
	outline, mark := checkbox_parts(w, cb)
	assert w.get[CheckboxOutline](outline) != none
	assert w.get[FocusIndicator](outline) != none
	assert w.get[ui.Node](outline)?.width == size_checkbox_size
	assert w.get[CheckboxMark](mark) != none
	assert w.get[ui.UiTransform](mark)?.rotation == f32(fmath.pi / 4)
	assert w.get[ui.Text](kids[1])?.text == 'Check me'
	// The caption inherits the checkbox's text colour and font.
	assert w.get[text.TextColor](kids[1])?.color == palette.light_gray_1
	assert w.get[text.TextFont](kids[1])?.font_size == size_medium_font
	// Unchecked: the mark is hidden and the outline has the plain tokens.
	assert checkbox_visibility(w, mark) == camera.Visibility.hidden
	assert w.get[ThemeBackgroundColor](outline)?.token == tokens.checkbox_bg
	assert w.get[ui.BackgroundColor](outline)?.color == palette.gray_3
}

fn test_checkbox_click_checks_and_restyles() {
	mut a := checkbox_app()
	mut c := a.world_mut().commands()
	cb := checkbox(mut c, caption: text_caption('C')).observe(ecs.observer(ui_widgets.CheckboxSelfUpdate{})).id()
	a.world_mut().flush_commands()
	a.update()
	checkbox_click(mut a, cb)
	a.update()
	mut w := a.world_mut()
	assert w.get[ui.Checked](cb) != none
	outline, mark := checkbox_parts(w, cb)
	assert checkbox_visibility(w, mark) == camera.Visibility.inherited
	assert w.get[ThemeBackgroundColor](outline)?.token == tokens.checkbox_bg_checked
	assert w.get[ThemeBorderColor](outline)?.token == tokens.checkbox_border_checked
	assert w.get[ui.BackgroundColor](outline)?.color == palette.accent
	assert w.get[ui.BorderColor](mark)?.left == palette.white
	// Clicking again unchecks it (the `Checked` removal path).
	checkbox_click(mut a, cb)
	a.update()
	w = a.world_mut()
	assert w.get[ui.Checked](cb) == none
	assert checkbox_visibility(w, mark) == camera.Visibility.hidden
	assert w.get[ThemeBackgroundColor](outline)?.token == tokens.checkbox_bg
	assert w.get[ThemeBorderColor](outline)?.token == tokens.checkbox_border
}

fn test_checkbox_hover_and_disabled() {
	mut a := checkbox_app()
	mut c := a.world_mut().commands()
	cb := checkbox(mut c, caption: text_caption('C')).id()
	a.world_mut().flush_commands()
	a.update()
	mut w := a.world_mut()
	outline, mark := checkbox_parts(w, cb)
	w.insert(cb, picking.Hovered{true})!
	a.update()
	assert w.get[ThemeBorderColor](outline)?.token == tokens.checkbox_border_hover
	assert w.get[ui.BorderColor](outline)?.top == palette.gray_3.lighter(0.05)
	w.insert(cb, ui.Checked{})!
	a.update()
	assert w.get[ThemeBackgroundColor](outline)?.token == tokens.checkbox_bg_checked_hover
	w.insert(cb, ui.InteractionDisabled{})!
	a.update()
	assert w.get[ThemeBackgroundColor](outline)?.token == tokens.checkbox_bg_checked_disabled
	assert w.get[ThemeBorderColor](outline)?.token == tokens.checkbox_border_checked_disabled
	assert w.get[ThemeBorderColor](mark)?.token == tokens.checkbox_mark_disabled
	assert w.get[InheritableThemeTextColor](cb)?.token == tokens.checkbox_text_disabled
	cur := w.get[picking.EntityCursor](cb)?
	assert cur.eq_cursor_icon(window.CursorIcon(window.SystemCursorIcon.not_allowed))
	// A disabled checkbox ignores clicks.
	checkbox_click(mut a, cb)
	assert w.get[ui.Checked](cb) != none
	w.remove[ui.InteractionDisabled](cb)!
	a.update()
	assert w.get[ThemeBackgroundColor](outline)?.token == tokens.checkbox_bg_checked_hover
	assert w.get[InheritableThemeTextColor](cb)?.token == tokens.checkbox_text
}
