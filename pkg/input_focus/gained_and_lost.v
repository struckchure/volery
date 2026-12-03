module input_focus

import volery.pkg.ecs

// Focus gained and lost, ported from Bevy 0.20
// `bevy_input_focus/src/gained_and_lost.rs` and `autofocus.rs`.

// FocusCause is why an entity got the focus (Bevy's `FocusCause`).
pub enum FocusCause {
	navigated
	pressed
	auto
}

// FocusGained is sent to an entity that got the focus; it bubbles up `ChildOf`
// (Bevy's `FocusGained`).
@[volery.ecs.Propagate]
pub struct FocusGained {
pub:
	entity ecs.Entity
	cause  FocusCause
}

// FocusLost is sent to an entity that lost the focus; it bubbles up `ChildOf`
// (Bevy's `FocusLost`).
@[volery.ecs.Propagate]
pub struct FocusLost {
pub:
	entity ecs.Entity
}

// ProcessRecordedFocusChanges sends `FocusLost` and `FocusGained` for the
// frame's focus changes, in order, skipping changes back to the same entity
// (Bevy's `process_recorded_focus_changes`).
pub struct ProcessRecordedFocusChanges {
mut:
	focus    ecs.ResMut[InputFocus]
	commands ecs.Commands
}

fn (mut s ProcessRecordedFocusChanges) run() ! {
	// bypass: draining the record must not mark the focus changed.
	mut f := s.focus.bypass()
	mut previous := f.original_focus
	for change in f.recorded_changes {
		if opt_entity_eq(change.entity, previous) {
			continue
		}
		if old := previous {
			s.commands.trigger(FocusLost{old})
		}
		if e := change.entity {
			s.commands.trigger(FocusGained{e, change.cause})
		}
		previous = change.entity
	}
	f.recorded_changes.clear()
	f.original_focus = f.current_focus
}

fn opt_entity_eq(a ?ecs.Entity, b ?ecs.Entity) bool {
	if x := a {
		if y := b {
			return x == y
		}
		return false
	}
	return b == none
}

// AutoFocus focuses its entity when added (Bevy's `AutoFocus`).
pub struct AutoFocus {}

// on_add focuses the entity.
pub fn (a &AutoFocus) on_add(mut dw ecs.DeferredWorld, ctx ecs.HookContext) {
	if !dw.contains_resource[InputFocus]() {
		return
	}
	mut f := dw.resource_mut[InputFocus]()
	f.get_mut().set(ctx.entity, .auto)
}
