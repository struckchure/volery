module state

import volery.pkg.app
import volery.pkg.ecs

// Sub-states and computed states (Bevy's `SubStates`, `ComputedStates`).
//
// A sub-state `T` of source `S` exists only while
// `fn (t T) should_exist(source S) bool` is true; it starts at its zero
// value and changes through `NextState[T]` like any state:
//
//	enum IsPaused { running paused }
//	fn (p IsPaused) should_exist(s AppState) bool { return s == .in_game }
//	state.add_sub_state[IsPaused, AppState](mut a)
//
// A computed state `C` is derived from `S` by
// `fn (c C) compute(source ?S) ?C` (none removes it) and follows its
// source's transitions.

// add_sub_state registers sub-state `T` of source `S`.
pub fn add_sub_state[T, S](mut a app.App) {
	ensure_states_plugin(mut a)
	mut w := a.world_mut()
	if w.contains_resource[StateRegistered[T]]() {
		return
	}
	w.insert_resource(StateRegistered[T]{})
	w.insert_resource(NextState[T]{})
	a.add_message[StateTransitionEvent[T]]()
	add_dependent_systems[T, S](mut a, ecs.system(ApplySubState[T, S]{}).after(ecs.system_set[ApplyState[S]]()))
}

// add_computed_state registers computed state `C` derived from `S`.
pub fn add_computed_state[C, S](mut a app.App) {
	ensure_states_plugin(mut a)
	mut w := a.world_mut()
	if w.contains_resource[StateRegistered[C]]() {
		return
	}
	w.insert_resource(StateRegistered[C]{})
	a.add_message[StateTransitionEvent[C]]()
	add_dependent_systems[C, S](mut a, ecs.system(ApplyComputedState[C, S]{}).after(ecs.system_set[ApplyState[S]]()))
}

// add_dependent_systems adds the systems of dependent state `T`, exiting
// it before its source `S` and entering it after (Bevy orders by
// dependency depth).
fn add_dependent_systems[T, S](mut a app.App, apply ecs.SystemConfig) {
	a.add_systems(state_transition, apply.in_set(ecs.set(StateTransitionSystems.dependent_transitions)),
		ecs.system(ExitState[T]{}).in_set(ecs.set(StateTransitionSystems.exit_schedules)).before(ecs.system_set[ExitState[S]]()),
		ecs.system(TransitionState[T]{}).in_set(ecs.set(StateTransitionSystems.transition_schedules)),
		ecs.system(EnterState[T]{}).in_set(ecs.set(StateTransitionSystems.enter_schedules)).after(ecs.system_set[EnterState[S]]()))
}

fn source_changed[S](w &ecs.World) bool {
	if !w.contains_resource[PendingTransition[S]]() {
		return false
	}
	return w.resource[PendingTransition[S]]().active
}

fn current[S](w &ecs.World) ?S {
	if !w.contains_resource[State[S]]() {
		return none
	}
	return w.resource[State[S]]().value
}

// ApplySubState creates, removes or changes sub-state `T`.
struct ApplySubState[T, S] {
mut:
	world ecs.WorldAccess
}

fn (mut s ApplySubState[T, S]) run() ! {
	mut w := s.world.get_mut()
	src := current[S](w)
	exists := if v := src { T{}.should_exist(v) } else { false }
	cur := current[T](w)
	if !exists {
		if c := cur {
			w.remove_resource[State[T]]()
			begin_transition[T](mut w, c, none)
		}
		mut next := w.resource_mut[NextState[T]]()
		next.bypass().reset()
		return
	}
	mut next := w.resource_mut[NextState[T]]()
	mut n := next.bypass()
	if c := cur {
		if target := n.pending {
			n.pending = none
			w.insert_resource(State[T]{target})
			begin_transition[T](mut w, c, target)
		}
		return
	}
	initial := n.pending or { T{} }
	n.pending = none
	w.insert_resource(State[T]{initial})
	begin_transition[T](mut w, none, initial)
}

// ApplyComputedState recomputes `C` when `S` changed.
struct ApplyComputedState[C, S] {
mut:
	world ecs.WorldAccess
	ran   bool
}

fn (mut s ApplyComputedState[C, S]) run() ! {
	mut w := s.world.get_mut()
	if s.ran && !source_changed[S](w) {
		return
	}
	s.ran = true
	// Passing `current[S](w)` straight into an option parameter gives the
	// callee none on the pinned V; a local keeps the value.
	src := current[S](w)
	next := C{}.compute(src)
	cur := current[C](w)
	if n := next {
		if c := cur {
			if c == n && !source_changed[S](w) {
				return
			}
			w.insert_resource(State[C]{n})
			begin_transition[C](mut w, c, n)
		} else {
			w.insert_resource(State[C]{n})
			begin_transition[C](mut w, none, n)
		}
	} else if c := cur {
		w.remove_resource[State[C]]()
		begin_transition[C](mut w, c, none)
	}
}

// Run conditions (Bevy's `bevy_state::condition`).

struct InStateCond[S] {
	value S
	st    ecs.Res[State[S]] @[optional]
}

fn (mut c InStateCond[S]) run() !bool {
	if v := c.st.opt() {
		return v.value == c.value
	}
	return false
}

// in_state is true while state `S` is `s`.
pub fn in_state[S](s S) ecs.Condition {
	return ecs.condition(InStateCond[S]{
		value: s
	})
}

struct StateExistsCond[S] {
	st ecs.Res[State[S]] @[optional]
}

fn (mut c StateExistsCond[S]) run() !bool {
	return c.st.opt() != none
}

// state_exists is true while state `S` exists.
pub fn state_exists[S]() ecs.Condition {
	return ecs.condition(StateExistsCond[S]{})
}

struct StateChangedCond[S] {
	st ecs.Res[State[S]] @[optional]
}

fn (mut c StateChangedCond[S]) run() !bool {
	if _ := c.st.opt() {
		return c.st.is_changed()
	}
	return false
}

// state_changed is true when state `S` changed since the condition last
// ran.
pub fn state_changed[S]() ecs.Condition {
	return ecs.condition(StateChangedCond[S]{})
}
