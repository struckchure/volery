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

struct MenuLog {
mut:
	close_all  int
	focus_root int
	activated  []ecs.Entity
}

struct CountMenuEvents {
mut:
	ev  ecs.On[MenuEvent]
	log ecs.ResMut[MenuLog]
}

// run counts each event once, at its original target (`MenuEvent` bubbles).
fn (mut o CountMenuEvents) run() ! {
	if o.ev.entity() != o.ev.original_entity() {
		return
	}
	match o.ev.event().action.kind {
		.close_all { o.log.get_mut().close_all++ }
		.focus_root { o.log.get_mut().focus_root++ }
		else {}
	}
}

struct LogActivate {
mut:
	ev  ecs.On[Activate]
	log ecs.ResMut[MenuLog]
}

fn (mut o LogActivate) run() ! {
	o.log.get_mut().activated << o.ev.entity()
}

fn menu_app() (&app.App, ecs.Entity) {
	return widget_app(fn (mut a app.App) {
		a.add_plugins(MenuPlugin{})
		a.init_resource[MenuLog]()
		a.add_observer(ecs.observer(CountMenuEvents{}))
		a.add_observer(ecs.observer(LogActivate{}))
	})
}

fn menu_log(mut a app.App) MenuLog {
	w := a.world_mut()
	return *(w.get_resource[MenuLog]() or { panic('none') })
}

fn menu_state(mut a app.App, popup ecs.Entity) MenuFocus {
	w := a.world_mut()
	return (w.get[MenuFocusState](popup) or { panic('none') }).state
}

// spawn_open_menu spawns an open popup with one focused item (Bevy's
// `spawn_open_menu`).
fn spawn_open_menu(mut a app.App, win ecs.Entity) (ecs.Entity, ecs.Entity) {
	mut w := a.world_mut()
	popup := w.spawn(MenuPopup{})
	w.insert(popup, MenuFocusState{
		state: .open
	}) or { panic(err) }
	w.insert(popup, ecs.ChildOf{win}) or { panic(err) }
	item := w.spawn(MenuItem{})
	w.insert(item, input_focus.TabIndex{0}) or { panic(err) }
	w.insert(item, ecs.ChildOf{popup}) or { panic(err) }
	set_focus(mut a, item)
	a.update()
	return popup, item
}

// Bevy's menu_stays_open_while_item_focused.
fn test_menu_stays_open_while_item_focused() {
	mut a, win := menu_app()
	popup, _ := spawn_open_menu(mut a, win)
	a.update()
	assert menu_state(mut a, popup) == .open, 'menu must remain open while one of its items holds focus'
	assert menu_log(mut a).close_all == 0
}

// Bevy's menu_closes_when_focus_leaves.
fn test_menu_closes_when_focus_leaves() {
	mut a, win := menu_app()
	popup, _ := spawn_open_menu(mut a, win)
	outside := spawn_child(mut a, input_focus.TabIndex{0}, win)
	set_focus(mut a, outside)
	a.update()
	assert menu_state(mut a, popup) == .closed, 'menu must close once focus leaves its subtree'
	assert menu_log(mut a).close_all == 1, 'closing must fire exactly one CloseAll'
	a.update()
	assert menu_log(mut a).close_all == 1
}

// Bevy's menu_closes_when_focus_cleared.
fn test_menu_closes_when_focus_cleared() {
	mut a, win := menu_app()
	popup, _ := spawn_open_menu(mut a, win)
	mut w := a.world_mut()
	mut f := w.resource_mut[input_focus.InputFocus]()
	f.get_mut().clear()
	a.update()
	assert menu_state(mut a, popup) == .closed
	assert menu_log(mut a).close_all == 1
}

// An opening popup focuses its last item; arrows, Home and End move between
// items; Enter activates and closes; a click activates a pressed item.
fn test_menu_opening_navigation_and_activation() {
	mut a, win := menu_app()
	mut w := a.world_mut()
	popup := w.spawn(MenuPopup{})
	w.insert(popup, ecs.ChildOf{win}) or { panic(err) }
	mut items := []ecs.Entity{}
	for _ in 0 .. 3 {
		item := spawn_child(mut a, MenuItem{}, popup)
		w.insert(item, input_focus.TabIndex{0}) or { panic(err) }
		items << item
	}
	w.insert(popup, menu_opening(.last)) or { panic(err) }
	a.update()
	assert menu_state(mut a, popup) == .open
	assert focused(mut a)? == items[2]
	// Keys on an item bubble to the popup, which navigates its modal group.
	press_key(mut a, .arrow_down, win)
	assert focused(mut a)? == items[0], 'wraps to the first item'
	press_key(mut a, .arrow_up, win)
	assert focused(mut a)? == items[2]
	press_key(mut a, .home, win)
	assert focused(mut a)? == items[0]
	press_key(mut a, .end, win)
	assert focused(mut a)? == items[2]
	press_key(mut a, .arrow_left, win)
	assert focused(mut a)? == items[2], 'a column ignores left and right'
	press_key(mut a, .enter, win)
	l := menu_log(mut a)
	assert l.activated == [items[2]]
	assert l.focus_root == 1
	click_entity(mut a, items[1])
	assert menu_log(mut a).activated == [items[2], items[1]]
	w = a.world_mut()
	assert w.get[ui.Pressed](items[1]) == none
}
