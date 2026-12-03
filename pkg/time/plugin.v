module time

import volery.pkg.app
import volery.pkg.ecs

// TimePlugin adds the clocks and the systems that advance them (Bevy's
// `TimePlugin`): the resources `Time[Empty]` (Bevy's `Time`), `Time[Real]`,
// `Time[Virtual]`, `Time[Fixed]` and `TimeUpdateStrategy`; `TimeSystem` in
// `First`; `RunFixedMainSchedule` in `RunFixedMainLoop`; and message
// gating, so message buffers swap only after `FixedMain` has run and fixed
// systems never miss a message. Bevy's delayed commands arrive in Phase 3.
pub struct TimePlugin {}

// TimeSystems is the set `TimeSystem` runs in (Bevy's `TimeSystems`).
pub struct TimeSystems {}

// build adds the resources and systems.
pub fn (p TimePlugin) build(mut a app.App) {
	// Instantiate the condition systems: the pinned V leaves the C type of
	// an unused generic-instance field (`Res[Time[Real]]`) undeclared.
	_ = ecs.condition(OnTimerCond{})
	_ = ecs.condition(OnRealTimerCond{})
	_ = ecs.condition(RepeatAfterCond{})
	_ = ecs.condition(RepeatAfterRealCond{})
	_ = ecs.condition(PausedCond{})
	a.init_resource[Time[Empty]]()
		.init_resource[Time[Real]]()
		.init_resource[Time[Virtual]]()
		.init_resource[Time[Fixed]]()
	mut w := a.world_mut()
	if !w.contains_resource[TimeUpdateStrategy]() {
		w.insert_resource(TimeUpdateStrategy(Automatic{}))
	}
	a.add_systems(app.first, ecs.system(TimeSystem{}).in_set(ecs.system_set[TimeSystems]()))
		.add_systems(app.run_fixed_main_loop, ecs.system(RunFixedMainSchedule{}).in_set(ecs.set(app.RunFixedMainLoopSystems.fixed_main_loop)))
		.add_systems(app.fixed_post_update, ecs.signal_message_update_system())
		.add_systems(app.pre_update, ecs.system(CheckDelayedCommandQueues{}))
	// Start waiting, so messages are not updated until the first fixed
	// update.
	mut r := w.message_registry()
	r.should_update = .waiting
}

// TimeSystem advances the clocks once a frame (Bevy's `time_system`), per
// `TimeUpdateStrategy`. The render world's `TimeReceiver` arrives with
// pipelined rendering.
pub struct TimeSystem {
mut:
	real     ecs.ResMut[Time[Real]]
	virt     ecs.ResMut[Time[Virtual]]
	fixed    ecs.Res[Time[Fixed]]
	current  ecs.ResMut[Time[Empty]]
	strategy ecs.Res[TimeUpdateStrategy]
}

// run updates the clocks.
pub fn (mut s TimeSystem) run() ! {
	mut current := s.current.get_mut()
	mut real := s.real.get_mut()
	mut virt := s.virt.get_mut()
	fixed := *s.fixed.get()
	strategy := *s.strategy.get()
	update_time(mut current, mut real, mut virt, fixed, strategy, none)
}

// RunFixedMainSchedule runs `FixedMain` once per fixed timestep that has
// passed (Bevy's `run_fixed_main_schedule`), with `Time[Empty]` set to the
// fixed clock while it runs and back to the virtual clock after.
pub struct RunFixedMainSchedule {
mut:
	world ecs.WorldAccess
}

// run runs the fixed steps.
pub fn (mut s RunFixedMainSchedule) run() ! {
	mut w := s.world.get_mut()
	virt := *w.resource[Time[Virtual]]()
	delta := virt.delta()
	mut fixed := w.resource_mut[Time[Fixed]]()
	// Locals, not `fixed.get_mut().accumulate_overstep(…)`: a mut method
	// of a generic struct called on a chained `&T` result runs on a copy
	// (pinned V bug, spikes/v_capabilities).
	mut fp := fixed.get_mut()
	fp.accumulate_overstep(delta)
	has_fixed_main := w.schedules().contains(app.fixed_main)
	for has_fixed_main {
		mut f := w.resource_mut[Time[Fixed]]()
		mut ft := f.get_mut()
		if !ft.expend() {
			break
		}
		// The resource pointer itself, not a `*w.resource[…]()` copy (the
		// pinned compiler loses that copy's type in some programs and emits
		// `unknown__as_generic`) nor a `&Time[Fixed](…)` cast (rejected when
		// this module is compiled on its own).
		fixed_now := w.resource[Time[Fixed]]()
		generic := fixed_now.as_generic()
		mut cur := w.resource_mut[Time[Empty]]()
		mut c := cur.get_mut()
		// get_mut returns the resource's live storage, valid until the
		// world changes shape; nothing runs between it and the write.
		unsafe {
			*c = generic
		}
		w.run_schedule(app.fixed_main)
	}
	virt_now := w.resource[Time[Virtual]]()
	generic := virt_now.as_generic()
	mut cur := w.resource_mut[Time[Empty]]()
	mut c := cur.get_mut()
	// As above: a write to the live resource.
	unsafe {
		*c = generic
	}
}
