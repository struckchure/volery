module ecs

// Tests for piped systems, inputs, one-shot systems, `Deferred` and custom
// commands (adapted from Bevy's `system/system_registry.rs`,
// `system/mod.rs` pipe tests and `system/commands/mod.rs`).

struct Counter {
mut:
	n int
}

struct MakeNum {
	v int
}

fn (mut s MakeNum) run() !int {
	return s.v
}

struct AddInput {
mut:
	input In[int]
	c     ResMut[Counter]
}

fn (mut s AddInput) run() ! {
	s.c.get_mut().n += s.input.value
}

fn test_pipe() {
	mut w := World.new()
	w.insert_resource(Counter{})
	mut s := Schedule.new(schedule_label('P'))
	s.add_systems(pipe(MakeNum{5}, AddInput{}))
	s.run(mut w)
	s.run(mut w)
	assert w.resource[Counter]().n == 10
}

struct Inc {
mut:
	c ResMut[Counter]
}

fn (mut s Inc) run() ! {
	s.c.get_mut().n++
}

fn test_one_shot_system() {
	mut w := World.new()
	w.insert_resource(Counter{})
	id := w.register_system(Inc{})
	w.run_system(id)!
	w.run_system(id)!
	assert w.resource[Counter]().n == 2
	w.run_system_with(w.register_system(AddInput{}), 40)!
	assert w.resource[Counter]().n == 42
	w.unregister_system(id)!
	w.run_system(id) or {
		assert (err as RegisteredSystemError).kind == .not_registered
		return
	}
	assert false
}

fn test_run_system_cached() {
	mut w := World.new()
	w.insert_resource(Counter{})
	w.run_system_cached(Inc{})!
	w.run_system_cached(Inc{})!
	assert w.resource[Counter]().n == 2
	assert w.register_system_cached(Inc{}) == w.register_system_cached(Inc{})
}

struct RunViaCommands {
	id SystemId
mut:
	commands Commands
}

fn (mut s RunViaCommands) run() ! {
	s.commands.run_system(s.id)
}

fn test_commands_run_system() {
	mut w := World.new()
	w.insert_resource(Counter{})
	id := w.register_system(Inc{})
	w.run_system_once(RunViaCommands{
		id: id
	})!
	assert w.resource[Counter]().n == 1
}

struct RecurseSys {
mut:
	commands Commands
	me       Res[SelfId]
}

struct SelfId {
	id SystemId
}

fn (mut s RecurseSys) run() ! {
	s.commands.queue(fn [s] (mut w World) ! {
		_ = s
	})
}

struct AddTen {
	amount int
}

fn (mut c AddTen) apply(mut w World) ! {
	w.resource_mut[Counter]().value.n += c.amount
}

struct QueueCustom {
mut:
	commands Commands
}

fn (mut s QueueCustom) run() ! {
	s.commands.queue_command(AddTen{10})
}

fn test_custom_command() {
	mut w := World.new()
	w.insert_resource(Counter{})
	w.run_system_once(QueueCustom{})!
	assert w.resource[Counter]().n == 10
}

struct CountBuffer {
mut:
	pending int
}

fn (mut b CountBuffer) apply(mut w World) {
	w.resource_mut[Counter]().value.n += b.pending
	b.pending = 0
}

struct UsesDeferred {
mut:
	buf Deferred[CountBuffer]
}

fn (mut s UsesDeferred) run() ! {
	s.buf.get_mut().pending += 3
}

fn test_deferred_buffer() {
	mut w := World.new()
	w.insert_resource(Counter{})
	mut s := Schedule.new(schedule_label('D'))
	s.add_systems(system(UsesDeferred{}))
	s.run(mut w)
	s.run(mut w)
	assert w.resource[Counter]().n == 6
}
