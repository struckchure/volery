module ui_widgets

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.ui
import volery.pkg.window

// The shared widget test helpers are copied into each test file: V compiles
// each test file on its own.

// widget_app builds a headless app with input focus and keyboard dispatch, as
// Bevy's widget tests do, then calls `setup` to add the widget; it returns the
// app and its primary window. Bevy's tests also add `TabNavigationPlugin`; it is
// left out because its window observer (`HandleTabNavigation`) fails param
// validation (B0002) when a key reaches the window.
fn widget_app(setup fn (mut a app.App)) (&app.App, ecs.Entity) {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(input_focus.InputFocusPlugin{})
	a.add_plugins(input_focus.InputDispatchPlugin{})
	setup(mut a)
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	a.update()
	return a, win
}

// click_entity triggers what a real click produces on `target` in picking's
// order (press, click, release), then updates.
fn click_entity(mut a app.App, target ecs.Entity) {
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

// press_key writes a key press for the window and updates.
fn press_key(mut a app.App, code input.KeyCode, win ecs.Entity) {
	mut w := a.world_mut()
	w.write_message(input.KeyboardInput{
		key_code: code
		state:    .pressed
		window:   win
	})
	a.update()
}

fn set_focus(mut a app.App, e ecs.Entity) {
	mut w := a.world_mut()
	mut f := w.resource_mut[input_focus.InputFocus]()
	f.get_mut().set(e, .navigated)
}

fn focused(mut a app.App) ?ecs.Entity {
	w := a.world_mut()
	f := w.get_resource[input_focus.InputFocus]() or { return none }
	return f.get()
}

fn has_checked(mut a app.App, e ecs.Entity) bool {
	w := a.world_mut()
	return w.get[ui.Checked](e) != none
}

// click_only triggers the click a real click ends with, then updates.
fn click_only(mut a app.App, target ecs.Entity) {
	mut w := a.world_mut()
	w.trigger(picking.PointerClick{
		entity: target
	})
	a.update()
}

fn spawn_child[K](mut a app.App, b K, parent ecs.Entity) ecs.Entity {
	mut w := a.world_mut()
	e := w.spawn(b)
	w.insert(e, ecs.ChildOf{parent}) or { panic(err) }
	return e
}

fn radio_app() (&app.App, ecs.Entity) {
	return widget_app(fn (mut a app.App) {
		a.add_plugins(RadioGroupPlugin{})
		a.add_observer(ecs.observer(RadioSelfUpdate{}))
	})
}

// Bevy's click_moves_radio_selection_within_group.
fn test_click_moves_radio_selection_within_group() {
	mut a, win := radio_app()
	group := spawn_child(mut a, RadioGroup{}, win)
	option_a := spawn_child(mut a, RadioButton{}, group)
	option_b := spawn_child(mut a, RadioButton{}, group)
	a.update()
	assert !has_checked(mut a, option_a)
	assert !has_checked(mut a, option_b)
	click_only(mut a, option_a)
	assert has_checked(mut a, option_a)
	assert !has_checked(mut a, option_b)
	click_only(mut a, option_b)
	assert !has_checked(mut a, option_a), 'selecting another option must uncheck the previous one'
	assert has_checked(mut a, option_b)
}

// Bevy's clicking_checked_radio_keeps_it_selected.
fn test_clicking_checked_radio_keeps_it_selected() {
	mut a, win := radio_app()
	group := spawn_child(mut a, RadioGroup{}, win)
	option := spawn_child(mut a, RadioButton{}, group)
	a.update()
	click_only(mut a, option)
	assert has_checked(mut a, option)
	click_only(mut a, option)
	assert has_checked(mut a, option), 'clicking an already-selected radio must not deselect it'
}

// Bevy's disabled_radio_button_does_not_select.
fn test_disabled_radio_button_does_not_select() {
	mut a, win := radio_app()
	group := spawn_child(mut a, RadioGroup{}, win)
	option := spawn_child(mut a, RadioButton{}, group)
	mut w := a.world_mut()
	w.insert(option, ui.InteractionDisabled{}) or { panic(err) }
	a.update()
	click_only(mut a, option)
	assert !has_checked(mut a, option), 'a disabled radio option must not become selected'
}

// The focused group moves its selection with the arrow keys, skipping
// disabled buttons and wrapping, and Home / End.
fn test_radio_group_arrow_keys() {
	mut a, win := radio_app()
	group := spawn_child(mut a, RadioGroup{}, win)
	first := spawn_child(mut a, RadioButton{}, group)
	off := spawn_child(mut a, RadioButton{}, group)
	last := spawn_child(mut a, RadioButton{}, group)
	mut w := a.world_mut()
	w.insert(off, ui.InteractionDisabled{}) or { panic(err) }
	a.update()
	set_focus(mut a, group)
	press_key(mut a, .arrow_down, win)
	assert has_checked(mut a, first), 'none checked: down selects the first'
	press_key(mut a, .arrow_down, win)
	assert has_checked(mut a, last), 'the disabled button is skipped'
	assert !has_checked(mut a, first)
	press_key(mut a, .arrow_right, win)
	assert has_checked(mut a, first), 'wraps to the first'
	press_key(mut a, .end, win)
	assert has_checked(mut a, last)
	press_key(mut a, .home, win)
	assert has_checked(mut a, first)
	assert !has_checked(mut a, off)
}
