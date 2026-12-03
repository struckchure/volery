module ui_widgets

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input_focus
import volery.pkg.log
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.ui
import volery.pkg.window

// Headless floating dialogs, ported from Bevy 0.20
// `bevy_ui_widgets/src/dialog.rs`. Non-modal dialogs are stacked in
// `DialogStack`; a press brings a dialog to the front, and each frame the stack
// order becomes `ui.GlobalZIndex`. A `DialogDragHandle` descendant moves its
// dialog by its `ui.UiTransform` translation, kept on screen. `RequestClose`
// asks the app to close a dialog.

// Dialog marks a floating dialog (Bevy's `Dialog`). It requires a
// non-modal `TabGroup`.
pub struct Dialog {}

// required returns the components a dialog requires.
pub fn (d Dialog) required() []ecs.Required {
	return [ecs.require(input_focus.tab_group(0))]
}

// RequestClose asks whoever manages the dialog to close it; it bubbles up
// `ChildOf` (Bevy's `RequestClose`; its `source` is `entity` here).
@[ecs.Propagate]
pub struct RequestClose {
pub:
	entity ecs.Entity
}

const floating_z_base = 50
const floating_z_max = 89
const screen_edge_margin = f32(16)

// DialogDragHandle marks the part of a dialog that drags it (Bevy's
// `DialogDragHandle`). It requires `DialogDragState`.
pub struct DialogDragHandle {}

// required returns the components a handle requires.
pub fn (d DialogDragHandle) required() []ecs.Required {
	return [ecs.require(DialogDragState{})]
}

// DialogDragState is a handle's drag in progress (Bevy's `DialogDragState`).
pub struct DialogDragState {
mut:
	start_dialog_translation ui.Val2
	start_pointer_location   math.Vec2
}

// DialogStack is the non-modal dialogs, back to front (Bevy's `DialogStack`).
pub struct DialogStack {
pub mut:
	entities []ecs.Entity
}

fn (mut s DialogStack) push_top(e ecs.Entity) {
	s.remove(e)
	s.entities << e
}

fn (mut s DialogStack) remove(e ecs.Entity) {
	s.entities = s.entities.filter(it != e)
}

// DialogPlugin adds the dialog stack, observers and z-order system (Bevy's
// `DialogPlugin`).
pub struct DialogPlugin {}

// build adds them; `SyncDialogZ` runs in `Update` when the stack changed.
pub fn (p DialogPlugin) build(mut a app.App) {
	a.init_resource[DialogStack]()
	a.add_observer(ecs.observer(RegisterDialog{}))
	a.add_observer(ecs.observer(DeregisterDialog{}))
	a.add_observer(ecs.observer(DialogDragStart{}))
	a.add_observer(ecs.observer(DialogDrag{}))
	a.add_observer(ecs.observer(BringToFront{}))
	a.add_systems(app.update, ecs.system(SyncDialogZ{}).run_if(ecs.resource_changed[DialogStack]()))
}

struct NonModalDialog {
	_        ecs.With[Dialog]
	no_modal ecs.Without[ModalDialog]
}

struct RegisterDialog {
mut:
	ev       ecs.On[ecs.Add[Dialog]]
	q_dialog ecs.Query[NonModalDialog]
	stack    ecs.ResMut[DialogStack]
}

fn (mut o RegisterDialog) run() ! {
	e := o.ev.entity()
	if o.q_dialog.contains(e) {
		o.stack.get_mut().push_top(e)
	}
}

struct DeregisterDialog {
mut:
	ev       ecs.On[ecs.Remove[Dialog]]
	q_dialog ecs.Query[NonModalDialog]
	stack    ecs.ResMut[DialogStack]
}

fn (mut o DeregisterDialog) run() ! {
	e := o.ev.entity()
	if o.q_dialog.contains(e) {
		o.stack.get_mut().remove(e)
	}
}

// SyncDialogZ gives each stacked dialog a `ui.GlobalZIndex` by its place in
// the stack (Bevy's `sync_dialog_z`).
pub struct SyncDialogZ {
mut:
	stack    ecs.Res[DialogStack]
	commands ecs.Commands
}

fn (mut s SyncDialogZ) run() ! {
	for i, e in s.stack.get().entities {
		z := if floating_z_base + i < floating_z_max { floating_z_base + i } else { floating_z_max }
		s.commands.entity(e).insert(ui.GlobalZIndex{z})
	}
}

// enclosing_dialog returns `e` or its nearest ancestor that `q` contains.
fn enclosing_dialog(mut q ecs.Query[NonModalDialog], mut q_parents ecs.Query[ParentItem], e ecs.Entity, include_self bool) ?ecs.Entity {
	if include_self && q.contains(e) {
		return e
	}
	for ancestor in ancestors_of(mut q_parents, e) {
		if q.contains(ancestor) {
			return ancestor
		}
	}
	return none
}

struct BringToFront {
mut:
	ev        ecs.On[picking.PointerPress]
	q_dialog  ecs.Query[NonModalDialog]
	q_parents ecs.Query[ParentItem]
	stack     ecs.ResMut[DialogStack]
}

// run moves the pressed dialog to the top of the stack (Bevy's
// `bring_to_front`).
fn (mut o BringToFront) run() ! {
	d := enclosing_dialog(mut o.q_dialog, mut o.q_parents, o.ev.entity(), true) or { return }
	entities := o.stack.get().entities
	if entities.len > 0 && entities.last() == d {
		return
	}
	o.stack.get_mut().push_top(d)
}

struct AnyDialog {
	_ ecs.With[Dialog]
}

struct DialogTransform {
	transform &ui.UiTransform
}

struct DialogDragStateItem {
mut:
	state &DialogDragState
}

// dialog_of returns the nearest ancestor of `e` with `Dialog`.
fn dialog_of(mut q ecs.Query[AnyDialog], mut q_parents ecs.Query[ParentItem], e ecs.Entity) ?ecs.Entity {
	for ancestor in ancestors_of(mut q_parents, e) {
		if q.contains(ancestor) {
			return ancestor
		}
	}
	return none
}

struct DialogDragStart {
mut:
	ev          ecs.On[picking.PointerDragStart]
	q_dialog    ecs.Query[AnyDialog]
	q_parents   ecs.Query[ParentItem]
	q_transform ecs.Query[DialogTransform]
	q_state     ecs.Query[DialogDragStateItem]
	ui_scale    ecs.Res[ui.UiScale] @[optional]
}

// run records the dialog's translation and the pointer when a drag starts on
// a handle (Bevy's `dialog_drag_start`).
fn (mut o DialogDragStart) run() ! {
	ev := o.ev.event()
	if ev.button != .primary {
		return
	}
	handle := o.ev.entity()
	mut s := o.q_state.get_mut(handle) or { return }
	d := dialog_of(mut o.q_dialog, mut o.q_parents, handle) or { return }
	if t := o.q_transform.get(d) {
		s.state.start_dialog_translation = t.transform.translation
	} else {
		log.target('volery_ui_widgets').warn('Cannot get translation from dialog for dragging')
		s.state.start_dialog_translation = ui.Val2{}
	}
	s.state.start_pointer_location = ev.pointer.position.div_scalar(ui_scale_of(o.ui_scale))
}

struct HandleDragState {
	state &DialogDragState
	_     ecs.With[DialogDragHandle]
}

struct DialogTransformMut {
mut:
	transform &ui.UiTransform
}

struct PrimaryWindowSize {
	win &window.Window
	_   ecs.With[window.PrimaryWindow]
}

struct DialogDrag {
mut:
	ev          ecs.On[picking.PointerDrag]
	q_handle    ecs.Query[HandleDragState]
	q_dialog    ecs.Query[AnyDialog]
	q_parents   ecs.Query[ParentItem]
	q_transform ecs.Query[DialogTransformMut]
	ui_scale    ecs.Res[ui.UiScale] @[optional]
	q_window    ecs.Query[PrimaryWindowSize]
}

// val_try_add adds two lengths of the same unit (Bevy's `Val::try_add`).
fn val_try_add(a ui.Val, b ui.Val) ?ui.Val {
	if a.kind != b.kind || a.kind == .auto {
		return none
	}
	return ui.Val{a.kind, a.value + b.value}
}

// run moves the dialog by the drag, keeping the pointer 16 logical pixels
// inside the primary window (Bevy's `dialog_drag`).
fn (mut o DialogDrag) run() ! {
	ev := o.ev.event()
	if ev.button != .primary {
		return
	}
	handle := o.ev.entity()
	h := o.q_handle.get(handle) or { return }
	d := dialog_of(mut o.q_dialog, mut o.q_parents, handle) or { return }
	win := o.q_window.single() or { return }
	start := h.state.start_pointer_location
	margin := math.vec2(screen_edge_margin, screen_edge_margin)
	offset := ev.distance.div_scalar(ui_scale_of(o.ui_scale)).clamp(margin - start, win.win.size() -
		margin - start)
	mut t := o.q_transform.get_mut(d) or { return }
	base := h.state.start_dialog_translation
	x := val_try_add(base.x, ui.px(offset.x)) or { return }
	y := val_try_add(base.y, ui.px(offset.y)) or { return }
	t.transform.translation = ui.Val2{x, y}
}
