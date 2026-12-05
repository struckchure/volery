module ecs

import volery.pkg.log as vlog

// Type-erased systems. `ecs.system(S{})` keeps a heap copy of the system
// struct and two closures over it, which are the only generic code per
// system type: `init` (classify fields, record access) and `run` (fetch
// params, call `run()`). Everything else (ticks, error handling, the
// executor) is shared code.

// BoxedSystem is a system ready for a schedule (Bevy's `BoxedSystem`).
@[heap]
pub struct BoxedSystem {
pub mut:
	meta        SystemMeta
	initialized bool
	type_idx    int // typeof[S]().idx, for `system_set[S]()`
mut:
	init_fn  fn (mut w World, mut meta SystemMeta) ! @[required]
	run_fn   fn (mut w World, meta &SystemMeta) !    @[required]
	apply_fn ?fn (mut w World)
pub mut:
	// input_fn sets the system's `In` field (one-shot `run_system_with`).
	input_fn ?fn (p voidptr)
	// trigger_fn gives an observer its trigger (its `On[E]` field).
	trigger_fn ?fn (p voidptr)
}

// name returns the system's name (its V type name).
pub fn (s &BoxedSystem) name() string {
	return s.meta.name
}

// SystemConfig is a system plus its scheduling options: the sets it is in
// and the sets it runs before and after (schedule.v).
pub struct SystemConfig {
pub mut:
	system      &BoxedSystem
	in_sets     []SystemSet
	before      []SystemSet
	after       []SystemSet
	before_weak []SystemSet
	after_weak  []SystemSet
	conditions  []Condition
}

// system turns a struct system into a `SystemConfig`. The struct's fields
// take the values given (defaults for the rest); params are initialised
// when the system is first run or added to a schedule.
pub fn system[S](s S) SystemConfig {
	mut state := &S{
		...s
	}
	return SystemConfig{
		system: &BoxedSystem{
			meta:       SystemMeta{
				name: S.name
			}
			type_idx:   typeof[S]().idx
			init_fn:    fn [mut state] (mut w World, mut meta SystemMeta) ! {
				init_params(mut state, mut w, mut meta, '')!
			}
			run_fn:     fn [mut state] (mut w World, meta &SystemMeta) ! {
				fetch_params(mut state, mut w, meta, '')!
				state.run()!
			}
			input_fn:   fn [mut state] [S](p voidptr) {
				set_system_input(mut state, p)
			}
			trigger_fn: fn [mut state] [S](p voidptr) {
				set_observer_trigger(mut state, p)
			}
		}
	}
}

// initialize classifies the system's params and records its access; it
// fails on conflicting params (B0001 / B0002).
pub fn (mut s BoxedSystem) initialize(mut w World) ! {
	if s.initialized {
		if s.meta.world_id != w.id {
			panic('System ${s.meta.name} was initialized with ${s.meta.world_id}, but is being run on ${w.id}.')
		}
		return
	}
	s.meta.world_id = w.id
	// The first run sees every existing change (Bevy starts `last_run`
	// `MAX_CHANGE_AGE` behind).
	s.meta.last_run = w.change_tick - max_change_age
	s.init_fn(mut w, mut s.meta)!
	s.initialized = true
}

// run runs the system once on `w`: a fresh tick, params fetched, `run()`
// called. A param that cannot be fetched returns `Skipped` or
// `ParamValidationError` without running the system. The change ticks
// advance whether or not the run succeeds.
pub fn (mut s BoxedSystem) run(mut w World) ! {
	s.initialize(mut w)!
	s.run_at(mut w, w.increment_change_tick().tick)!
}

// run_at runs an initialised system with change tick `tick`, which the
// caller took from the world (the multi-threaded executor takes ticks on
// its scheduling thread, so systems running in parallel never touch the
// world's clock).
pub fn (mut s BoxedSystem) run_at(mut w World, tick u32) ! {
	s.meta.this_run = tick
	// Bevy's `info_span!("system", name = ...)`, shown under the system's
	// name; nothing is recorded without `-d volery_trace`.
	span := vlog.trace_span(s.meta.name, 'system', '')
	defer {
		s.meta.last_run = s.meta.this_run
		span.end()
	}
	if s.meta.access.is_exclusive() {
		// An exclusive system sees world-level changes since its own last
		// run (Bevy's `last_change_tick_scope`).
		saved := w.last_change_tick
		w.last_change_tick = s.meta.last_run
		defer {
			w.last_change_tick = saved
		}
		s.run_fn(mut w, &s.meta)!
		return
	}
	s.run_fn(mut w, &s.meta)!
}

// apply_deferred applies the system's queued commands, if it has any.
pub fn (mut s BoxedSystem) apply_deferred(mut w World) {
	span := if vlog.tracing() && (s.meta.queues.len > 0 || s.meta.buffers.len > 0) {
		vlog.trace_span('system_commands', 'volery.ecs', s.meta.name)
	} else {
		vlog.TraceSpan{}
	}
	defer {
		span.end()
	}
	for mut q in s.meta.queues {
		q.apply(mut w)
	}
	for b in s.meta.buffers {
		b(mut w)
	}
}

// run_system_once initialises and runs system `s` once (Bevy's
// `run_system_once`), applying its commands. A param that cannot be
// fetched returns `Skipped` or `ParamValidationError`; an error from the
// system itself is returned as is.
pub fn (mut w World) run_system_once[S](s S) ! {
	mut cfg := system(s)
	cfg.system.run(mut w)!
	cfg.system.apply_deferred(mut w)
}

// default_error_handler is Bevy's default handler (D8): skips are ignored;
// any other error panics with `handler_message`, unless it is an
// `EcsError` with a severity below `.panic`, which is logged at that level.
pub fn default_error_handler(err IError, system string) {
	if err is Skipped {
		return
	}
	msg := handler_message(err, system)
	if err is EcsError {
		match err.severity {
			.panic {}
			.error {
				logger.error(msg)
				return
			}
			.warning {
				logger.warn(msg)
				return
			}
			.info {
				logger.info(msg)
				return
			}
			.debug, .trace {
				logger.debug(msg)
				return
			}
			.ignore {
				return
			}
		}
	}
	panic(msg)
}

// SystemState keeps a param struct's state across fetches on one world
// (Bevy's `SystemState`): `get(mut w)` fetches the params with a fresh
// tick, so `Changed` filters and `is_changed()` see what changed since the
// previous `get`.
pub struct SystemState[P] {
mut:
	param P
	meta  SystemMeta
}

// SystemState.new initialises `P`'s params on `w`.
pub fn SystemState.new[P](mut w World) !SystemState[P] {
	mut st := SystemState[P]{
		param: P{}
		meta:  SystemMeta{
			name:     P.name
			world_id: w.id
			last_run: w.change_tick - max_change_age
		}
	}
	init_params(mut st.param, mut w, mut st.meta, '')!
	return st
}

// get fetches the params for a new run on `w` and returns them. It panics
// when `w` is not the world the state was made for.
pub fn (mut st SystemState[P]) get(mut w World) !&P {
	if st.meta.world_id != w.id {
		panic('Encountered a mismatched World. This SystemState was created from ${st.meta.world_id}, but a method was called using ${w.id}.')
	}
	st.meta.this_run = w.increment_change_tick().tick
	fetch_params(mut st.param, mut w, &st.meta, '')!
	st.meta.last_run = st.meta.this_run
	return &st.param
}

// meta returns the state's system metadata (its access).
pub fn (st &SystemState[P]) meta() &SystemMeta {
	return &st.meta
}
