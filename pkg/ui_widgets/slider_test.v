module ui_widgets

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.math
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

fn slider_app() (&app.App, ecs.Entity) {
	return widget_app(fn (mut a app.App) {
		a.add_plugins(SliderPlugin{})
		a.add_observer(ecs.observer(SliderSelfUpdate{}))
	})
}

// spawn_focused_slider spawns a focused slider with value 50 in 0..100 and a
// step of 10 (Bevy's `spawn_focused_slider`).
fn spawn_focused_slider(mut a app.App, win ecs.Entity, disabled bool) ecs.Entity {
	mut w := a.world_mut()
	s := w.spawn(Slider{})
	w.insert(s, SliderValue{50}) or { panic(err) }
	w.insert(s, SliderRange.new(0, 100)) or { panic(err) }
	w.insert(s, SliderStep{10}) or { panic(err) }
	w.insert(s, input_focus.TabIndex{0}) or { panic(err) }
	w.insert(s, ecs.ChildOf{win}) or { panic(err) }
	if disabled {
		w.insert(s, ui.InteractionDisabled{}) or { panic(err) }
	}
	set_focus(mut a, s)
	a.update()
	return s
}

fn slider_value(mut a app.App, s ecs.Entity) f32 {
	w := a.world_mut()
	return (w.get[SliderValue](s) or { panic('no value') }).value
}

// Bevy's slider_captures_pointer_on_drag_start.
fn test_slider_captures_pointer_on_drag_start() {
	mut a, win := slider_app()
	s := spawn_focused_slider(mut a, win, false)
	mut w := a.world_mut()
	w.init_resource[picking.PointerCaptureMap]()
	w.trigger(picking.PointerDragStart{
		entity: s
	})
	m := w.get_resource[picking.PointerCaptureMap]() or { panic('none') }
	captured := m.get(picking.PointerId{}) or { panic('slider should capture the pointer on drag start') }
	assert captured.entity == s
}

// Bevy's arrow_keys_change_focused_slider_value.
fn test_arrow_keys_change_focused_slider_value() {
	mut a, win := slider_app()
	s := spawn_focused_slider(mut a, win, false)
	press_key(mut a, .arrow_right, win)
	assert slider_value(mut a, s) == 60, 'Right arrow adds one step'
	press_key(mut a, .arrow_left, win)
	press_key(mut a, .arrow_left, win)
	assert slider_value(mut a, s) == 40, 'Left arrow subtracts one step each press'
}

// Bevy's home_end_keys_jump_slider_to_extremes and
// arrow_keys_clamp_at_slider_bounds.
fn test_home_end_keys_and_clamping() {
	mut a, win := slider_app()
	s := spawn_focused_slider(mut a, win, false)
	press_key(mut a, .home, win)
	assert slider_value(mut a, s) == 0, 'Home jumps to range start'
	press_key(mut a, .end, win)
	assert slider_value(mut a, s) == 100, 'End jumps to range end'
	press_key(mut a, .arrow_right, win)
	assert slider_value(mut a, s) == 100, 'cannot exceed range end'
}

// Bevy's arrow_keys_do_nothing_without_focus and
// disabled_slider_ignores_arrow_keys.
fn test_unfocused_or_disabled_slider_ignores_keys() {
	mut a, win := slider_app()
	s := spawn_focused_slider(mut a, win, false)
	mut w := a.world_mut()
	mut f := w.resource_mut[input_focus.InputFocus]()
	f.get_mut().clear()
	press_key(mut a, .arrow_right, win)
	assert slider_value(mut a, s) == 50, 'an unfocused slider must not respond to arrow keys'
	d := spawn_focused_slider(mut a, win, true)
	press_key(mut a, .arrow_right, win)
	assert slider_value(mut a, d) == 50, 'a disabled slider must not respond to arrow keys'
}

// Bevy's test_slider_precision_rounding.
fn test_slider_precision_rounding() {
	p2 := SliderPrecision{2}
	assert p2.round(1.234567) == f32(1.23)
	assert p2.round(1.235) == f32(1.24)
	assert SliderPrecision{0}.round(1.4) == 1.0
	assert SliderPrecision{-1}.round(14.0) == 10.0
}

// Dragging moves the value by the drag over the track minus the thumb, and the
// drag end sends the final value; `SetSliderValue` clamps.
fn test_slider_drag_and_set_value() {
	mut a, win := slider_app()
	s := spawn_focused_slider(mut a, win, false)
	mut w := a.world_mut()
	w.insert(s, ui.ComputedNode{ size: math.vec2(110, 10) }) or { panic(err) }
	thumb := w.spawn(SliderThumb{})
	w.insert(thumb, ui.ComputedNode{ size: math.vec2(10, 10) }) or { panic(err) }
	w.insert(thumb, ecs.ChildOf{s}) or { panic(err) }
	w.insert(s, ui.UiGlobalTransform{}) or { panic(err) }
	w.insert(s, ui.ComputedUiRenderTargetInfo{}) or { panic(err) }
	w.trigger(picking.PointerDragStart{
		entity: s
	})
	w.trigger(picking.PointerDrag{
		entity:   s
		distance: math.vec2(25, 0)
	})
	assert slider_value(mut a, s) == 75
	w.trigger(picking.PointerDragEnd{
		entity:   s
		distance: math.vec2(80, 0)
	})
	assert slider_value(mut a, s) == 100, 'clamped to the range'
	assert !(w.get[SliderDragState](s) or { panic('none') }).dragging
	w.trigger(SetSliderValue{s, SliderValueChange{.absolute, 20}})
	assert slider_value(mut a, s) == 20
	w.trigger(SetSliderValue{s, SliderValueChange{.relative_step, -3}})
	assert slider_value(mut a, s) == 0
}
