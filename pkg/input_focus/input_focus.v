module input_focus

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.window

// Input focus, ported from Bevy 0.20 `bevy_input_focus/src/lib.rs`: which
// entity receives keyboard (and mouse wheel) input, how input reaches it
// (`FocusedInput`, bubbling up to the window), and how an entity asks for focus
// (`AcquireFocus`). Tab and directional navigation and pointer focus are in
// their own files.

// FocusChange is one recorded focus change: an entity and its cause, or none
// for focus cleared.
pub struct FocusChange {
pub:
	entity ?ecs.Entity
	cause  FocusCause
}

// InputFocus is the focused entity (Bevy's `InputFocus` resource). Changes are
// recorded so `ProcessRecordedFocusChanges` can send `FocusLost` and
// `FocusGained` in order.
pub struct InputFocus {
mut:
	current_focus    ?ecs.Entity
	recorded_changes []FocusChange
	original_focus   ?ecs.Entity
}

// InputFocus.from_entity focuses `e` (Bevy's `InputFocus::from_entity`).
pub fn InputFocus.from_entity(e ecs.Entity) InputFocus {
	return InputFocus{
		current_focus:    e
		recorded_changes: [FocusChange{e, .navigated}]
	}
}

// set focuses `e` for `cause`.
pub fn (mut f InputFocus) set(e ecs.Entity, cause FocusCause) {
	f.current_focus = e
	f.recorded_changes << FocusChange{e, cause}
}

// get returns the focused entity.
pub fn (f &InputFocus) get() ?ecs.Entity {
	return f.current_focus
}

// clear removes the focus.
pub fn (mut f InputFocus) clear() {
	f.current_focus = none
	f.recorded_changes << FocusChange{
		entity: none
	}
}

// InputFocusVisible says whether the focus should be drawn, as after keyboard
// navigation (Bevy's `InputFocusVisible`).
pub struct InputFocusVisible {
pub mut:
	visible bool
}

// FocusedInput carries input message `M` to the focused entity, bubbling up
// `ChildOf` and then to the window (Bevy's `FocusedInput<M>`). Bevy's
// `focused_entity` is `entity` here: the ECS finds an event's target by that
// name.
pub struct FocusedInput[M] {
pub:
	entity ecs.Entity
	input  M
	window ecs.Entity
}

// event_traversal marks `FocusedInput` as routed by `traverse`; never called.
pub fn (_ FocusedInput[M]) event_traversal() {}

// traverse is Bevy's `WindowTraversal`.
pub fn (e &FocusedInput[M]) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return window_traverse(w, current, e.window)
}

// AcquireFocus asks for focus for `entity`; it bubbles until a focusable
// ancestor takes it, or reaches the window, which clears the focus (Bevy's
// `AcquireFocus`).
pub struct AcquireFocus {
pub:
	entity ecs.Entity
	window ecs.Entity
}

// event_traversal marks `AcquireFocus` as routed by `traverse`; never called.
pub fn (_ AcquireFocus) event_traversal() {}

// traverse is Bevy's `WindowTraversal`.
pub fn (e &AcquireFocus) traverse(w &ecs.World, current ecs.Entity) ?ecs.Entity {
	return window_traverse(w, current, e.window)
}

fn window_traverse(w &ecs.World, current ecs.Entity, win ecs.Entity) ?ecs.Entity {
	if parent := w.parent(current) {
		return parent
	}
	if w.get[window.Window](current) == none {
		return win
	}
	return none
}

// OnWindowAcquireFocusClear clears the focus when `AcquireFocus` reaches a
// window (Bevy's `on_window_acquire_focus_clear`): clicking empty space
// unfocuses.
pub struct OnWindowAcquireFocusClear {
mut:
	ev      ecs.On[AcquireFocus]
	windows ecs.Query[WindowItem]
	focus   ecs.ResMut[InputFocus]
}

struct WindowItem {
	entity ecs.Entity
	_      ecs.With[window.Window]
}

// AnyEntity matches every entity (Bevy's `&Entities` lookups).
struct AnyEntity {
	entity ecs.Entity
}

fn (mut o OnWindowAcquireFocusClear) run() ! {
	if _ := o.windows.get(o.ev.entity()) {
		o.ev.propagate(false)
		if o.focus.get().get() != none {
			o.focus.get_mut().clear()
		}
	}
}

// InputFocusSystems are the focus system sets (Bevy's `InputFocusSystems`).
pub enum InputFocusSystems {
	dispatch
	focus_change_events
}

// InputFocusPlugin adds focus state and focus events (Bevy's
// `InputFocusPlugin`).
pub struct InputFocusPlugin {}

// build adds the resources, the window observer and the change events.
pub fn (p InputFocusPlugin) build(mut a app.App) {
	a.add_systems(app.post_startup, ecs.system(SetInitialFocus{}))
	a.init_resource[InputFocus]()
	a.init_resource[InputFocusVisible]()
	a.add_observer(ecs.observer(OnWindowAcquireFocusClear{}))
	a.add_systems(app.post_update, ecs.system(ProcessRecordedFocusChanges{}).in_set(ecs.set(InputFocusSystems.focus_change_events)))
}

// InputDispatchPlugin sends keyboard and mouse wheel input to the focused
// entity as `FocusedInput` (Bevy's `InputDispatchPlugin`; Volery has no
// gamepads yet).
pub struct InputDispatchPlugin {}

// build adds the dispatch systems.
pub fn (p InputDispatchPlugin) build(mut a app.App) {
	a.add_systems(app.pre_update, ecs.chain([
		ecs.system(DispatchFocusedInput[input.KeyboardInput]{}),
		ecs.system(DispatchFocusedInput[input.MouseWheel]{}),
	]).in_set(ecs.set(InputFocusSystems.dispatch)).after(ecs.set(input.InputSystems{})))
}

// SetInitialFocus focuses the primary window when nothing is focused (Bevy's
// `set_initial_focus`).
pub struct SetInitialFocus {
mut:
	focus   ecs.ResMut[InputFocus]
	windows ecs.Query[PrimaryWindowItem]
}

struct PrimaryWindowItem {
	entity ecs.Entity
	_      ecs.With[window.PrimaryWindow]
}

fn (mut s SetInitialFocus) run() ! {
	win := s.windows.single() or { return }
	if s.focus.get().get() == none {
		s.focus.get_mut().set(win.entity, .navigated)
	}
}

// DispatchFocusedInput triggers `FocusedInput[M]` on the focused entity for
// each message `M`, or on the primary window when nothing (alive) is focused
// (Bevy's `dispatch_focused_input`).
pub struct DispatchFocusedInput[M] {
mut:
	reader   ecs.MessageReader[M]
	focus    ecs.ResMut[InputFocus]
	windows  ecs.Query[PrimaryWindowItem]
	alive    ecs.Query[AnyEntity]
	commands ecs.Commands
}

fn (mut s DispatchFocusedInput[M]) run() ! {
	messages := s.reader.read()
	win := s.windows.single() or { return }
	mut target := win.entity
	if f := s.focus.get().get() {
		if _ := s.alive.get(f) {
			target = f
		} else {
			s.focus.get_mut().clear()
		}
	}
	for m in messages {
		s.commands.trigger(FocusedInput[M]{
			entity: target
			input:  m
			window: win.entity
		})
	}
}

// is_focused reports whether `e` has the focus (Bevy's `IsFocused`).
pub fn is_focused(w &ecs.World, e ecs.Entity) bool {
	f := w.get_resource[InputFocus]() or { return false }
	return f.get() or { return false } == e
}

// is_focus_within reports whether `e` or one of its descendants has the focus.
pub fn is_focus_within(w &ecs.World, e ecs.Entity) bool {
	f := w.get_resource[InputFocus]() or { return false }
	mut cur := f.get() or { return false }
	for {
		if cur == e {
			return true
		}
		cur = w.parent(cur) or { return false }
	}
	return false
}

// is_focus_visible reports a focused `e` while the focus is drawn.
pub fn is_focus_visible(w &ecs.World, e ecs.Entity) bool {
	v := w.get_resource[InputFocusVisible]() or { return false }
	return v.visible && is_focused(w, e)
}

// is_focus_within_visible reports `is_focus_within` while the focus is drawn.
pub fn is_focus_within_visible(w &ecs.World, e ecs.Entity) bool {
	v := w.get_resource[InputFocusVisible]() or { return false }
	return v.visible && is_focus_within(w, e)
}
