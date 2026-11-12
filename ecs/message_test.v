module ecs

struct TestMessage {}

// message/messages.rs:403
fn test_iter_current_update_messages_iterates_over_current_messages() {
	mut m := Messages[TestMessage]{}
	// Starting empty
	assert m.len() == 0
	assert m.iter_current_update_messages().len == 0
	m.update()
	// Writing one message
	m.write(TestMessage{})
	assert m.len() == 1
	assert m.iter_current_update_messages().len == 1
	m.update()
	// Writing two messages on the next frame
	m.write(TestMessage{})
	m.write(TestMessage{})
	assert m.len() == 3 // double-buffered: 1 + 2
	assert m.iter_current_update_messages().len == 2
	m.update()
	// Writing zero messages
	assert m.len() == 2 // 2 + 0
	assert m.iter_current_update_messages().len == 0
}

// message/messages.rs:435 (Bevy checks the returned ids' `size_hint`)
fn test_write_batch_iter_size_hint() {
	mut m := Messages[TestMessage]{}
	ids := m.write_batch([]TestMessage{len: 4})
	assert ids.len == 4
	assert ids == [0, 1, 2, 3]
}

struct TheMessage {}

struct PopulatedSystem {
mut:
	reader PopulatedMessageReader[TheMessage]
	ran    &bool = unsafe { nil }
}

fn (mut s PopulatedSystem) run() ! {
	unsafe {
		*s.ran = true
	}
}

// message/message_reader.rs:206 (run as a system; Bevy uses a schedule)
fn test_populated_message_reader() {
	mut ran := false
	mut world := World.new()
	world.add_message[TheMessage]()
	mut sys := system(PopulatedSystem{
		ran: &ran
	})
	sys.system.run(mut world) or { assert err is Skipped }
	assert !ran, 'system with PopulatedMessageReader should have been skipped'
	world.write_message(TheMessage{})
	sys.system.run(mut world)!
	assert ran, 'system with PopulatedMessageReader should NOT have been skipped'
}

struct MissingEvent {}

struct MessageSystem {
mut:
	r MessageReader[MissingEvent]
}

fn (mut s MessageSystem) run() ! {}

// system/system_param.rs:3146 (Bevy panics through the default handler;
// this checks the validation error it panics with)
fn test_missing_message_error() {
	mut world := World.new()
	world.run_system_once(MessageSystem{}) or {
		assert err is ParamValidationError
		assert err.msg().contains('MessageReader<ecs.MissingEvent>')
		return
	}
	assert false
}

struct DealDamage {
mut:
	amount int
}

struct Writer {
mut:
	w MessageWriter[DealDamage]
}

fn (mut s Writer) run() ! {
	s.w.write(DealDamage{10})
	s.w.write_batch([DealDamage{1}, DealDamage{2}])
}

@[heap]
struct Seen {
mut:
	v []int
}

struct Reader {
mut:
	r    MessageReader[DealDamage]
	seen &Seen = unsafe { nil }
}

fn (mut s Reader) run() ! {
	for m in s.r.read() {
		s.seen.v << m.amount
	}
}

struct Mutator {
mut:
	m MessageMutator[DealDamage]
}

fn (mut s Mutator) run() ! {
	for mut m in s.m.read() {
		m.amount *= 100
	}
}

// Reader, writer and mutator through systems; each reader sees each
// message once; unread messages are dropped after two updates.
fn test_writer_reader_mutator_and_two_update_lifetime() {
	mut world := World.new()
	world.add_message[DealDamage]()
	mut seen := &Seen{}
	mut writer := system(Writer{})
	mut mutator := system(Mutator{})
	mut reader := system(Reader{
		seen: seen
	})
	mut update := system(MessageUpdateSystem{})
	writer.system.run(mut world)!
	mutator.system.run(mut world)!
	reader.system.run(mut world)!
	assert seen.v == [1000, 100, 200]
	reader.system.run(mut world)!
	assert seen.v.len == 3, 'a reader sees each message once'
	// A late reader still sees them after one update, not after two.
	mut late_seen := &Seen{}
	mut late := system(Reader{
		seen: late_seen
	})
	update.system.run(mut world)!
	update.system.run(mut world)!
	late.system.run(mut world)!
	assert late_seen.v.len == 0, 'messages are dropped after two updates'
	writer.system.run(mut world)!
	update.system.run(mut world)!
	late.system.run(mut world)!
	assert late_seen.v == [10, 1, 2], 'messages survive one update'
}
