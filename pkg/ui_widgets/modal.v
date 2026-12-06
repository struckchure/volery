module ui_widgets

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.log
import volery.pkg.picking
import volery.pkg.time as vtime

// Headless modal dialogs, ported from Bevy 0.20 `bevy_ui_widgets/src/modal.rs`.
// A `ModalDialog` is a `Dialog` whose tab group is modal; shortly after it
// spawns it focuses its last focusable entity (unless the focus is already
// inside). Pressing the `ModalDialogBarrier` around it, or Escape while the
// focus is in the barrier, triggers `RequestClose`.

// ModalDialog marks a modal dialog (Bevy's `ModalDialog`). It requires
// `Dialog`.
pub struct ModalDialog {}

// required returns the components a modal dialog requires.
pub fn (m ModalDialog) required() []ecs.Required {
	return [ecs.require(Dialog{})]
}

// ModalDialogBarrier marks the backdrop behind a modal dialog (Bevy's
// `ModalDialogBarrier`).
pub struct ModalDialogBarrier {}

// ModalDialogPlugin adds the modal dialog observers (Bevy's
// `ModalDialogPlugin`).
pub struct ModalDialogPlugin {}

// build adds the observers.
pub fn (p ModalDialogPlugin) build(mut a app.App) {
	a.add_observer(ecs.observer(SetModalDialogTabGroupModal{}))
	a.add_observer(ecs.observer(ModalDialogBarrierOnSpawn{}))
	a.add_observer(ecs.observer(ModalDialogBarrierOnClick{}))
	a.add_observer(ecs.observer(ModalDialogBarrierOnKeypress{}))
}

struct TabGroupMut {
mut:
	group &input_focus.TabGroup
}

struct SetModalDialogTabGroupModal {
mut:
	ev      ecs.On[ecs.Add[ModalDialog]]
	q_group ecs.Query[TabGroupMut]
}

// run makes the dialog's tab group modal (Bevy's
// `set_modal_dialog_tab_group_modal`).
fn (mut o SetModalDialogTabGroupModal) run() ! {
	mut g := o.q_group.get_mut(o.ev.entity()) or { return }
	unsafe {
		*g.group = input_focus.TabGroup{
			order: g.group.order
			modal: true
		}
	}
}

struct BarrierItem {
	_ ecs.With[ModalDialogBarrier]
}

struct ModalItem {
	_ ecs.With[ModalDialog]
}

struct ModalDialogBarrierOnClick {
mut:
	ev        ecs.On[picking.PointerPress]
	q_barrier ecs.Query[BarrierItem]
	q_dialog  ecs.Query[ModalItem]
	commands  ecs.Commands
}

// run closes the dialog on a press on the barrier; a press on the dialog stops
// there (Bevy's `modal_dialog_barrier_on_click`).
fn (mut o ModalDialogBarrierOnClick) run() ! {
	e := o.ev.entity()
	if o.q_barrier.contains(e) {
		o.ev.propagate(false)
		o.commands.trigger(RequestClose{e})
	} else if o.q_dialog.contains(e) {
		o.ev.propagate(false)
	}
}

struct ModalDialogBarrierOnKeypress {
mut:
	ev        ecs.On[input_focus.FocusedInput[input.KeyboardInput]]
	q_barrier ecs.Query[BarrierItem]
	commands  ecs.Commands
}

// run closes the dialog on Escape (Bevy's
// `modal_dialog_barrier_on_keypress`).
fn (mut o ModalDialogBarrierOnKeypress) run() ! {
	e := o.ev.entity()
	if !o.q_barrier.contains(e) {
		return
	}
	k := o.ev.event().input
	if !k.repeat && k.key_code == .escape {
		o.ev.propagate(false)
		o.commands.trigger(RequestClose{e})
	}
}

struct ModalDialogBarrierOnSpawn {
mut:
	ev       ecs.On[ecs.Add[ModalDialog]]
	commands ecs.Commands
}

// run focuses the dialog 0.1 s (virtual time) after it spawns, so its children
// exist by then (Bevy's `modal_dialog_barrier_on_spawn`).
fn (mut o ModalDialogBarrierOnSpawn) run() ! {
	dialog := o.ev.entity()
	vtime.delayed_secs(mut o.commands, 0.1, fn [dialog] (mut dc ecs.Commands) {
		dc.queue_command(FocusModalCommand{dialog})
	})
}

struct FocusModalCommand {
	dialog ecs.Entity
}

fn (c FocusModalCommand) apply(mut w ecs.World) ! {
	focus_modal_dialog(mut w, c.dialog)
}

// focus_modal_dialog shows the focus if it is inside the dialog already;
// otherwise it focuses the dialog's last focusable entity.
pub fn focus_modal_dialog(mut w ecs.World, dialog ecs.Entity) {
	f := unsafe { &input_focus.InputFocus(w.get_resource[input_focus.InputFocus]() or { return }) }
	if fe := f.get() {
		if dialog in w.ancestors(fe) {
			mut v := w.resource_mut[input_focus.InputFocusVisible]()
			v.get_mut().visible = true
			return
		}
	}
	next := input_focus.tab_navigation(w).initialize(dialog, .last) or {
		log.target('volery_ui_widgets').warn('No focusable entities in modal dialog: ${dialog}, error: ${err.msg()}')
		return
	}
	mut focus := w.resource_mut[input_focus.InputFocus]()
	focus.get_mut().set(next, .navigated)
	mut v := w.resource_mut[input_focus.InputFocusVisible]()
	v.get_mut().visible = true
}
