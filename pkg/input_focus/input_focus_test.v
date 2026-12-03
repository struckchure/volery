module input_focus

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.picking
import volery.pkg.window

// Ports of Bevy 0.20's `bevy_input_focus` tests (lib.rs, gained_and_lost.rs,
// tab_navigation.rs, pointer_focus.rs).

// test_tab_navigation is Bevy's `test_tab_navigation`.
fn test_tab_navigation() {
	mut w := ecs.World.new()
	g := w.spawn(tab_group(0))
	e1 := w.spawn(TabIndex{0})
	e2 := w.spawn(TabIndex{1})
	w.entity(g).add_children([e1, e2])
	nav := tab_navigation(w)
	assert nav.navigate(InputFocus.from_entity(e1), .next)! == e2
	assert nav.navigate(InputFocus.from_entity(e2), .previous)! == e1
	assert nav.navigate(InputFocus{}, .first)! == e1
	assert nav.navigate(InputFocus{}, .last)! == e2
}

// test_tab_navigation_between_groups_is_sorted_by_group is Bevy's test.
fn test_tab_navigation_between_groups_is_sorted_by_group() {
	mut w := ecs.World.new()
	g1 := w.spawn(tab_group(0))
	e1 := w.spawn(TabIndex{0})
	e2 := w.spawn(TabIndex{1})
	w.entity(g1).add_children([e1, e2])
	g2 := w.spawn(tab_group(1))
	e3 := w.spawn(TabIndex{0})
	e4 := w.spawn(TabIndex{1})
	w.entity(g2).add_children([e3, e4])
	nav := tab_navigation(w)
	assert nav.navigate(InputFocus.from_entity(e1), .next)! == e2
	assert nav.navigate(InputFocus.from_entity(e2), .previous)! == e1
	assert nav.navigate(InputFocus{}, .first)! == e1
	assert nav.navigate(InputFocus{}, .last)! == e4
	assert nav.navigate(InputFocus.from_entity(e2), .next)! == e3
	assert nav.navigate(InputFocus.from_entity(e3), .previous)! == e2
}

fn test_tab_navigation_modal_and_errors() {
	mut w := ecs.World.new()
	nav0 := tab_navigation(w)
	nav0.navigate(InputFocus{}, .next) or {
		assert err.msg() == 'No tab groups found'
	}
	g := w.spawn(tab_group(0))
	a := w.spawn(TabIndex{0})
	w.entity(g).add_child(a)
	modal := w.spawn(modal_tab_group())
	m1 := w.spawn(TabIndex{0})
	m2 := w.spawn(TabIndex{1})
	skipped := w.spawn(TabIndex{-1})
	w.entity(modal).add_children([m1, m2, skipped])
	nav := tab_navigation(w)
	// Inside the modal group navigation wraps within it.
	assert nav.navigate(InputFocus.from_entity(m2), .next)! == m1
	// Outside, modal groups are skipped.
	assert nav.navigate(InputFocus.from_entity(a), .next)! == a
	// Focus on an entity outside any group: an error that still names the target.
	loose := w.spawn(TabIndex{0})
	nav.navigate(InputFocus.from_entity(loose), .next) or {
		if err is TabNavigationError {
			assert err.kind == .no_tab_group_for_current_focus
			assert err.new_focus == a
		} else {
			assert false, 'wrong error'
		}
		return
	}
	assert false, 'expected an error'
}

struct FocusLog {
mut:
	items []string
}

struct LogGained {
mut:
	ev  ecs.On[FocusGained]
	log ecs.ResMut[FocusLog]
}

fn (mut o LogGained) run() ! {
	o.log.get_mut().items << 'gained ${o.ev.entity().index()}'
}

struct LogLost {
mut:
	ev  ecs.On[FocusLost]
	log ecs.ResMut[FocusLog]
}

fn (mut o LogLost) run() ! {
	o.log.get_mut().items << 'lost ${o.ev.entity().index()}'
}

fn focus_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(InputFocusPlugin{})
	a.init_resource[FocusLog]()
	a.add_observer(ecs.observer(LogGained{}))
	a.add_observer(ecs.observer(LogLost{}))
	a.update()
	return a
}

fn take_log(mut a app.App) []string {
	mut w := a.world_mut()
	mut l := w.resource_mut[FocusLog]()
	items := l.get().items.clone()
	l.get_mut().items.clear()
	return items
}

fn set_focus(mut a app.App, e ecs.Entity) {
	mut w := a.world_mut()
	mut f := w.resource_mut[InputFocus]()
	f.get_mut().set(e, .navigated)
}

fn clear_focus(mut a app.App) {
	mut w := a.world_mut()
	mut f := w.resource_mut[InputFocus]()
	f.get_mut().clear()
}

// Bevy's gained_and_lost tests: no_changes_no_events, gain_focus_from_none,
// lose_focus_to_none, switch_focus_between_entities,
// multiple_changes_in_single_frame, clear_when_already_none, double_clear.
fn test_focus_gained_and_lost() {
	mut a := focus_app()
	a.update()
	assert take_log(mut a).len == 0
	mut w := a.world_mut()
	e1 := w.spawn(TabIndex{0})
	e2 := w.spawn(TabIndex{0})
	e3 := w.spawn(TabIndex{0})
	set_focus(mut a, e1)
	a.update()
	assert take_log(mut a) == ['gained ${e1.index()}']
	set_focus(mut a, e2)
	a.update()
	assert take_log(mut a) == ['lost ${e1.index()}', 'gained ${e2.index()}']
	// Several changes in one frame: each step is sent, in order.
	set_focus(mut a, e3)
	set_focus(mut a, e1)
	a.update()
	assert take_log(mut a) == ['lost ${e2.index()}', 'gained ${e3.index()}', 'lost ${e3.index()}',
		'gained ${e1.index()}']
	clear_focus(mut a)
	a.update()
	assert take_log(mut a) == ['lost ${e1.index()}']
	clear_focus(mut a)
	clear_focus(mut a)
	a.update()
	assert take_log(mut a).len == 0
}

// Bevy's events_propagate_to_parent: focus events bubble up `ChildOf`.
fn test_focus_events_propagate_to_parent() {
	mut a := focus_app()
	mut w := a.world_mut()
	parent := w.spawn(TabIndex{0})
	child := w.spawn(TabIndex{0})
	w.entity(parent).add_child(child)
	set_focus(mut a, child)
	a.update()
	assert take_log(mut a) == ['gained ${child.index()}', 'gained ${parent.index()}']
}

// Bevy's from_entity_fires_gained_event.
fn test_from_entity_fires_gained_event() {
	mut a := focus_app()
	mut w := a.world_mut()
	e := w.spawn(TabIndex{0})
	w.insert_resource(InputFocus.from_entity(e))
	a.update()
	assert take_log(mut a) == ['gained ${e.index()}']
}

struct Gathered {
mut:
	text string
}

struct GatherKeys {
mut:
	ev ecs.On[FocusedInput[input.KeyboardInput]]
	q  ecs.Query[GatheredItem]
}

struct GatheredItem {
mut:
	g &Gathered
}

fn (mut o GatherKeys) run() ! {
	mut item := o.q.get_mut(o.ev.entity()) or { return }
	if t := o.ev.event().input.text {
		item.g.text += t
	}
}

fn key_a(win ecs.Entity) input.KeyboardInput {
	return input.KeyboardInput{
		key_code: .key_a
		state:    .pressed
		text:     'A'
		window:   win
	}
}

// Bevy's test_keyboard_events (shortened): input reaches the focused entity
// and bubbles to its ancestors; with no focus it goes to the window.
fn test_keyboard_events_reach_the_focused_entity() {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(InputFocusPlugin{})
	a.add_plugins(InputDispatchPlugin{})
	a.add_observer(ecs.observer(GatherKeys{}))
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	a.update()
	w = a.world_mut()
	assert is_focused(w, win), 'initial focus is the primary window'
	ea := w.spawn(Gathered{})
	w.insert(ea, AutoFocus{}) or { panic(err) }
	child_of_b := w.spawn(Gathered{})
	eb := w.spawn(Gathered{})
	w.entity(eb).add_child(child_of_b)
	assert is_focused(w, ea)
	assert !is_focus_visible(w, ea)
	w.write_message(key_a(win))
	a.update()
	w = a.world_mut()
	assert (w.get[Gathered](ea) or { panic('none') }).text == 'A'
	assert (w.get[Gathered](eb) or { panic('none') }).text == ''
	w.insert_resource(InputFocus.from_entity(child_of_b))
	assert is_focus_within(w, eb)
	w.write_message(key_a(win))
	a.update()
	w = a.world_mut()
	assert (w.get[Gathered](child_of_b) or { panic('none') }).text == 'A'
	assert (w.get[Gathered](eb) or { panic('none') }).text == 'A', 'bubbled to the parent'
	assert (w.get[Gathered](ea) or { panic('none') }).text == 'A'
	// Bevy's dispatch_clears_focus_when_focused_entity_despawned.
	w.despawn(child_of_b)
	w.write_message(key_a(win))
	a.update()
	w = a.world_mut()
	f := w.get_resource[InputFocus]() or { panic('none') }
	assert f.get() == none
}

fn acquire_app(with_tab_navigation bool) (&app.App, ecs.Entity) {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(InputFocusPlugin{})
	a.add_plugins(PointerFocusPlugin{})
	if with_tab_navigation {
		a.add_plugins(TabNavigationPlugin{})
	}
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	a.update()
	return a, win
}

// Bevy's acquire_focus tests (lib.rs, tab_navigation.rs and pointer_focus.rs).
fn test_acquire_focus() {
	for with_tab in [false, true] {
		mut a, win := acquire_app(with_tab)
		mut w := a.world_mut()
		previously := w.spawn(TabIndex{0})
		w.insert_resource(InputFocus.from_entity(previously))
		// Not focusable: it bubbles to the window, which clears the focus.
		plain := w.spawn(ecs.ChildOf{win})
		w.trigger(AcquireFocus{plain, win})
		a.update()
		w = a.world_mut()
		assert (w.get_resource[InputFocus]() or { panic('none') }).get() == none
		// A `TabIndex` target is focused.
		focusable := w.spawn(TabIndex{0})
		w.insert(focusable, ecs.ChildOf{win}) or { panic(err) }
		w.trigger(AcquireFocus{focusable, win})
		assert (w.get_resource[InputFocus]() or { panic('none') }).get()? == focusable
		// A child without `TabIndex` focuses its `TabIndex` parent.
		kid := w.spawn(ecs.ChildOf{focusable})
		w.insert_resource(InputFocus{})
		w.trigger(AcquireFocus{kid, win})
		assert (w.get_resource[InputFocus]() or { panic('none') }).get()? == focusable
	}
}

// A pointer press asks for focus and hides the focus ring (Bevy's
// `click_to_focus`).
fn test_click_to_focus() {
	mut a, win := acquire_app(false)
	mut w := a.world_mut()
	w.insert_resource(InputFocusVisible{true})
	e := w.spawn(TabIndex{0})
	w.insert(e, ecs.ChildOf{win}) or { panic(err) }
	w.trigger(picking.PointerPress{
		entity: e
	})
	assert (w.get_resource[InputFocus]() or { panic('none') }).get()? == e
	assert !(w.get_resource[InputFocusVisible]() or { panic('none') }).visible
}

// Tab through the full plugins: the window's observer moves the focus (and
// must not conflict with its commands, as an exclusive world access would).
fn test_tab_key_moves_the_focus() {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(InputFocusPlugin{})
	a.add_plugins(InputDispatchPlugin{})
	a.add_plugins(TabNavigationPlugin{})
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	g := w.spawn(tab_group(0))
	e1 := w.spawn(TabIndex{0})
	e2 := w.spawn(TabIndex{1})
	w.entity(g).add_children([e1, e2])
	a.update()
	tab := input.KeyboardInput{
		key_code: .tab
		state:    .pressed
		window:   win
	}
	for want in [e1, e2, e1] {
		w = a.world_mut()
		w.write_message(tab)
		a.update()
		w = a.world_mut()
		assert is_focused(w, want)
		assert (w.get_resource[InputFocusVisible]() or { panic('none') }).visible
	}
}
