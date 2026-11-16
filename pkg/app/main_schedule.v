module app

import volery.pkg.ecs

// The schedules of Bevy's `main_schedule.rs`, as labels. `App.update` runs
// `Main`, which runs the startup schedules once, then the frame schedules
// in `MainScheduleOrder`.

// main_label labels `Main`, the schedule `App.update` runs.
pub const main_label = ecs.schedule_label('Main')
// pre_startup labels `PreStartup`, run once before `Startup`.
pub const pre_startup = ecs.schedule_label('PreStartup')
// startup labels `Startup`, run once at the start of the app.
pub const startup = ecs.schedule_label('Startup')
// post_startup labels `PostStartup`, run once after `Startup`.
pub const post_startup = ecs.schedule_label('PostStartup')
// first labels `First`, the first schedule of a frame; it swaps the
// message buffers.
pub const first = ecs.schedule_label('First')
// pre_update labels `PreUpdate`, which prepares the frame (input, time).
pub const pre_update = ecs.schedule_label('PreUpdate')
// run_fixed_main_loop labels `RunFixedMainLoop`, which runs `FixedMain` as
// many times as fixed time steps have passed.
pub const run_fixed_main_loop = ecs.schedule_label('RunFixedMainLoop')
// fixed_first labels `FixedFirst`, the first schedule of a fixed step.
pub const fixed_first = ecs.schedule_label('FixedFirst')
// fixed_pre_update labels `FixedPreUpdate`.
pub const fixed_pre_update = ecs.schedule_label('FixedPreUpdate')
// fixed_update labels `FixedUpdate`, where fixed-step game logic goes.
pub const fixed_update = ecs.schedule_label('FixedUpdate')
// fixed_post_update labels `FixedPostUpdate`.
pub const fixed_post_update = ecs.schedule_label('FixedPostUpdate')
// fixed_last labels `FixedLast`, the last schedule of a fixed step.
pub const fixed_last = ecs.schedule_label('FixedLast')
// fixed_main labels `FixedMain`, which runs the fixed schedules in
// `FixedMainScheduleOrder`.
pub const fixed_main = ecs.schedule_label('FixedMain')
// update labels `Update`, where most game logic goes.
pub const update = ecs.schedule_label('Update')
// spawn_scene labels `SpawnScene`, where scenes are spawned.
pub const spawn_scene = ecs.schedule_label('SpawnScene')
// post_update labels `PostUpdate`, which reacts to `Update` (transform
// propagation, for example).
pub const post_update = ecs.schedule_label('PostUpdate')
// last labels `Last`, the last schedule of a frame.
pub const last = ecs.schedule_label('Last')

// MainScheduleOrder lists the schedules `Main` runs (Bevy's
// `MainScheduleOrder`): `startup_labels` once, on the first update, then
// `labels` every update. Plugins insert their schedules into it; Phase 3's
// states plugin puts `StateTransition` before `PreStartup` and after
// `PreUpdate`.
pub struct MainScheduleOrder {
pub mut:
	labels         []ecs.ScheduleLabel = [first, pre_update, run_fixed_main_loop, update, spawn_scene,
		post_update, last]
	startup_labels []ecs.ScheduleLabel = [pre_startup, startup, post_startup]
}

// insert_after puts `schedule` after `after`; it panics when `after` is
// not in the order.
pub fn (mut o MainScheduleOrder) insert_after(after ecs.ScheduleLabel, schedule ecs.ScheduleLabel) {
	o.labels.insert(label_index(o.labels, after) + 1, schedule)
}

// insert_before puts `schedule` before `before`; it panics when `before`
// is not in the order.
pub fn (mut o MainScheduleOrder) insert_before(before ecs.ScheduleLabel, schedule ecs.ScheduleLabel) {
	o.labels.insert(label_index(o.labels, before), schedule)
}

// insert_startup_after puts startup `schedule` after `after`; it panics
// when `after` is not in the startup order.
pub fn (mut o MainScheduleOrder) insert_startup_after(after ecs.ScheduleLabel, schedule ecs.ScheduleLabel) {
	o.startup_labels.insert(label_index(o.startup_labels, after) + 1, schedule)
}

// insert_startup_before puts startup `schedule` before `before`; it panics
// when `before` is not in the startup order.
pub fn (mut o MainScheduleOrder) insert_startup_before(before ecs.ScheduleLabel, schedule ecs.ScheduleLabel) {
	o.startup_labels.insert(label_index(o.startup_labels, before), schedule)
}

// FixedMainScheduleOrder lists the schedules `FixedMain` runs (Bevy's
// `FixedMainScheduleOrder`).
pub struct FixedMainScheduleOrder {
pub mut:
	labels []ecs.ScheduleLabel = [fixed_first, fixed_pre_update, fixed_update, fixed_post_update,
		fixed_last]
}

// insert_after puts `schedule` after `after`; it panics when `after` is
// not in the order.
pub fn (mut o FixedMainScheduleOrder) insert_after(after ecs.ScheduleLabel, schedule ecs.ScheduleLabel) {
	o.labels.insert(label_index(o.labels, after) + 1, schedule)
}

// insert_before puts `schedule` before `before`; it panics when `before`
// is not in the order.
pub fn (mut o FixedMainScheduleOrder) insert_before(before ecs.ScheduleLabel, schedule ecs.ScheduleLabel) {
	o.labels.insert(label_index(o.labels, before), schedule)
}

fn label_index(labels []ecs.ScheduleLabel, label ecs.ScheduleLabel) int {
	for i, l in labels {
		if l.name == label.name {
			return i
		}
	}
	panic('Expected ${label} to exist')
}

// RunFixedMainLoopSystems orders the systems of `RunFixedMainLoop` around
// the fixed-main loop (Bevy's enum).
pub enum RunFixedMainLoopSystems {
	before_fixed_main_loop
	fixed_main_loop
	after_fixed_main_loop
}

// RunMain is `Main`'s only system (Bevy's `Main::run_main`): on its first
// run it runs the startup schedules, then it runs the frame schedules.
// Missing schedules are skipped.
pub struct RunMain {
mut:
	world             ecs.WorldAccess
	run_at_least_once bool
}

// run runs the schedules of `MainScheduleOrder`.
pub fn (mut s RunMain) run() ! {
	mut w := s.world.get_mut()
	ecs.stepping_begin_frame(mut w)
	if !s.run_at_least_once {
		for label in w.resource[MainScheduleOrder]().startup_labels.clone() {
			w.try_run_schedule(label) or {}
		}
		s.run_at_least_once = true
	}
	for label in w.resource[MainScheduleOrder]().labels.clone() {
		w.try_run_schedule(label) or {}
	}
}

// RunFixedMain is `FixedMain`'s only system (Bevy's
// `FixedMain::run_fixed_main`): it runs the schedules of
// `FixedMainScheduleOrder`.
pub struct RunFixedMain {
mut:
	world ecs.WorldAccess
}

// run runs the fixed schedules.
pub fn (mut s RunFixedMain) run() ! {
	mut w := s.world.get_mut()
	for label in w.resource[FixedMainScheduleOrder]().labels.clone() {
		w.try_run_schedule(label) or {}
	}
}

// MainSchedulePlugin sets up `Main`, `FixedMain` and `RunFixedMainLoop`
// and their order resources (Bevy's `MainSchedulePlugin`). `App.new` adds
// it first. Bevy's gizmo set `TransformGizmoRenderStep` arrives with
// gizmos.
pub struct MainSchedulePlugin {}

// build adds the schedules, the order resources and the systems that run
// them.
pub fn (p MainSchedulePlugin) build(mut a App) {
	a.add_schedule(ecs.Schedule.new(main_label))
		.add_schedule(ecs.Schedule.new(fixed_main))
		.add_schedule(ecs.Schedule.new(run_fixed_main_loop))
		.init_resource[MainScheduleOrder]()
		.init_resource[FixedMainScheduleOrder]()
		.add_systems(main_label, ecs.system(RunMain{}))
		.add_systems(fixed_main, ecs.system(RunFixedMain{}))
		.configure_sets(run_fixed_main_loop, ecs.chain_sets([
			ecs.set(RunFixedMainLoopSystems.before_fixed_main_loop),
			ecs.set(RunFixedMainLoopSystems.fixed_main_loop),
			ecs.set(RunFixedMainLoopSystems.after_fixed_main_loop),
		]))
}
