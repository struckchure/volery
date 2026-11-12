module app

import volery.ecs

// The schedules of Bevy's `main_schedule.rs`, as labels.

// main_label labels `Main`, the schedule `App.update` runs.
pub const main_label = ecs.schedule_label('Main')
// first labels `First`, which swaps the message buffers.
pub const first = ecs.schedule_label('First')
// update labels `Update`, where most game logic goes.
pub const update = ecs.schedule_label('Update')

// MainSchedulePlugin sets up the `Main` schedule (Bevy's
// `MainSchedulePlugin`). `App.new` adds it first.
pub struct MainSchedulePlugin {}

// build adds the `Main` schedule.
pub fn (p MainSchedulePlugin) build(mut a App) {
	a.init_schedule(main_label)
}
