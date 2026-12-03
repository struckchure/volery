module feathers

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

// Radio button tests (Bevy's Feathers has none).

fn radio_app() &app.App {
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

fn radio_click(mut a app.App, target ecs.Entity) {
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

// radio_parts returns the radio button's outline and mark.
fn radio_parts(w &ecs.World, r ecs.Entity) (ecs.Entity, ecs.Entity) {
	outline := w.children(r)[0]
	return outline, w.children(outline)[0]
}

// radio_visibility reads an entity's `Visibility` (comparing a dereferenced
// enum option inline miscompiles).
fn radio_visibility(w &ecs.World, e ecs.Entity) camera.Visibility {
	v := w.get[camera.Visibility](e) or { return camera.Visibility.visible }
	return *v
}

fn test_radio_spawns_parts_and_caption() {
	mut a := radio_app()
	mut c := a.world_mut().commands()
	r := radio(mut c, caption: text_caption('Option')).id()
	a.world_mut().flush_commands()
	a.update()
	w := a.world()
	assert w.get[FeathersRadio](r) != none
	assert w.get[ui_widgets.RadioButton](r) != none
	assert w.get[input_focus.TabIndex](r) != none
	kids := w.children(r)
	assert kids.len == 2
	outline, mark := radio_parts(w, r)
	assert w.get[RadioOutline](outline) != none
	assert w.get[FocusIndicator](outline) != none
	assert w.get[ui.Node](outline)?.width == size_radio_size
	assert w.get[RadioMark](mark) != none
	assert w.get[ui.LayoutConfig](mark)?.use_rounding == false
	assert w.get[ui.Text](kids[1])?.text == 'Option'
	assert w.get[text.TextColor](kids[1])?.color == palette.light_gray_1
	// Unchecked: the mark is hidden.
	assert radio_visibility(w, mark) == camera.Visibility.hidden
	assert w.get[ThemeBorderColor](outline)?.token == tokens.radio_border
	assert w.get[ui.BorderColor](outline)?.left == palette.gray_3
	assert w.get[ui.BackgroundColor](mark)?.color == palette.accent
}

fn test_radio_group_selection_restyles() {
	mut a := radio_app()
	mut c := a.world_mut().commands()
	g := c.spawn(ui.Node{}).insert(ui_widgets.RadioGroup{}).observe(ecs.observer(ui_widgets.RadioSelfUpdate{})).id()
	r1 := radio(mut c, caption: text_caption('A')).insert(ecs.ChildOf{g}).id()
	r2 := radio(mut c, caption: text_caption('B')).insert(ecs.ChildOf{g}).id()
	a.world_mut().flush_commands()
	a.update()
	radio_click(mut a, r1)
	a.update()
	mut w := a.world_mut()
	assert w.get[ui.Checked](r1) != none
	assert w.get[ui.Checked](r2) == none
	o1, m1 := radio_parts(w, r1)
	o2, m2 := radio_parts(w, r2)
	assert radio_visibility(w, m1) == camera.Visibility.inherited
	assert radio_visibility(w, m2) == camera.Visibility.hidden
	assert w.get[ThemeBorderColor](o1)?.token == tokens.radio_border_checked
	assert w.get[ThemeBackgroundColor](o1)?.token == tokens.radio_bg_checked
	assert w.get[ui.BorderColor](o1)?.top == palette.accent
	// Selecting the other button unchecks the first (the removal path).
	radio_click(mut a, r2)
	a.update()
	w = a.world_mut()
	assert w.get[ui.Checked](r1) == none
	assert w.get[ui.Checked](r2) != none
	assert radio_visibility(w, m1) == camera.Visibility.hidden
	assert radio_visibility(w, m2) == camera.Visibility.inherited
	assert w.get[ThemeBorderColor](o1)?.token == tokens.radio_border
	assert w.get[ThemeBorderColor](o2)?.token == tokens.radio_border_checked
}

fn test_radio_hover_and_disabled() {
	mut a := radio_app()
	mut c := a.world_mut().commands()
	r := radio(mut c, caption: text_caption('R')).id()
	a.world_mut().flush_commands()
	a.update()
	mut w := a.world_mut()
	outline, mark := radio_parts(w, r)
	w.insert(r, picking.Hovered{true})!
	a.update()
	assert w.get[ThemeBorderColor](outline)?.token == tokens.radio_border_hover
	assert w.get[ThemeBackgroundColor](mark)?.token == tokens.radio_mark_hover
	assert w.get[ui.BackgroundColor](mark)?.color == palette.accent.lighter(0.05)
	w.insert(r, ui.InteractionDisabled{})!
	a.update()
	assert w.get[ThemeBorderColor](outline)?.token == tokens.radio_border_disabled
	assert w.get[ThemeBackgroundColor](mark)?.token == tokens.radio_mark_disabled
	assert w.get[InheritableThemeTextColor](r)?.token == tokens.radio_text_disabled
	cur := w.get[picking.EntityCursor](r)?
	assert cur.eq_cursor_icon(window.CursorIcon(window.SystemCursorIcon.not_allowed))
	w.remove[ui.InteractionDisabled](r)!
	a.update()
	assert w.get[ThemeBorderColor](outline)?.token == tokens.radio_border_hover
	assert w.get[InheritableThemeTextColor](r)?.token == tokens.radio_text
}
