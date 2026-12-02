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

struct CloseRequests {
mut:
	entities []ecs.Entity
}

struct LogClose {
mut:
	ev  ecs.On[RequestClose]
	log ecs.ResMut[CloseRequests]
}

fn (mut o LogClose) run() ! {
	if o.ev.entity() == o.ev.original_entity() {
		e := o.ev.entity()
		mut l := o.log.get_mut()
		l.entities << e
	}
}

fn dialog_app() (&app.App, ecs.Entity) {
	return widget_app(fn (mut a app.App) {
		a.add_plugins(DialogPlugin{})
		a.add_plugins(ModalDialogPlugin{})
		a.init_resource[CloseRequests]()
		a.add_observer(ecs.observer(LogClose{}))
	})
}

fn dialog_stack(mut a app.App) []ecs.Entity {
	w := a.world_mut()
	return (w.get_resource[DialogStack]() or { panic('none') }).entities
}

fn close_requests(mut a app.App) []ecs.Entity {
	w := a.world_mut()
	return (w.get_resource[CloseRequests]() or { panic('none') }).entities
}

fn global_z(mut a app.App, e ecs.Entity) int {
	w := a.world_mut()
	return (w.get[ui.GlobalZIndex](e) or { panic('none') }).z
}

// Non-modal dialogs stack in spawn order; a press inside one brings it to the
// front; the order becomes `GlobalZIndex`; despawning unstacks.
fn test_dialog_stack_and_z_order() {
	mut a, win := dialog_app()
	d1 := spawn_child(mut a, Dialog{}, win)
	d2 := spawn_child(mut a, Dialog{}, win)
	modal := spawn_child(mut a, ModalDialog{}, win)
	assert dialog_stack(mut a) == [d1, d2], 'modal dialogs are not stacked'
	inner := spawn_child(mut a, ui.Pressed{}, d1)
	mut w := a.world_mut()
	w.trigger(picking.PointerPress{
		entity: inner
	})
	assert dialog_stack(mut a) == [d2, d1]
	a.update()
	assert global_z(mut a, d2) == 50
	assert global_z(mut a, d1) == 51
	w.despawn(d2)
	assert dialog_stack(mut a) == [d1]
	assert w.get[ui.GlobalZIndex](modal) == none
}

// Dragging a handle moves its dialog's translation, keeping the pointer
// inside the window's margin.
fn test_dialog_drag_handle() {
	mut a, win := dialog_app()
	d := spawn_child(mut a, Dialog{}, win)
	mut w := a.world_mut()
	w.insert(d, ui.UiTransform{
		translation: ui.Val2{ui.px(10), ui.px(10)}
	}) or { panic(err) }
	handle := spawn_child(mut a, DialogDragHandle{}, d)
	w.trigger(picking.PointerDragStart{
		entity:  handle
		pointer: picking.Pointer{
			position: math.vec2(100, 100)
		}
	})
	w.trigger(picking.PointerDrag{
		entity:   handle
		distance: math.vec2(50, 20)
	})
	t := w.get[ui.UiTransform](d) or { panic('none') }
	assert t.translation == ui.Val2{ui.px(60), ui.px(30)}
	w.trigger(picking.PointerDrag{
		entity:   handle
		distance: math.vec2(-500, 0)
	})
	t2 := w.get[ui.UiTransform](d) or { panic('none') }
	assert t2.translation == ui.Val2{ui.px(10 + 16 - 100), ui.px(10)}
}

// A modal dialog's tab group is modal; pressing the barrier or Escape in it
// asks to close; a press on the dialog stops there.
fn test_modal_dialog_barrier_closes() {
	mut a, win := dialog_app()
	barrier := spawn_child(mut a, ModalDialogBarrier{}, win)
	modal := spawn_child(mut a, ModalDialog{}, barrier)
	mut w := a.world_mut()
	g := w.get[input_focus.TabGroup](modal) or { panic('none') }
	assert g.modal
	w.trigger(picking.PointerPress{
		entity: modal
	})
	assert close_requests(mut a).len == 0
	w.trigger(picking.PointerPress{
		entity: barrier
	})
	assert close_requests(mut a) == [barrier]
	set_focus(mut a, barrier)
	press_key(mut a, .escape, win)
	assert close_requests(mut a) == [barrier, barrier]
}

// The delayed focus goes to the dialog's last focusable entity and shows it.
fn test_focus_modal_dialog() {
	mut a, win := dialog_app()
	modal := spawn_child(mut a, ModalDialog{}, win)
	first := spawn_child(mut a, input_focus.TabIndex{0}, modal)
	last := spawn_child(mut a, input_focus.TabIndex{0}, modal)
	mut w := a.world_mut()
	focus_modal_dialog(mut w, modal)
	assert focused(mut a)? == last
	assert (w.get_resource[input_focus.InputFocusVisible]() or { panic('none') }).visible
	set_focus(mut a, first)
	focus_modal_dialog(mut w, modal)
	assert focused(mut a)? == first, 'a focus already inside is kept'
}
