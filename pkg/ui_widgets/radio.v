module ui_widgets

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.ui

// Headless radio buttons and groups, ported from Bevy 0.20
// `bevy_ui_widgets/src/radio.rs`. A button triggers `ValueChange[bool]` (true)
// when it becomes checked; its enclosing group triggers
// `ValueChange[ecs.Entity]` with the button. The group is focusable and moves
// the selection with the arrow keys, Home and End. `ui.Checked` is set by the
// app (or `RadioSelfUpdate`).

// RadioGroup groups radio buttons into one mutually exclusive, focusable unit
// (Bevy's `RadioGroup`).
pub struct RadioGroup {}

// RadioButton marks a headless radio button (Bevy's `RadioButton`). It
// requires `ui.Checkable`.
pub struct RadioButton {}

// required returns the components a radio button requires.
pub fn (r RadioButton) required() []ecs.Required {
	return [ecs.require(ui.Checkable{})]
}

// RadioGroupPlugin adds the radio observers (Bevy's `RadioGroupPlugin`).
pub struct RadioGroupPlugin {}

// build adds the observers.
pub fn (p RadioGroupPlugin) build(mut a app.App) {
	a.add_observer(ecs.observer(RadioGroupOnKeyInput{}))
	a.add_observer(ecs.observer(RadioButtonOnClick{}))
	a.add_observer(ecs.observer(RadioButtonOnKeyInput{}))
	a.add_observer(ecs.observer(RadioButtonOnPointerDown{}))
	a.add_observer(ecs.observer(RadioButtonOnPointerUp{}))
	a.add_observer(ecs.observer(RadioButtonOnPointerDragEnd{}))
	a.add_observer(ecs.observer(RadioButtonOnPointerCancel{}))
}

struct RadioGroupItem {
	entity ecs.Entity
	_      ecs.With[RadioGroup]
}

struct RadioState {
	entity   ecs.Entity
	checked  ecs.Has[ui.Checked]
	disabled ecs.Has[ui.InteractionDisabled]
	pressed  ecs.Has[ui.Pressed]
	on_press ecs.Has[ActivateOnPress]
	_        ecs.With[RadioButton]
}

struct ChildrenItem {
	children &ecs.Children
}

struct ParentItem {
	child_of &ecs.ChildOf
}

// descendants_of returns `e`'s descendants breadth first (Bevy's
// `iter_descendants`), through a `Children` query.
fn descendants_of(mut q ecs.Query[ChildrenItem], e ecs.Entity) []ecs.Entity {
	mut out := []ecs.Entity{}
	mut queue := []ecs.Entity{}
	if c := q.get(e) {
		queue << c.children.entities
	}
	for queue.len > 0 {
		cur := queue[0]
		queue.delete(0)
		out << cur
		if c := q.get(cur) {
			queue << c.children.entities
		}
	}
	return out
}

// ancestors_of returns `e`'s parent, grandparent and so on (Bevy's
// `iter_ancestors`), through a `ChildOf` query.
fn ancestors_of(mut q ecs.Query[ParentItem], e ecs.Entity) []ecs.Entity {
	mut out := []ecs.Entity{}
	mut cur := e
	for {
		p := q.get(cur) or { break }
		parent := p.child_of.parent
		if parent in out {
			break
		}
		out << parent
		cur = parent
	}
	return out
}

struct RadioGroupOnKeyInput {
mut:
	ev       ecs.On[input_focus.FocusedInput[input.KeyboardInput]]
	q_group  ecs.Query[RadioGroupItem]
	q_radio  ecs.Query[RadioState]
	q_kids   ecs.Query[ChildrenItem]
	commands ecs.Commands
}

// run moves the group's selection with the arrow keys, Home and End (Bevy's
// `radio_group_on_key_input`).
fn (mut o RadioGroupOnKeyInput) run() ! {
	group := o.ev.entity()
	if !o.q_group.contains(group) {
		return
	}
	k := o.ev.event().input
	if k.state != .pressed || k.repeat {
		return
	}
	if k.key_code !in [.arrow_up, .arrow_down, .arrow_left, .arrow_right, .home, .end] {
		return
	}
	o.ev.propagate(false)
	mut buttons := []ecs.Entity{}
	mut current := -1
	for child in descendants_of(mut o.q_kids, group) {
		st := o.q_radio.get(child) or { continue }
		if st.disabled.value {
			continue
		}
		if st.checked.value && current < 0 {
			current = buttons.len
		}
		buttons << child
	}
	if buttons.len == 0 {
		return
	}
	last := buttons.len - 1
	next := match k.key_code {
		.arrow_up, .arrow_left {
			if current <= 0 { last } else { current - 1 }
		}
		.arrow_down, .arrow_right {
			if current < 0 || current >= last { 0 } else { current + 1 }
		}
		.home {
			0
		}
		else {
			last
		}
	}
	if current == next {
		return
	}
	next_id := buttons[next]
	trigger_bool_change(mut o.commands, next_id, true)
	o.commands.trigger(ValueChange[ecs.Entity]{
		entity:   group
		value:    next_id
		is_final: true
	})
}

// trigger_radio_change triggers `ValueChange[bool]` on the button and
// `ValueChange[ecs.Entity]` on its enclosing group, if any (Bevy's
// `trigger_radio_button_and_radio_group_value_change`).
fn trigger_radio_change(mut commands ecs.Commands, mut q_group ecs.Query[RadioGroupItem], mut q_parents ecs.Query[ParentItem], button ecs.Entity) {
	trigger_bool_change(mut commands, button, true)
	for ancestor in ancestors_of(mut q_parents, button) {
		if q_group.contains(ancestor) {
			commands.trigger(ValueChange[ecs.Entity]{
				entity:   ancestor
				value:    button
				is_final: true
			})
			return
		}
	}
}

struct RadioButtonOnKeyInput {
mut:
	ev        ecs.On[input_focus.FocusedInput[input.KeyboardInput]]
	q_radio   ecs.Query[RadioState]
	q_group   ecs.Query[RadioGroupItem]
	q_parents ecs.Query[ParentItem]
	commands  ecs.Commands
}

// run checks a focused, standalone radio button on Enter or Space (Bevy's
// `radio_button_on_key_input`).
fn (mut o RadioButtonOnKeyInput) run() ! {
	e := o.ev.entity()
	st := o.q_radio.get(e) or { return }
	if !is_activation_key(o.ev.event().input) {
		return
	}
	o.ev.propagate(false)
	if st.disabled.value || st.checked.value {
		return
	}
	trigger_radio_change(mut o.commands, mut o.q_group, mut o.q_parents, e)
}

struct RadioButtonOnClick {
mut:
	ev        ecs.On[picking.PointerClick]
	q_radio   ecs.Query[RadioState]
	q_group   ecs.Query[RadioGroupItem]
	q_parents ecs.Query[ParentItem]
	commands  ecs.Commands
}

fn (mut o RadioButtonOnClick) run() ! {
	e := o.ev.entity()
	st := o.q_radio.get(e) or { return }
	if st.on_press.value {
		return
	}
	o.ev.propagate(false)
	if st.disabled.value || st.checked.value {
		return
	}
	trigger_radio_change(mut o.commands, mut o.q_group, mut o.q_parents, e)
}

struct RadioButtonOnPointerDown {
mut:
	ev        ecs.On[picking.PointerPress]
	q_radio   ecs.Query[RadioState]
	q_group   ecs.Query[RadioGroupItem]
	q_parents ecs.Query[ParentItem]
	commands  ecs.Commands
}

fn (mut o RadioButtonOnPointerDown) run() ! {
	e := o.ev.entity()
	st := o.q_radio.get(e) or { return }
	o.ev.propagate(false)
	if !st.disabled.value && !st.pressed.value {
		o.commands.entity(e).insert(ui.Pressed{})
		if st.on_press.value && !st.checked.value {
			trigger_radio_change(mut o.commands, mut o.q_group, mut o.q_parents, e)
		}
	}
}

// release_radio removes `Pressed` from an enabled, pressed radio button.
fn release_radio(mut q ecs.Query[RadioState], mut commands ecs.Commands, e ecs.Entity) bool {
	st := q.get(e) or { return false }
	if !st.disabled.value && st.pressed.value {
		commands.entity(e).remove[ui.Pressed]()
	}
	return true
}

struct RadioButtonOnPointerUp {
mut:
	ev       ecs.On[picking.PointerRelease]
	q        ecs.Query[RadioState]
	commands ecs.Commands
}

fn (mut o RadioButtonOnPointerUp) run() ! {
	if release_radio(mut o.q, mut o.commands, o.ev.entity()) {
		o.ev.propagate(false)
	}
}

struct RadioButtonOnPointerDragEnd {
mut:
	ev       ecs.On[picking.PointerDragEnd]
	q        ecs.Query[RadioState]
	commands ecs.Commands
}

fn (mut o RadioButtonOnPointerDragEnd) run() ! {
	if release_radio(mut o.q, mut o.commands, o.ev.entity()) {
		o.ev.propagate(false)
	}
}

struct RadioButtonOnPointerCancel {
mut:
	ev       ecs.On[picking.PointerCancel]
	q        ecs.Query[RadioState]
	commands ecs.Commands
}

fn (mut o RadioButtonOnPointerCancel) run() ! {
	if release_radio(mut o.q, mut o.commands, o.ev.entity()) {
		o.ev.propagate(false)
	}
}

struct RadioGroupChildren {
	children &ecs.Children
	_        ecs.With[RadioGroup]
}

struct RadioButtonItem {
	entity ecs.Entity
	_      ecs.With[RadioButton]
}

// RadioSelfUpdate applies a group's `ValueChange[ecs.Entity]` to its buttons'
// `ui.Checked` (Bevy's `radio_self_update` observer).
pub struct RadioSelfUpdate {
mut:
	ev       ecs.On[ValueChange[ecs.Entity]]
	q_group  ecs.Query[RadioGroupChildren]
	q_radio  ecs.Query[RadioButtonItem]
	commands ecs.Commands
}

fn (mut o RadioSelfUpdate) run() ! {
	ev := o.ev.event()
	g := o.q_group.get(ev.entity) or { return }
	for child in g.children.entities {
		if !o.q_radio.contains(child) {
			continue
		}
		if child == ev.value {
			o.commands.entity(child).insert(ui.Checked{})
		} else {
			o.commands.entity(child).remove[ui.Checked]()
		}
	}
}
