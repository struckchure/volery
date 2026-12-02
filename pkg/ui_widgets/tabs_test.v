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

struct SelectionRequest {
	list ecs.Entity
	tab  ?ecs.Entity
}

struct SelectionRequests {
mut:
	items []SelectionRequest
}

struct RecordSelection {
mut:
	ev  ecs.On[ValueChange[?ecs.Entity]]
	log ecs.ResMut[SelectionRequests]
}

fn (mut o RecordSelection) run() ! {
	ev := o.ev.event()
	o.log.get_mut().items << SelectionRequest{ev.entity, ev.value}
}

fn tab_app() (&app.App, ecs.Entity) {
	return widget_app(fn (mut a app.App) {
		a.add_plugins(TabPlugin{})
		a.init_resource[SelectionRequests]()
		a.add_observer(ecs.observer(RecordSelection{}))
	})
}

fn requests(mut a app.App) []string {
	w := a.world_mut()
	r := w.get_resource[SelectionRequests]() or { panic('none') }
	return r.items.map('${it.list.index()}:${if t := it.tab { t.index().str() } else { 'none' }}')
}

fn req(list ecs.Entity, tab ecs.Entity) string {
	return '${list.index()}:${tab.index()}'
}

fn selected_tab(mut a app.App, list ecs.Entity) ?ecs.Entity {
	w := a.world_mut()
	return (w.get[SelectedTab](list) or { return none }).tab
}

fn tab_index(mut a app.App, e ecs.Entity) int {
	w := a.world_mut()
	return (w.get[input_focus.TabIndex](e) or { panic('none') }).index
}

fn has_selected(mut a app.App, e ecs.Entity) bool {
	w := a.world_mut()
	return w.get[ui.Selected](e) != none
}

fn click_button(mut a app.App, target ecs.Entity, button picking.PointerButton) {
	mut w := a.world_mut()
	w.trigger(picking.PointerClick{
		entity: target
		button: button
	})
	a.update()
}

fn set_selected(mut a app.App, list ecs.Entity, tab ecs.Entity) {
	mut w := a.world_mut()
	w.insert(list, SelectedTab{tab}) or { panic(err) }
}

fn disabled_tab(mut a app.App, list ecs.Entity) ecs.Entity {
	e := spawn_child(mut a, Tab{}, list)
	mut w := a.world_mut()
	w.insert(e, ui.InteractionDisabled{}) or { panic(err) }
	return e
}

fn test_clicking_enabled_tab_requests_selection_without_mutating_controlled_state() {
	mut a, win := tab_app()
	list := spawn_child(mut a, TabList{}, win)
	first := spawn_child(mut a, Tab{}, list)
	second := spawn_child(mut a, Tab{}, list)
	set_selected(mut a, list, first)
	a.update()
	click_only(mut a, second)
	assert requests(mut a) == [req(list, second)]
	assert selected_tab(mut a, list)? == first
}

fn test_self_update_observer_applies_selection_request() {
	mut a, win := tab_app()
	list := spawn_child(mut a, TabList{}, win)
	mut w := a.world_mut()
	w.observe(list, ecs.observer(TablistSelfUpdate{}))
	tab := spawn_child(mut a, Tab{}, list)
	a.update()
	click_only(mut a, tab)
	assert selected_tab(mut a, list)? == tab
}

fn test_valid_selection_derives_selected_state_and_roving_entry() {
	mut a, win := tab_app()
	list := spawn_child(mut a, TabList{}, win)
	first := spawn_child(mut a, Tab{}, list)
	second := spawn_child(mut a, Tab{}, list)
	set_selected(mut a, list, second)
	a.update()
	assert !has_selected(mut a, first)
	assert has_selected(mut a, second)
	assert tab_index(mut a, first) == -1
	assert tab_index(mut a, second) == 0
}

fn test_invalid_selection_clears_selected_state_and_uses_first_enabled_roving_entry() {
	mut a, win := tab_app()
	mut w := a.world_mut()
	stale := w.spawn(ui.Pressed{})
	list := spawn_child(mut a, TabList{}, win)
	set_selected(mut a, list, stale)
	disabled := disabled_tab(mut a, list)
	w.insert(disabled, ui.Selected{}) or { panic(err) }
	enabled := spawn_child(mut a, Tab{}, list)
	a.update()
	assert !has_selected(mut a, disabled)
	assert !has_selected(mut a, enabled)
	assert tab_index(mut a, disabled) == -1
	assert tab_index(mut a, enabled) == 0
}

fn test_horizontal_manual_arrow_navigation_wraps_and_skips_disabled_tabs() {
	mut a, win := tab_app()
	list := spawn_child(mut a, TabList{}, win)
	first := spawn_child(mut a, Tab{}, list)
	disabled_tab(mut a, list)
	last := spawn_child(mut a, Tab{}, list)
	set_selected(mut a, list, first)
	set_focus(mut a, first)
	a.update()
	press_key(mut a, .arrow_right, win)
	assert focused(mut a)? == last
	press_key(mut a, .arrow_right, win)
	assert focused(mut a)? == first
	press_key(mut a, .arrow_left, win)
	assert focused(mut a)? == last
	assert requests(mut a).len == 0, 'manual navigation must not request selection'
}

fn test_automatic_navigation_requests_selection_when_focus_moves() {
	mut a, win := tab_app()
	list := spawn_child(mut a, TabList{
		activation: .automatic
	}, win)
	first := spawn_child(mut a, Tab{}, list)
	second := spawn_child(mut a, Tab{}, list)
	set_selected(mut a, list, first)
	set_focus(mut a, first)
	a.update()
	press_key(mut a, .arrow_right, win)
	assert focused(mut a)? == second
	assert requests(mut a) == [req(list, second)]
	assert selected_tab(mut a, list)? == first, 'automatic activation remains a controlled selection request'
}

fn test_manual_tabs_request_selection_on_enter_and_space() {
	mut a, win := tab_app()
	list := spawn_child(mut a, TabList{}, win)
	tab := spawn_child(mut a, Tab{}, list)
	set_focus(mut a, tab)
	a.update()
	press_key(mut a, .enter, win)
	press_key(mut a, .space, win)
	assert requests(mut a) == [req(list, tab), req(list, tab)]
}

fn test_vertical_tabs_use_up_and_down_arrows_only() {
	mut a, win := tab_app()
	list := spawn_child(mut a, TabList{
		orientation: .vertical
	}, win)
	first := spawn_child(mut a, Tab{}, list)
	second := spawn_child(mut a, Tab{}, list)
	set_focus(mut a, first)
	a.update()
	press_key(mut a, .arrow_right, win)
	assert focused(mut a)? == first
	press_key(mut a, .arrow_down, win)
	assert focused(mut a)? == second
	press_key(mut a, .arrow_up, win)
	assert focused(mut a)? == first
}

fn test_home_and_end_focus_first_and_last_enabled_tabs() {
	mut a, win := tab_app()
	list := spawn_child(mut a, TabList{}, win)
	disabled_tab(mut a, list)
	first_enabled := spawn_child(mut a, Tab{}, list)
	last_enabled := spawn_child(mut a, Tab{}, list)
	disabled_tab(mut a, list)
	set_focus(mut a, first_enabled)
	a.update()
	press_key(mut a, .end, win)
	assert focused(mut a)? == last_enabled
	press_key(mut a, .home, win)
	assert focused(mut a)? == first_enabled
}

fn test_focused_tab_is_the_roving_entry_during_manual_navigation() {
	mut a, win := tab_app()
	list := spawn_child(mut a, TabList{}, win)
	selected := spawn_child(mut a, Tab{}, list)
	focused_tab := spawn_child(mut a, Tab{}, list)
	set_selected(mut a, list, selected)
	set_focus(mut a, focused_tab)
	a.update()
	assert tab_index(mut a, selected) == -1
	assert tab_index(mut a, focused_tab) == 0
	assert has_selected(mut a, selected)
	assert !has_selected(mut a, focused_tab)
}

// Bevy's tablist_and_tab_install_accessibility_semantics, less the
// accessibility roles (T9i).
fn test_tab_requires_selectable() {
	mut a, win := tab_app()
	list := spawn_child(mut a, TabList{}, win)
	tab := spawn_child(mut a, Tab{}, list)
	w := a.world_mut()
	assert w.get[ui.Selectable](tab) != none
	assert w.get[SelectedTab](list) != none
}

fn test_disabled_tab_does_not_request_selection() {
	mut a, win := tab_app()
	list := spawn_child(mut a, TabList{}, win)
	disabled := disabled_tab(mut a, list)
	a.update()
	click_only(mut a, disabled)
	assert requests(mut a).len == 0
}

fn test_secondary_click_does_not_change_selection() {
	mut a, win := tab_app()
	list := spawn_child(mut a, TabList{}, win)
	tab := spawn_child(mut a, Tab{}, list)
	a.update()
	click_button(mut a, tab, .secondary)
	click_button(mut a, tab, .middle)
	assert requests(mut a).len == 0
}

fn test_activating_the_selected_tab_does_not_reemit() {
	mut a, win := tab_app()
	list := spawn_child(mut a, TabList{}, win)
	mut w := a.world_mut()
	w.observe(list, ecs.observer(TablistSelfUpdate{}))
	tab := spawn_child(mut a, Tab{}, list)
	a.update()
	click_only(mut a, tab)
	click_only(mut a, tab)
	assert requests(mut a) == [req(list, tab)]
	assert selected_tab(mut a, list)? == tab
}

fn test_disabled_tablist_ignores_clicks_and_keys() {
	mut a, win := tab_app()
	list := spawn_child(mut a, TabList{}, win)
	mut w := a.world_mut()
	w.insert(list, ui.InteractionDisabled{}) or { panic(err) }
	first := spawn_child(mut a, Tab{}, list)
	second := spawn_child(mut a, Tab{}, list)
	set_focus(mut a, first)
	a.update()
	click_only(mut a, second)
	press_key(mut a, .arrow_right, win)
	press_key(mut a, .enter, win)
	assert requests(mut a).len == 0
	assert focused(mut a)? == first
}
