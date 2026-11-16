module app

import time
import volery.pkg.ecs

// Ports of `bevy_app/src/app.rs` tests (T11b), and own tests of the main
// schedule order, the runner and the small plugins.

struct RaiseExits {
mut:
	exits ecs.MessageWriter[AppExit]
}

fn (mut s RaiseExits) run() ! {
	// Exit codes chosen by a fair dice roll.
	s.exits.write(AppExit.success())
	s.exits.write(AppExit.from_code(4))
	s.exits.write(AppExit.from_code(73))
}

// app.rs:1960
fn test_runner_returns_correct_exit_code() {
	mut a := App.new()
	exit := a.add_systems(update, ecs.system(RaiseExits{})).run()
	assert exit == AppExit.from_code(4)
}

struct MyState {}

struct UsesMyState {
mut:
	state ecs.Res[MyState]
}

fn (mut s UsesMyState) run() ! {}

fn my_runner(mut a App) AppExit {
	mut w := a.world_mut()
	w.insert_resource(MyState{})
	for _ in 0 .. 5 {
		a.update()
	}
	return AppExit.success()
}

// app.rs:1979. Custom runners decide when `update` runs; the system's
// resource is inserted by the runner, so the run must not fail.
fn test_regression_test_10385() {
	mut a := App.new()
	exit := a.set_runner(my_runner).add_systems(pre_update, ecs.system(UsesMyState{})).run()
	assert exit.is_success()
}

struct TestMessage {}

fn msg_counts(a &App) []int {
	m := a.world().resource[ecs.Messages[TestMessage]]()
	return [m.len(), m.iter_current_update_messages().len]
}

// app.rs:2058
fn test_events_should_be_updated_once_per_update() {
	mut a := App.new()
	a.add_message[TestMessage]()
	assert msg_counts(a) == [0, 0]
	a.update()
	mut w := a.world_mut()
	w.write_message(TestMessage{})
	assert msg_counts(a) == [1, 1]
	a.update()
	w.write_message(TestMessage{})
	w.write_message(TestMessage{})
	// Messages are double-buffered, so we see 1 + 2 = 3
	assert msg_counts(a) == [3, 2]
	a.update()
	// 2 + 0 = 2
	assert msg_counts(a) == [2, 0]
}

struct Trace {
mut:
	log []string
}

struct Record {
	what string
mut:
	trace ecs.ResMut[Trace]
}

fn (mut s Record) run() ! {
	mut t := s.trace.get_mut()
	t.log << s.what
}

fn record(what string) ecs.SystemConfig {
	return ecs.system(Record{
		what: what
	})
}

// Main runs the startup schedules once, then the frame schedules in order.
fn test_main_schedule_order() {
	mut a := App.new()
	a.init_resource[Trace]()
	a.add_systems(last, record('Last'))
	a.add_systems(post_update, record('PostUpdate'))
	a.add_systems(spawn_scene, record('SpawnScene'))
	a.add_systems(update, record('Update'))
	a.add_systems(run_fixed_main_loop, record('RunFixedMainLoop'))
	a.add_systems(pre_update, record('PreUpdate'))
	a.add_systems(first, record('First'))
	a.add_systems(post_startup, record('PostStartup'))
	a.add_systems(startup, record('Startup'))
	a.add_systems(pre_startup, record('PreStartup'))
	a.update()
	a.update()
	frame := ['First', 'PreUpdate', 'RunFixedMainLoop', 'Update', 'SpawnScene', 'PostUpdate', 'Last']
	mut want := ['PreStartup', 'Startup', 'PostStartup']
	want << frame
	want << frame
	assert a.world().resource[Trace]().log == want
}

// Plugins insert schedules into the order resources.
fn test_main_schedule_order_insert() {
	custom := ecs.schedule_label('Custom')
	early := ecs.schedule_label('Early')
	mut a := App.new()
	a.init_resource[Trace]()
	mut w := a.world_mut()
	mut order := w.resource_mut[MainScheduleOrder]()
	mut o := order.get_mut()
	o.insert_after(update, custom)
	o.insert_before(first, early)
	o.insert_startup_before(pre_startup, ecs.schedule_label('StateTransition'))
	a.add_systems(custom, record('Custom'))
	a.add_systems(early, record('Early'))
	a.add_systems(update, record('Update'))
	a.add_systems(first, record('First'))
	a.update()
	assert a.world().resource[Trace]().log == ['Early', 'First', 'Update', 'Custom']
	assert w.resource[MainScheduleOrder]().startup_labels.map(it.name) == [
		'StateTransition',
		'PreStartup',
		'Startup',
		'PostStartup',
	]
}

// FixedMain runs the fixed schedules in order.
fn test_fixed_main_order() {
	mut a := App.new()
	a.init_resource[Trace]()
	a.add_systems(fixed_last, record('FixedLast'))
	a.add_systems(fixed_post_update, record('FixedPostUpdate'))
	a.add_systems(fixed_update, record('FixedUpdate'))
	a.add_systems(fixed_pre_update, record('FixedPreUpdate'))
	a.add_systems(fixed_first, record('FixedFirst'))
	mut w := a.world_mut()
	w.run_schedule(fixed_main)
	assert a.world().resource[Trace]().log == ['FixedFirst', 'FixedPreUpdate', 'FixedUpdate',
		'FixedPostUpdate', 'FixedLast']
}

struct ExitAfter {
	frames int
mut:
	n     int
	exits ecs.MessageWriter[AppExit]
}

fn (mut s ExitAfter) run() ! {
	s.n++
	if s.n == s.frames {
		s.exits.write(AppExit.from_code(3))
	}
}

// run_loop updates until an AppExit, keeping `wait` per frame.
fn test_schedule_runner_loop() {
	mut a := App.new()
	a.add_plugins(ScheduleRunnerPlugin.run_loop(5 * time.millisecond))
	a.add_plugins(FrameCountPlugin{})
	a.add_systems(update, ecs.system(ExitAfter{ frames: 4 }))
	sw := time.new_stopwatch()
	exit := a.run()
	assert exit == AppExit.from_code(3)
	assert a.world().resource[FrameCount]().count == 4
	assert sw.elapsed() >= 15 * time.millisecond
}

// run_once runs a single update.
fn test_schedule_runner_once() {
	mut a := App.new()
	a.add_plugins(ScheduleRunnerPlugin.run_once())
	a.add_plugins(FrameCountPlugin{})
	assert a.run().is_success()
	assert a.world().resource[FrameCount]().count == 1
}

fn test_frame_count_wraps() {
	mut a := App.new()
	a.add_plugins(FrameCountPlugin{})
	a.insert_resource(FrameCount{max_u32})
	a.update()
	assert a.world().resource[FrameCount]().count == 0
}

// The first Ctrl-C writes AppExit(130) in the next Update.
fn test_ctrl_c_writes_app_exit() {
	mut a := App.new()
	a.add_plugins(TerminalCtrlCHandlerPlugin{})
	a.add_plugins(PanicHandlerPlugin{})
	a.update()
	assert a.should_exit() == none
	TerminalCtrlCHandlerPlugin.gracefully_exit()
	a.update()
	exit := a.should_exit() or { panic('no exit') }
	assert exit == AppExit.from_code(130)
}

fn test_app_exit_values() {
	assert AppExit.from_code(0) == AppExit.success()
	assert AppExit.error().code == 1
	assert AppExit.error().is_error()
	assert AppExit.success().str() == 'Success'
	assert AppExit.from_code(4).str() == 'Error(4)'
}
