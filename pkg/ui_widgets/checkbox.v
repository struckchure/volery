module ui_widgets

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.ui

// The headless checkbox, ported from Bevy 0.20 `bevy_ui_widgets/src/checkbox.rs`.
// `ui.Checked` is its state; a click, or Enter or Space while focused, triggers
// `ValueChange[bool]` with the proposed state. The app (or
// `CheckboxSelfUpdate`) applies it.

// Checkbox marks a headless checkbox (Bevy's `Checkbox`). It requires
// `ui.Checkable`; the accessibility node arrives with T9i.
pub struct Checkbox {}

// required returns the components a checkbox requires.
pub fn (c Checkbox) required() []ecs.Required {
	return [ecs.require(ui.Checkable{})]
}

// SetChecked sets a checkbox's state from other inputs, such as a gamepad
// (Bevy's `SetChecked`).
pub struct SetChecked {
pub:
	entity  ecs.Entity
	checked bool
}

// ToggleChecked toggles a checkbox's state (Bevy's `ToggleChecked`).
pub struct ToggleChecked {
pub:
	entity ecs.Entity
}

// CheckboxPlugin adds the checkbox observers (Bevy's `CheckboxPlugin`).
pub struct CheckboxPlugin {}

// build adds the observers.
pub fn (p CheckboxPlugin) build(mut a app.App) {
	a.add_observer(ecs.observer(CheckboxOnKeyInput{}))
	a.add_observer(ecs.observer(CheckboxOnPointerClick{}))
	a.add_observer(ecs.observer(CheckboxOnPointerDown{}))
	a.add_observer(ecs.observer(CheckboxOnPointerUp{}))
	a.add_observer(ecs.observer(CheckboxOnPointerDragEnd{}))
	a.add_observer(ecs.observer(CheckboxOnPointerCancel{}))
	a.add_observer(ecs.observer(CheckboxOnSetChecked{}))
	a.add_observer(ecs.observer(CheckboxOnToggleChecked{}))
}

struct CheckboxState {
	checked  ecs.Has[ui.Checked]
	disabled ecs.Has[ui.InteractionDisabled]
	pressed  ecs.Has[ui.Pressed]
	on_press ecs.Has[ActivateOnPress]
	_        ecs.With[Checkbox]
}

// is_activation_key reports Enter or Space pressed, not repeated.
fn is_activation_key(k input.KeyboardInput) bool {
	return k.state == .pressed && !k.repeat && (k.key_code == .enter || k.key_code == .space)
}

fn trigger_bool_change(mut commands ecs.Commands, e ecs.Entity, value bool) {
	commands.trigger(ValueChange[bool]{
		entity:   e
		value:    value
		is_final: true
	})
}

struct CheckboxOnKeyInput {
mut:
	ev       ecs.On[input_focus.FocusedInput[input.KeyboardInput]]
	q        ecs.Query[CheckboxState]
	commands ecs.Commands
}

// run toggles a focused, enabled checkbox on Enter or Space (Bevy's
// `checkbox_on_key_input`).
fn (mut o CheckboxOnKeyInput) run() ! {
	e := o.ev.entity()
	st := o.q.get(e) or { return }
	if st.disabled.value {
		return
	}
	if is_activation_key(o.ev.event().input) {
		o.ev.propagate(false)
		trigger_bool_change(mut o.commands, e, !st.checked.value)
	}
}

struct CheckboxOnPointerClick {
mut:
	ev       ecs.On[picking.PointerClick]
	q        ecs.Query[CheckboxState]
	commands ecs.Commands
}

fn (mut o CheckboxOnPointerClick) run() ! {
	e := o.ev.entity()
	st := o.q.get(e) or { return }
	if st.on_press.value {
		return
	}
	o.ev.propagate(false)
	if !st.disabled.value {
		trigger_bool_change(mut o.commands, e, !st.checked.value)
	}
}

struct CheckboxOnPointerDown {
mut:
	ev       ecs.On[picking.PointerPress]
	q        ecs.Query[CheckboxState]
	focus    ecs.ResMut[input_focus.InputFocus]        @[optional]
	visible  ecs.ResMut[input_focus.InputFocusVisible] @[optional]
	commands ecs.Commands
}

// run presses the checkbox, focuses it and hides the focus ring (Bevy's
// `checkbox_on_pointer_down`).
fn (mut o CheckboxOnPointerDown) run() ! {
	e := o.ev.entity()
	st := o.q.get(e) or { return }
	if mut f := o.focus.opt() {
		f.set(e, .pressed)
	}
	if mut v := o.visible.opt() {
		v.visible = false
	}
	o.ev.propagate(false)
	if !st.disabled.value && !st.pressed.value {
		o.commands.entity(e).insert(ui.Pressed{})
		if st.on_press.value {
			trigger_bool_change(mut o.commands, e, !st.checked.value)
		}
	}
}

// release_checkbox removes `Pressed` from an enabled, pressed checkbox.
fn release_checkbox(mut q ecs.Query[CheckboxState], mut commands ecs.Commands, e ecs.Entity) bool {
	st := q.get(e) or { return false }
	if !st.disabled.value && st.pressed.value {
		commands.entity(e).remove[ui.Pressed]()
	}
	return true
}

struct CheckboxOnPointerUp {
mut:
	ev       ecs.On[picking.PointerRelease]
	q        ecs.Query[CheckboxState]
	commands ecs.Commands
}

fn (mut o CheckboxOnPointerUp) run() ! {
	if release_checkbox(mut o.q, mut o.commands, o.ev.entity()) {
		o.ev.propagate(false)
	}
}

struct CheckboxOnPointerDragEnd {
mut:
	ev       ecs.On[picking.PointerDragEnd]
	q        ecs.Query[CheckboxState]
	commands ecs.Commands
}

fn (mut o CheckboxOnPointerDragEnd) run() ! {
	if release_checkbox(mut o.q, mut o.commands, o.ev.entity()) {
		o.ev.propagate(false)
	}
}

struct CheckboxOnPointerCancel {
mut:
	ev       ecs.On[picking.PointerCancel]
	q        ecs.Query[CheckboxState]
	commands ecs.Commands
}

fn (mut o CheckboxOnPointerCancel) run() ! {
	if release_checkbox(mut o.q, mut o.commands, o.ev.entity()) {
		o.ev.propagate(false)
	}
}

struct CheckboxOnSetChecked {
mut:
	ev       ecs.On[SetChecked]
	q        ecs.Query[CheckboxState]
	commands ecs.Commands
}

fn (mut o CheckboxOnSetChecked) run() ! {
	e := o.ev.entity()
	st := o.q.get(e) or { return }
	if st.disabled.value {
		return
	}
	will_be := o.ev.event().checked
	if will_be != st.checked.value {
		trigger_bool_change(mut o.commands, e, will_be)
	}
}

struct CheckboxOnToggleChecked {
mut:
	ev       ecs.On[ToggleChecked]
	q        ecs.Query[CheckboxState]
	commands ecs.Commands
}

fn (mut o CheckboxOnToggleChecked) run() ! {
	e := o.ev.entity()
	st := o.q.get(e) or { return }
	if st.disabled.value {
		return
	}
	trigger_bool_change(mut o.commands, e, !st.checked.value)
}

// CheckboxSelfUpdate applies a checkbox's `ValueChange[bool]` to its
// `ui.Checked` (Bevy's `checkbox_self_update` observer): add it globally or
// to one checkbox with `ecs.observer(CheckboxSelfUpdate{})`.
pub struct CheckboxSelfUpdate {
mut:
	ev       ecs.On[ValueChange[bool]]
	commands ecs.Commands
}

fn (mut o CheckboxSelfUpdate) run() ! {
	ev := o.ev.event()
	if ev.value {
		o.commands.entity(ev.entity).insert(ui.Checked{})
	} else {
		o.commands.entity(ev.entity).remove[ui.Checked]()
	}
}
