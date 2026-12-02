module ui_widgets

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.ui

// The headless button, ported from Bevy 0.20 `bevy_ui_widgets/src/button.rs`.
// It keeps `ui.Pressed` while a pointer holds it and triggers `Activate` on a
// click (or on the press, with `ActivateOnPress`), or on Enter or Space while
// focused.

// Button marks a headless button (Bevy's `Button`).
pub struct Button {}

// ActivateOnPress makes a button activate when pressed rather than clicked
// (Bevy's `ActivateOnPress`).
pub struct ActivateOnPress {}

// ButtonPlugin adds the button observers (Bevy's `ButtonPlugin`).
pub struct ButtonPlugin {}

// build adds the observers.
pub fn (p ButtonPlugin) build(mut a app.App) {
	a.add_observer(ecs.observer(ButtonOnKeyEvent{}))
	a.add_observer(ecs.observer(ButtonOnPointerDown{}))
	a.add_observer(ecs.observer(ButtonOnPointerUp{}))
	a.add_observer(ecs.observer(ButtonOnPointerClick{}))
	a.add_observer(ecs.observer(ButtonOnPointerDragEnd{}))
	a.add_observer(ecs.observer(ButtonOnPointerCancel{}))
}

struct ButtonState {
	pressed  ecs.Has[ui.Pressed]
	disabled ecs.Has[ui.InteractionDisabled]
	on_press ecs.Has[ActivateOnPress]
	_        ecs.With[Button]
}

struct ButtonOnKeyEvent {
mut:
	ev       ecs.On[input_focus.FocusedInput[input.KeyboardInput]]
	q        ecs.Query[ButtonState]
	commands ecs.Commands
}

// run activates a focused, enabled button on Enter or Space (Bevy's
// `button_on_key_event`).
fn (mut o ButtonOnKeyEvent) run() ! {
	e := o.ev.entity()
	st := o.q.get(e) or { return }
	if st.disabled.value {
		return
	}
	k := o.ev.event().input
	if !k.repeat && k.state == .pressed && (k.key_code == .enter || k.key_code == .space) {
		o.ev.propagate(false)
		o.commands.trigger(Activate{e})
	}
}

struct ButtonOnPointerClick {
mut:
	ev       ecs.On[picking.PointerClick]
	q        ecs.Query[ButtonState]
	commands ecs.Commands
}

fn (mut o ButtonOnPointerClick) run() ! {
	e := o.ev.entity()
	st := o.q.get(e) or { return }
	o.ev.propagate(false)
	if st.pressed.value && !st.disabled.value && !st.on_press.value {
		o.commands.trigger(Activate{e})
	}
}

struct ButtonOnPointerDown {
mut:
	ev       ecs.On[picking.PointerPress]
	q        ecs.Query[ButtonState]
	commands ecs.Commands
}

fn (mut o ButtonOnPointerDown) run() ! {
	e := o.ev.entity()
	st := o.q.get(e) or { return }
	o.ev.propagate(false)
	if !st.disabled.value && !st.pressed.value {
		o.commands.entity(e).insert(ui.Pressed{})
		if st.on_press.value {
			o.commands.trigger(Activate{e})
		}
	}
}

// release_button removes `Pressed` from an enabled, pressed button.
fn release_button(mut q ecs.Query[ButtonState], mut commands ecs.Commands, e ecs.Entity) bool {
	st := q.get(e) or { return false }
	if !st.disabled.value && st.pressed.value {
		commands.entity(e).remove[ui.Pressed]()
	}
	return true
}

struct ButtonOnPointerUp {
mut:
	ev       ecs.On[picking.PointerRelease]
	q        ecs.Query[ButtonState]
	commands ecs.Commands
}

fn (mut o ButtonOnPointerUp) run() ! {
	if release_button(mut o.q, mut o.commands, o.ev.entity()) {
		o.ev.propagate(false)
	}
}

struct ButtonOnPointerDragEnd {
mut:
	ev       ecs.On[picking.PointerDragEnd]
	q        ecs.Query[ButtonState]
	commands ecs.Commands
}

fn (mut o ButtonOnPointerDragEnd) run() ! {
	if release_button(mut o.q, mut o.commands, o.ev.entity()) {
		o.ev.propagate(false)
	}
}

struct ButtonOnPointerCancel {
mut:
	ev       ecs.On[picking.PointerCancel]
	q        ecs.Query[ButtonState]
	commands ecs.Commands
}

fn (mut o ButtonOnPointerCancel) run() ! {
	if release_button(mut o.q, mut o.commands, o.ev.entity()) {
		o.ev.propagate(false)
	}
}
