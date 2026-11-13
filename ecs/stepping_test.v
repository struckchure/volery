module ecs

struct StepLog {
mut:
	items []string
}

// Stepping tests, adapted from Bevy's `schedule/stepping.rs` and the
// `ecs/system_stepping` example.

struct StepA {
mut:
	log ResMut[StepLog]
}

fn (mut s StepA) run() ! {
	s.log.get_mut().items << 'a'
}

struct StepB {
mut:
	log ResMut[StepLog]
}

fn (mut s StepB) run() ! {
	s.log.get_mut().items << 'b'
}

struct StepC {
mut:
	log ResMut[StepLog]
}

fn (mut s StepC) run() ! {
	s.log.get_mut().items << 'c'
}

fn step_frame_run(mut w World, mut s Schedule) []string {
	stepping_begin_frame(mut w)
	w.insert_resource(StepLog{})
	s.run(mut w)
	return w.resource[StepLog]().items.clone()
}

fn test_stepping() {
	label := schedule_label('Update')
	mut w := World.new()
	mut s := Schedule.new(label)
	s.add_systems(chain([IntoSystemConfigs(system(StepA{})), system(StepB{}), system(StepC{})]))
	mut st := Stepping.new()
	st.add_schedule(label).enable()
	w.insert_resource(st)
	// Enabled, no action: nothing runs.
	assert step_frame_run(mut w, mut s) == []
	w.stepping().step_frame()
	assert step_frame_run(mut w, mut s) == ['a']
	w.stepping().continue_frame()
	assert step_frame_run(mut w, mut s) == ['b', 'c']
	w.stepping().always_run[StepB](label)
	assert step_frame_run(mut w, mut s) == ['b']
	w.stepping().never_run[StepB](label)
	w.stepping().continue_frame()
	assert step_frame_run(mut w, mut s) == ['a', 'c']
	w.stepping().clear_system[StepB](label)
	w.stepping().set_breakpoint[StepC](label)
	w.stepping().continue_frame()
	assert step_frame_run(mut w, mut s) == ['a', 'b']
	w.stepping().continue_frame()
	assert step_frame_run(mut w, mut s) == ['c']
	w.stepping().disable()
	assert step_frame_run(mut w, mut s) == ['a', 'b', 'c']
}
