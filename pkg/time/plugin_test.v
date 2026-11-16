module main

import time
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.time as vtime

// Bevy crates/bevy_time/src/lib.rs tests (Phase 2, T12): `TimePlugin` in an
// App.

struct FixedUpdateCounter {
mut:
	n u8
}

struct CountFixedUpdates {
mut:
	counter ecs.ResMut[FixedUpdateCounter]
}

fn (mut s CountFixedUpdates) run() ! {
	mut c := s.counter.get_mut()
	c.n++
}

struct ReportTime {
mut:
	frame_count u64
	virt        ecs.Res[vtime.Time[vtime.Virtual]]
	fixed       ecs.Res[vtime.Time[vtime.Fixed]]
}

fn (mut s ReportTime) run() ! {
	// Bevy prints these; the port keeps the reads without the output.
	_ = s.virt.get().elapsed()
	_ = s.fixed.get().elapsed()
	s.frame_count++
}

fn counter(a &app.App) u8 {
	return a.world().resource[FixedUpdateCounter]().n
}

fn half_step_plus() time.Duration {
	return vtime.Time[vtime.Fixed]{}.timestep() / 2 + time.millisecond
}

// lib.rs:254
fn test_fixed_main_schedule_should_run_with_time_plugin_enabled() {
	// Just over half the fixed timestep: one update is not enough to run
	// the fixed update, two are.
	fixed_update_timestep := vtime.Time[vtime.Fixed]{}.timestep()
	time_step := half_step_plus()
	mut a := app.App.new()
	a.add_plugins(vtime.TimePlugin{})
		.add_systems(app.fixed_update, ecs.system(CountFixedUpdates{}))
		.add_systems(app.update, ecs.system(ReportTime{}))
		.init_resource[FixedUpdateCounter]()
		.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time_step}))
	// Frame 0
	a.update()
	assert 0 < fixed_update_timestep
	assert counter(a) == 0, 'Fixed update should not have run yet'
	// Frame 1
	a.update()
	assert time_step < fixed_update_timestep
	assert counter(a) == 0, 'Fixed update should not have run yet'
	// Frame 2
	a.update()
	assert 2 * time_step > fixed_update_timestep
	assert counter(a) == 1, 'Fixed update should have run once'
	// Frame 3
	a.update()
	assert 3 * time_step < 2 * fixed_update_timestep
	assert counter(a) == 1, 'Fixed update should have run once'
	// Frame 4
	a.update()
	assert 4 * time_step > 2 * fixed_update_timestep
	assert counter(a) == 2, 'Fixed update should have run twice'
}

struct TestMessage1 {
	v int
}

struct TestMessage2 {}

struct WriteMessage2 {
mut:
	w ecs.MessageWriter[TestMessage2]
}

fn (mut s WriteMessage2) run() ! {
	s.w.write(TestMessage2{})
}

struct WriteMessage1 {
mut:
	w ecs.MessageWriter[TestMessage1]
}

fn (mut s WriteMessage1) run() ! {
	// Keep adding messages so this type is processed every update.
	s.w.write(TestMessage1{1})
}

struct ReadBoth {
mut:
	m1 ecs.MessageReader[TestMessage1]
	m2 ecs.MessageReader[TestMessage2]
}

fn (mut s ReadBoth) run() ! {
	for _ in s.m1.read() {
	}
	for _ in s.m2.read() {
	}
}

// lib.rs:310. Bevy detects dropped messages through `Drop`; V has no
// destructors, so the port checks the buffers: message 1 (written every
// frame) never holds more than two frames' worth, and message 2 (written
// once in `Startup`) is gone.
fn test_events_get_dropped_regression_test_11528() {
	mut a := app.App.new()
	a.add_plugins(vtime.TimePlugin{})
		.add_message[TestMessage1]()
		.add_message[TestMessage2]()
		.add_systems(app.startup, ecs.system(WriteMessage2{}))
		.add_systems(app.update, ecs.system(WriteMessage1{}))
		.add_systems(app.update, ecs.system(ReadBoth{}))
		.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{vtime.Time[vtime.Fixed]{}.timestep()}))
	for _ in 0 .. 10 {
		a.update()
	}
	m1 := a.world().resource[ecs.Messages[TestMessage1]]()
	assert m1.oldest_message_count() > 0 // type 1 was dropped at least once
	assert m1.len() <= 2
	m2 := a.world().resource[ecs.Messages[TestMessage2]]()
	assert m2.len() == 0 // type 2 was dropped
}

struct DummyMessage {}

struct WriteDummy {
mut:
	messages ecs.ResMut[ecs.Messages[DummyMessage]]
}

fn (mut s WriteDummy) run() ! {
	mut m := s.messages.get_mut()
	m.write(DummyMessage{})
}

// lib.rs:352
fn test_event_update_should_wait_for_fixed_main() {
	mut a := app.App.new()
	a.add_plugins(vtime.TimePlugin{})
		.add_message[DummyMessage]()
		.init_resource[FixedUpdateCounter]()
		.add_systems(app.startup, ecs.system(WriteDummy{}))
		.add_systems(app.fixed_update, ecs.system(CountFixedUpdates{}))
		.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{half_step_plus()}))
	for frame in 0 .. 10 {
		a.update()
		fixed_updates_seen := counter(a)
		messages := a.world().resource[ecs.Messages[DummyMessage]]()
		n_total := messages.len()
		n_current := messages.iter_current_update_messages().len
		mut w := a.world_mut()
		should_update := w.message_registry().should_update
		match frame {
			0, 1 {
				assert fixed_updates_seen == 0
				assert n_total == 1
				assert n_current == 1
				assert should_update == .waiting
			}
			2 {
				assert fixed_updates_seen == 1 // time to trigger message updates
				assert n_total == 1
				assert n_current == 1
				assert should_update == .ready // prepping the first update
			}
			3 {
				assert fixed_updates_seen == 1
				assert n_total == 1
				assert n_current == 0 // the first update has occurred
				assert should_update == .waiting
			}
			4 {
				assert fixed_updates_seen == 2 // time to trigger the second update
				assert n_total == 1
				assert n_current == 0
				assert should_update == .ready // prepping the second update
			}
			5 {
				assert fixed_updates_seen == 2
				assert n_total == 0 // the second update has occurred
				assert n_current == 0
				assert should_update == .waiting
			}
			else {
				assert n_total == 0 // no more messages are sent
				assert n_current == 0
			}
		}
	}
}

struct SeenDeltas {
mut:
	v []time.Duration
}

struct SeeFixedTime {
mut:
	current ecs.Res[vtime.Time[vtime.Empty]]
	seen    ecs.ResMut[SeenDeltas]
}

fn (mut s SeeFixedTime) run() ! {
	mut seen := s.seen.get_mut()
	seen.v << s.current.get().delta()
}

// Inside FixedMain, `Time[Empty]` is the fixed clock; outside, the
// virtual one.
fn test_generic_time_is_fixed_inside_fixed_main() {
	step := vtime.Time[vtime.Fixed]{}.timestep()
	mut a := app.App.new()
	a.add_plugins(vtime.TimePlugin{})
		.init_resource[SeenDeltas]()
		.insert_resource(vtime.TimeUpdateStrategy(vtime.FixedTimesteps{3}))
		.add_systems(app.fixed_update, ecs.system(SeeFixedTime{}))
	a.update() // the first real delta is zero
	a.update()
	assert a.world().resource[SeenDeltas]().v == [step, step, step]
	assert a.world().resource[vtime.Time[vtime.Empty]]().delta() == 3 * step
}

// Phase 3: time run conditions and delayed commands (bevy_time
// `common_conditions.rs`, `delayed_commands.rs`
// `delayed_queues_should_run_with_time_plugin_enabled`).

struct TickCount {
mut:
	n int
}

struct CountTicks {
mut:
	c ecs.ResMut[TickCount]
}

fn (mut s CountTicks) run() ! {
	s.c.get_mut().n++
}

fn test_on_timer_condition() {
	mut a := app.App.new()
	a.add_plugins(vtime.TimePlugin{})
	a.init_resource[TickCount]()
	a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.millisecond * 100}))
	a.add_systems(app.update, ecs.system(CountTicks{}).run_if(vtime.on_timer(time.millisecond * 250)))
	for _ in 0 .. 11 {
		a.update()
	}
	// 1.0 s of virtual time (the first update has a zero delta) → 4 ticks.
	assert a.world().resource[TickCount]().n == 4
}

struct Marker3 {}

struct QueueDelayed {
mut:
	commands ecs.Commands
	done     bool
}

fn (mut s QueueDelayed) run() ! {
	if s.done {
		return
	}
	s.done = true
	vtime.delayed_secs(mut s.commands, 0.5, fn (mut c ecs.Commands) {
		c.spawn(Marker3{})
	})
}

fn test_delayed_commands() {
	mut a := app.App.new()
	a.add_plugins(vtime.TimePlugin{})
	a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.millisecond * 100}))
	a.add_systems(app.update, ecs.system(QueueDelayed{}))
	mut w := a.world_mut()
	for i in 0 .. 8 {
		a.update()
		n := w.entities_with_id(w.register_component[Marker3]()).len
		if i < 5 {
			assert n == 0, 'frame ${i}'
		}
	}
	assert w.entities_with_id(w.register_component[Marker3]()).len == 1
}
