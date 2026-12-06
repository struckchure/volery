// Module state is Bevy's `bevy_state`: finite states with transition
// schedules (`OnEnter`, `OnExit`, `OnTransition`), sub-states that exist
// only while a source state allows them, computed states derived from a
// source, run conditions and state-scoped despawning.
//
// A state is a V enum (any type with `==` and a zero value works):
//
//	enum GameState { menu playing }
//	a.add_plugins(state.InitState[GameState]{})
//	a.add_systems(state.on_enter(GameState.playing), ecs.system(Setup{}))
//	a.add_systems(app.update, ecs.system(Play{}).run_if(state.in_state(GameState.playing)))
//
// V cannot add methods to `App` from another module, so Bevy's
// `app.init_state::<S>()` is a plugin here (`InitState[S]`), and also a
// function (`state.init_state[S](mut a)`).
module state

import volery.pkg.app
import volery.pkg.ecs

// state_transition labels `StateTransition`, the schedule that applies
// state changes. It runs once before `PreStartup` and every frame after
// `PreUpdate`.
pub const state_transition = ecs.schedule_label('StateTransition')

// StateTransitionSystems are the chained sets of `StateTransition`
// (Bevy's enum of the same name).
pub enum StateTransitionSystems {
	dependent_transitions
	exit_schedules
	transition_schedules
	enter_schedules
}

// State holds the current value of state `S` (Bevy's `State<S>`).
pub struct State[S] {
pub:
	value S
}

// get returns the current state.
pub fn (s &State[S]) get() S {
	return s.value
}

// NextState queues a change of state `S` for the next `StateTransition`
// (Bevy's `NextState<S>`).
pub struct NextState[S] {
mut:
	pending ?S
}

// set queues a transition to `s`; setting the current state runs its exit
// and enter schedules again (Bevy's same-state transition).
pub fn (mut n NextState[S]) set(s S) {
	n.pending = s
}

// set_if_neq is `set`, except that it does nothing when `s` is already
// pending.
pub fn (mut n NextState[S]) set_if_neq(s S) {
	if p := n.pending {
		if p == s {
			return
		}
	}
	n.pending = s
}

// reset drops a queued transition.
pub fn (mut n NextState[S]) reset() {
	n.pending = none
}

// is_pending reports whether a transition is queued.
pub fn (n &NextState[S]) is_pending() bool {
	return n.pending != none
}

// StateTransitionEvent is written for every transition of `S` (Bevy's
// message of the same name).
pub struct StateTransitionEvent[S] {
pub:
	exited  ?S
	entered ?S
}

// PendingTransition is the transition of `S` being applied this frame.
struct PendingTransition[S] {
mut:
	active  bool
	exited  ?S
	entered ?S
}

fn label_of[S](kind string, s S) ecs.ScheduleLabel {
	return ecs.schedule_label('${kind}(${S.name}::${s})')
}

// on_enter labels the schedule that runs when `S` enters `s` (Bevy's
// `OnEnter`).
pub fn on_enter[S](s S) ecs.ScheduleLabel {
	return label_of('OnEnter', s)
}

// on_exit labels the schedule that runs when `S` leaves `s` (Bevy's
// `OnExit`).
pub fn on_exit[S](s S) ecs.ScheduleLabel {
	return label_of('OnExit', s)
}

// on_transition labels the schedule that runs on the transition from
// `exited` to `entered` (Bevy's `OnTransition`).
pub fn on_transition[S](exited S, entered S) ecs.ScheduleLabel {
	return ecs.schedule_label('OnTransition(${S.name}::${exited} -> ${S.name}::${entered})')
}

// StatesPlugin sets up `StateTransition` (Bevy's `StatesPlugin`, part of
// `DefaultPlugins`).
pub struct StatesPlugin {}

// build adds `StateTransition` to the main schedule order and its sets.
pub fn (p StatesPlugin) build(mut a app.App) {
	mut w := a.world_mut()
	mut order := w.resource_mut[app.MainScheduleOrder]()
	mut o := order.bypass()
	if state_transition !in o.labels {
		o.insert_after(app.pre_update, state_transition)
		o.insert_startup_before(app.pre_startup, state_transition)
	}
	a.configure_sets(state_transition, ecs.chain_sets([
		ecs.IntoSetConfigs(ecs.set(StateTransitionSystems.dependent_transitions)),
		ecs.set(StateTransitionSystems.exit_schedules),
		ecs.set(StateTransitionSystems.transition_schedules),
		ecs.set(StateTransitionSystems.enter_schedules),
	]))
}

fn ensure_states_plugin(mut a app.App) {
	if !a.is_plugin_added[StatesPlugin]() {
		a.add_plugins(StatesPlugin{})
	}
}

// InitState is `app.init_state::<S>()` (or `insert_state` with `initial`)
// as a plugin.
pub struct InitState[S] {
pub:
	initial S
}

// build registers state `S` starting at `initial`.
pub fn (p InitState[S]) build(mut a app.App) {
	insert_state[S](mut a, p.initial)
}

// init_state registers state `S` starting at its zero value.
pub fn init_state[S](mut a app.App) {
	insert_state[S](mut a, S{})
}

// insert_state registers state `S` starting at `initial`; calling it again
// replaces the initial value.
pub fn insert_state[S](mut a app.App, initial S) {
	ensure_states_plugin(mut a)
	mut w := a.world_mut()
	w.insert_resource(State[S]{initial})
	w.insert_resource(NextState[S]{})
	w.insert_resource(PendingTransition[S]{
		active:  true
		entered: initial
	})
	if w.contains_resource[StateRegistered[S]]() {
		return
	}
	w.insert_resource(StateRegistered[S]{})
	a.add_message[StateTransitionEvent[S]]()
	add_state_systems[S](mut a, ecs.system(ApplyState[S]{}))
}

struct StateRegistered[S] {}

fn add_state_systems[S](mut a app.App, apply ecs.SystemConfig) {
	a.add_systems(state_transition, apply.in_set(ecs.set(StateTransitionSystems.dependent_transitions)),
		ecs.system(ExitState[S]{}).in_set(ecs.set(StateTransitionSystems.exit_schedules)),
		ecs.system(TransitionState[S]{}).in_set(ecs.set(StateTransitionSystems.transition_schedules)),
		ecs.system(EnterState[S]{}).in_set(ecs.set(StateTransitionSystems.enter_schedules)))
}

// ApplyState applies `NextState[S]` (part of Bevy's dependent
// transitions).
struct ApplyState[S] {
mut:
	world ecs.WorldAccess
}

fn (mut s ApplyState[S]) run() ! {
	mut w := s.world.get_mut()
	mut next := w.resource_mut[NextState[S]]()
	mut n := next.bypass()
	target := n.pending or { return }
	n.pending = none
	old := w.resource[State[S]]().value
	w.insert_resource(State[S]{target})
	begin_transition[S](mut w, old, target)
}

fn begin_transition[S](mut w ecs.World, exited ?S, entered ?S) {
	w.insert_resource(PendingTransition[S]{
		active:  true
		exited:  exited
		entered: entered
	})
}

// ExitState runs `OnExit` for the exited state and despawns its
// `DespawnOnExit` entities.
struct ExitState[S] {
mut:
	world ecs.WorldAccess
}

fn (mut s ExitState[S]) run() ! {
	mut w := s.world.get_mut()
	if !w.contains_resource[PendingTransition[S]]() {
		return
	}
	t := *w.resource[PendingTransition[S]]()
	if !t.active {
		return
	}
	mut msgs := w.resource_mut[ecs.Messages[StateTransitionEvent[S]]]()
	mut m := msgs.bypass()
	m.write(StateTransitionEvent[S]{t.exited, t.entered})
	if exited := t.exited {
		w.try_run_schedule(on_exit(exited)) or {}
		despawn_scoped[S, DespawnOnExit[S]](mut w, exited)
	}
}

// TransitionState runs `OnTransition`.
struct TransitionState[S] {
mut:
	world ecs.WorldAccess
}

fn (mut s TransitionState[S]) run() ! {
	mut w := s.world.get_mut()
	if !w.contains_resource[PendingTransition[S]]() {
		return
	}
	t := *w.resource[PendingTransition[S]]()
	if !t.active {
		return
	}
	if exited := t.exited {
		if entered := t.entered {
			w.try_run_schedule(on_transition(exited, entered)) or {}
		}
	}
}

// EnterState runs `OnEnter` for the entered state, despawns its
// `DespawnOnEnter` entities and ends the transition.
struct EnterState[S] {
mut:
	world ecs.WorldAccess
}

fn (mut s EnterState[S]) run() ! {
	mut w := s.world.get_mut()
	if !w.contains_resource[PendingTransition[S]]() {
		return
	}
	t := *w.resource[PendingTransition[S]]()
	if !t.active {
		return
	}
	if entered := t.entered {
		despawn_scoped[S, DespawnOnEnter[S]](mut w, entered)
		w.try_run_schedule(on_enter(entered)) or {}
	}
	w.insert_resource(PendingTransition[S]{})
}

// DespawnOnExit despawns its entity when `S` leaves `state` (Bevy's
// `DespawnOnExit`).
pub struct DespawnOnExit[S] {
pub:
	state S
}

// scoped_state returns the state the component is scoped to.
pub fn (d DespawnOnExit[S]) scoped_state() S {
	return d.state
}

// DespawnOnEnter despawns its entity when `S` enters `state` (Bevy's
// `DespawnOnEnter`).
pub struct DespawnOnEnter[S] {
pub:
	state S
}

// scoped_state returns the state the component is scoped to.
pub fn (d DespawnOnEnter[S]) scoped_state() S {
	return d.state
}

fn despawn_scoped[S, D](mut w ecs.World, s S) {
	mut doomed := []ecs.Entity{}
	id := w.register_component[D]()
	for e in w.entities_with_id(id) {
		p := w.get_by_id(e, id) or { continue }
		d := unsafe { &D(p) }
		if d.scoped_state() == s {
			doomed << e
		}
	}
	for e in doomed {
		if w.contains(e) {
			w.despawn(e)
		}
	}
}

// set_state queues a transition of `S` to `s` (Bevy's
// `Commands::set_state` / `NextState::set` from outside systems).
pub fn set_state[S](mut w ecs.World, s S) {
	mut next := w.resource_mut[NextState[S]]()
	mut n := next.bypass()
	n.set(s)
}

// queue_set_state queues a state transition from a system (Bevy's
// `Commands::set_state`).
pub fn queue_set_state[S](mut c ecs.Commands, s S) {
	c.queue_command(SetStateCommand[S]{s})
}

struct SetStateCommand[S] {
	s S
}

fn (c SetStateCommand[S]) apply(mut w ecs.World) ! {
	set_state(mut w, c.s)
}
