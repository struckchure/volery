module ui_widgets

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.ui
import volery.pkg.window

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

fn checkbox_app() (&app.App, ecs.Entity) {
	return widget_app(fn (mut a app.App) {
		a.add_plugins(CheckboxPlugin{})
		a.add_observer(ecs.observer(CheckboxSelfUpdate{}))
	})
}

// Bevy's click_toggles_and_focuses_checkbox.
fn test_click_toggles_and_focuses_checkbox() {
	mut a, win := checkbox_app()
	mut w := a.world_mut()
	cb := w.spawn(Checkbox{})
	w.insert(cb, input_focus.TabIndex{0}) or { panic(err) }
	w.insert(cb, ecs.ChildOf{win}) or { panic(err) }
	a.update()
	assert !has_checked(mut a, cb)
	click_entity(mut a, cb)
	assert has_checked(mut a, cb), 'checkbox should toggle to checked on click'
	assert focused(mut a)? == cb, 'checkbox should receive focus on click'
	click_entity(mut a, cb)
	assert !has_checked(mut a, cb)
}

// Bevy's click_on_child_toggles_and_focuses_checkbox_root.
fn test_click_on_child_toggles_and_focuses_checkbox_root() {
	mut a, win := checkbox_app()
	mut w := a.world_mut()
	cb := w.spawn(Checkbox{})
	w.insert(cb, input_focus.TabIndex{0}) or { panic(err) }
	w.insert(cb, ecs.ChildOf{win}) or { panic(err) }
	outer := w.spawn(ecs.ChildOf{cb})
	inner := w.spawn(ecs.ChildOf{outer})
	a.update()
	click_entity(mut a, inner)
	assert has_checked(mut a, cb), 'clicking the inner node should toggle the checkbox root'
	assert focused(mut a)? == cb, 'clicking the inner node should focus the checkbox root'
}

// Bevy's space_key_toggles_focused_checkbox.
fn test_space_key_toggles_focused_checkbox() {
	mut a, win := checkbox_app()
	mut w := a.world_mut()
	cb := w.spawn(Checkbox{})
	w.insert(cb, input_focus.TabIndex{0}) or { panic(err) }
	w.insert(cb, ecs.ChildOf{win}) or { panic(err) }
	a.update()
	set_focus(mut a, cb)
	press_key(mut a, .space, win)
	assert has_checked(mut a, cb), 'Space should toggle the focused checkbox'
}

// Bevy's disabled_checkbox_does_not_toggle, plus `SetChecked` and
// `ToggleChecked`.
fn test_disabled_checkbox_and_set_toggle_events() {
	mut a, win := checkbox_app()
	mut w := a.world_mut()
	cb := w.spawn(Checkbox{})
	w.insert(cb, ui.InteractionDisabled{}) or { panic(err) }
	w.insert(cb, ecs.ChildOf{win}) or { panic(err) }
	a.update()
	click_entity(mut a, cb)
	assert !has_checked(mut a, cb), 'a disabled checkbox must not toggle'
	w = a.world_mut()
	assert w.get[ui.Checkable](cb) != none, 'Checkbox requires Checkable'
	w.remove[ui.InteractionDisabled](cb) or { panic(err) }
	w.trigger(SetChecked{cb, true})
	assert has_checked(mut a, cb)
	w.trigger(ToggleChecked{cb})
	assert !has_checked(mut a, cb)
}
