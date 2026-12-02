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

struct Reselects {
mut:
	rows []ecs.Entity
}

struct LogReselect {
mut:
	ev  ecs.On[ReselectListRow]
	log ecs.ResMut[Reselects]
}

fn (mut o LogReselect) run() ! {
	row := o.ev.event().row
	mut l := o.log.get_mut()
	l.rows << row
}

// list_app spawns a focusable list box with three rows, the second disabled.
fn list_app() (&app.App, ecs.Entity, ecs.Entity, []ecs.Entity) {
	mut a, win := widget_app(fn (mut a app.App) {
		a.add_plugins(ListBoxPlugin{})
		a.init_resource[Reselects]()
		a.add_observer(ecs.observer(ListboxUpdateSelection{}))
		a.add_observer(ecs.observer(LogReselect{}))
	})
	list := spawn_child(mut a, ListBox{}, win)
	mut w := a.world_mut()
	w.insert(list, input_focus.TabIndex{0}) or { panic(err) }
	mut rows := []ecs.Entity{}
	for _ in 0 .. 3 {
		rows << spawn_child(mut a, ListItem{}, list)
	}
	w.insert(rows[1], ui.InteractionDisabled{}) or { panic(err) }
	a.update()
	return a, win, list, rows
}

fn active_row(mut a app.App, list ecs.Entity) ?ecs.Entity {
	w := a.world_mut()
	return (w.get[ActiveDescendant](list) or { return none }).active
}

fn row_selected(mut a app.App, e ecs.Entity) bool {
	w := a.world_mut()
	return w.get[ui.Selected](e) != none
}

fn reselects(mut a app.App) []ecs.Entity {
	w := a.world_mut()
	return (w.get_resource[Reselects]() or { panic('none') }).rows
}

// Focusing the list box makes the first enabled row active; losing the focus
// clears it.
fn test_listbox_focus_sets_and_clears_active_row() {
	mut a, win, list, rows := list_app()
	assert active_row(mut a, list) == none
	set_focus(mut a, list)
	a.update()
	assert active_row(mut a, list)? == rows[0]
	set_focus(mut a, win)
	a.update()
	assert active_row(mut a, list) == none
}

// The arrow keys move the active row (wrapping), Enter selects it, and Enter
// on the selected row reselects it.
fn test_listbox_keys_move_and_select() {
	mut a, win, list, rows := list_app()
	set_focus(mut a, list)
	a.update()
	press_key(mut a, .arrow_down, win)
	assert active_row(mut a, list)? == rows[1], 'keys visit disabled rows too, as in Bevy'
	press_key(mut a, .enter, win)
	assert !row_selected(mut a, rows[1]), 'a disabled row is not selected'
	press_key(mut a, .arrow_down, win)
	press_key(mut a, .arrow_down, win)
	assert active_row(mut a, list)? == rows[0], 'wraps'
	press_key(mut a, .end, win)
	press_key(mut a, .space, win)
	assert row_selected(mut a, rows[2])
	press_key(mut a, .enter, win)
	assert reselects(mut a) == [rows[2]]
}

// A click on a row's child selects the row and makes it active; clicking the
// selected row reselects; `SetSelected` selects.
fn test_listbox_click_and_set_selected() {
	mut a, _, list, rows := list_app()
	label := spawn_child(mut a, ui.Pressed{}, rows[0])
	click_only(mut a, label)
	assert active_row(mut a, list)? == rows[0]
	assert row_selected(mut a, rows[0])
	click_only(mut a, rows[0])
	assert reselects(mut a) == [rows[0]]
	click_only(mut a, rows[1])
	assert active_row(mut a, list)? == rows[1], 'a click makes even a disabled row active'
	assert !row_selected(mut a, rows[1])
	mut w := a.world_mut()
	w.trigger(SetSelected{list, rows[2]})
	assert row_selected(mut a, rows[2])
	assert !row_selected(mut a, rows[0])
}
