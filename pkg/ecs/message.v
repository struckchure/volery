module ecs

// Messages (Bevy's message/): double-buffered queues of plain values,
// written by one system and read by others. `Messages[M]` is a resource
// with two buffers; `message_update_system` swaps them once per frame (in
// `First`), so a message lives for two updates and is dropped silently if
// nobody reads it by then. Each `MessageReader` keeps its own cursor, so
// every reader sees every message once.

// Messages is the buffer of messages of type `M` (Bevy's `Messages`).
pub struct Messages[M] {
mut:
	a             []M // the older buffer
	a_start       int // id of the first message in `a`
	b             []M // the buffer being written
	b_start       int
	message_count int // messages written so far: the next id
}

// write appends a message and returns its id. `World.write_message` and
// `MessageWriter.write` do the same steps themselves; keep them in step.
pub fn (mut m Messages[M]) write(message M) int {
	id := m.message_count
	m.b << message
	m.message_count++
	return id
}

// write_batch appends several messages and returns their ids.
pub fn (mut m Messages[M]) write_batch(messages []M) []int {
	mut ids := []int{cap: messages.len}
	for msg in messages {
		ids << m.write(msg)
	}
	return ids
}

// write_default appends `M{}`.
pub fn (mut m Messages[M]) write_default() int {
	return m.write(M{})
}

// update swaps the buffers and clears the new write buffer: messages
// written two updates ago are dropped. `World.add_message` registers the
// same steps for the per-frame update; keep the two in step.
pub fn (mut m Messages[M]) update() {
	m.a = m.b
	m.a_start = m.b_start
	m.b = []M{}
	m.b_start = m.message_count
}

// clear drops every message.
pub fn (mut m Messages[M]) clear() {
	m.a.clear()
	m.b.clear()
	m.a_start = m.message_count
	m.b_start = m.message_count
}

// len returns the number of messages in both buffers.
pub fn (m &Messages[M]) len() int {
	return m.a.len + m.b.len
}

// is_empty reports whether both buffers are empty.
pub fn (m &Messages[M]) is_empty() bool {
	return m.len() == 0
}

// oldest_message_count returns the id of the oldest message kept.
pub fn (m &Messages[M]) oldest_message_count() int {
	return m.a_start
}

// iter_current_update_messages returns the messages written since the last
// update.
pub fn (m &Messages[M]) iter_current_update_messages() []M {
	return m.b
}

// get_message returns the message with id `id`, if it is still kept.
pub fn (m &Messages[M]) get_message(id int) ?M {
	if id < m.a_start || id >= m.message_count {
		return none
	}
	if id < m.b_start {
		return m.a[id - m.a_start]
	}
	return m.b[id - m.b_start]
}

// MessageCursor is a reader's position in a `Messages` (Bevy's
// `MessageCursor`).
pub struct MessageCursor {
pub mut:
	last_message_count int
}

// read returns the messages the cursor has not seen, oldest first, and
// moves past them.
pub fn (mut c MessageCursor) read[M](m &Messages[M]) []M {
	mut out := []M{}
	start := if c.last_message_count > m.a_start { c.last_message_count } else { m.a_start }
	for id in start .. m.message_count {
		if msg := m.get_message(id) {
			out << msg
		}
	}
	c.last_message_count = m.message_count
	return out
}

// len returns how many messages the cursor has not seen.
pub fn (c &MessageCursor) len[M](m &Messages[M]) int {
	start := if c.last_message_count > m.a_start { c.last_message_count } else { m.a_start }
	return m.message_count - start
}

// missed_messages returns how many messages were dropped before the cursor
// read them.
pub fn (c &MessageCursor) missed_messages[M](m &Messages[M]) int {
	if m.a_start > c.last_message_count {
		return m.a_start - c.last_message_count
	}
	return 0
}

// ShouldUpdateMessages says when `message_update_system` swaps buffers
// (Bevy's enum): always, or only after `FixedMain` has run (with
// `TimePlugin`).
pub enum ShouldUpdateMessages {
	always
	waiting
	ready
}

struct RegisteredMessage {
	id ComponentId
mut:
	previously_updated bool
	update             fn (mut w World, id ComponentId) @[required]
}

// MessageRegistry lists the message types to update each frame (Bevy's
// `MessageRegistry`).
pub struct MessageRegistry {
pub mut:
	should_update ShouldUpdateMessages
mut:
	updates []RegisteredMessage
}

// add_message registers message type `M`: it inits `Messages[M]` and adds
// it to the update list (Bevy's `MessageRegistry::register_message`, which
// `App::add_message` calls).
pub fn (mut w World) add_message[M]() {
	// Not through `init_resource[Messages[M]]`: the plain `add_message_parts`
	// does that work for every message type.
	empty := Messages[M]{}
	w.add_message_parts(typeof[Messages[M]]().idx, component_descriptor[Messages[M]],
		&empty, fn [M](mut w World, id ComponentId) {
			// As `bypass()` on the resource's `Mut`: no change tick.
			if m := w.resource_mut_parts(id) {
				m.reference_write.mark()
				// `Messages.update`, written out so that a message type
				// does not need that method as well as this function.
				mut msgs := unsafe { &Messages[M](m.value) }
				msgs.a = msgs.b
				msgs.a_start = msgs.b_start
				msgs.b = []M{}
				msgs.b_start = msgs.message_count
			}
		})
}

// add_message_parts is `add_message[M]` without the type: it registers the
// `Messages[M]` component from its descriptor, inserts a copy of the empty
// value at `empty` as the resource unless one is present, and lists
// `update` for the per-frame buffer swap.
fn (mut w World) add_message_parts(type_idx int, descriptor fn () ComponentDescriptor, empty voidptr, update fn (mut w World, id ComponentId)) {
	id := w.components.register_with(type_idx, descriptor)
	if !w.contains_resource_id(id) {
		w.insert_resource_by_id(id, empty)
	}
	mut r := w.message_registry()
	if r.updates.any(it.id == id) {
		return
	}
	r.updates << RegisteredMessage{
		id:     id
		update: update
	}
}

// write_message writes a message to `Messages[M]` and returns its id, or
// none (with Bevy's error log) when `M` was never added.
pub fn (mut w World) write_message[M](message M) ?int {
	p := w.resource_write_ptr(typeof[Messages[M]]().idx) or {
		logger.error('Unable to send message `${M.name}`\n\tMessages must be added to the app with `add_message()`\n\thttps://docs.rs/bevy/*/bevy/app/struct.App.html#method.add_message ')
		return none
	}
	// `Messages.write`, written out: a message type that is only written
	// this way does not need the method as well.
	mut msgs := unsafe { &Messages[M](p) }
	id := msgs.message_count
	msgs.b << message
	msgs.message_count++
	return id
}

// update_messages swaps every registered message type whose messages
// changed since `last_change_tick`, or that was updated last time (so its
// old buffer is flushed), as Bevy's `run_updates` does.
pub fn (mut w World) update_messages(last_change_tick u32) {
	mut r := w.get_message_registry() or { return }
	for mut rm in r.updates {
		e := w.resource_entities[rm.id] or { continue }
		ticks := w.ticks_by_id(e, rm.id) or { continue }
		has_changed := tick_is_newer(ticks.changed, last_change_tick, w.change_tick)
		if rm.previously_updated || has_changed {
			rm.update(mut w, rm.id)
			rm.previously_updated = has_changed || !rm.previously_updated
		}
	}
	r.should_update = match r.should_update {
		.always { ShouldUpdateMessages.always }
		.waiting, .ready { ShouldUpdateMessages.waiting }
	}
}

// should_update_messages is Bevy's `message_update_condition`.
pub fn (w &World) should_update_messages() bool {
	r := w.get_message_registry() or { return true }
	return r.should_update in [.always, .ready]
}

// MessageUpdateSystem swaps the message buffers (Bevy's
// `message_update_system`, run in `First` when `should_update_messages`).
pub struct MessageUpdateSystem {
mut:
	world            WorldAccess
	last_change_tick u32
}

// run updates the messages.
pub fn (mut s MessageUpdateSystem) run() ! {
	mut w := s.world.get_mut()
	// Bevy's run condition skips the whole system, so the tick only moves
	// on when the buffers were updated.
	if w.should_update_messages() {
		w.update_messages(s.last_change_tick)
		s.last_change_tick = w.change_tick
	}
}

// SignalMessageUpdateSystem marks messages ready to update (Bevy's
// `signal_message_update_system`, run after `FixedMain`).
pub struct SignalMessageUpdateSystem {
mut:
	reg ResMut[MessageRegistry] @[optional]
}

// run signals the update.
pub fn (mut s SignalMessageUpdateSystem) run() ! {
	if mut r := s.reg.opt() {
		r.should_update = .ready
	}
}

// MessageReader reads the messages of type `M` it has not seen yet
// (Bevy's `MessageReader`). It reads `Messages[M]`; a type never added with
// `add_message` fails validation.
pub struct MessageReader[M] {
mut:
	cursor MessageCursor
	msgs   &Messages[M] = unsafe { nil }
}

// system_param marks `MessageReader` as SystemParam; it is never called.
pub fn (_ MessageReader[M]) system_param() {}

// init_param records read access to `Messages[M]`.
pub fn (mut r MessageReader[M]) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	id := w.components.register_with(typeof[Messages[M]]().idx, component_descriptor[Messages[M]])
	meta.add_param_access(w, resource_access(id, false), 'MessageReader<${M.name}>',
		field.name, true)!
}

// fetch_param finds `Messages[M]`.
pub fn (mut r MessageReader[M]) fetch_param(mut w World, meta &SystemMeta, field FieldInfo) ! {
	r.msgs = w.get_resource[Messages[M]]() or {
		return ParamValidationError{
			param:   'MessageReader<${M.name}>'
			message: 'Message not initialized'
		}
	}
}

// read returns the unread messages, oldest first.
pub fn (mut r MessageReader[M]) read() []M {
	return r.cursor.read(r.msgs)
}

// len returns how many messages are unread.
pub fn (r &MessageReader[M]) len() int {
	return r.cursor.len(r.msgs)
}

// is_empty reports whether nothing is unread.
pub fn (r &MessageReader[M]) is_empty() bool {
	return r.len() == 0
}

// clear marks every message read.
pub fn (mut r MessageReader[M]) clear() {
	r.cursor.last_message_count = r.msgs.message_count
}

// PopulatedMessageReader is a `MessageReader` that skips the system when
// there is nothing to read (Bevy's `PopulatedMessageReader`).
pub struct PopulatedMessageReader[M] {
mut:
	reader MessageReader[M]
}

// system_param marks `PopulatedMessageReader` as SystemParam; it is never called.
pub fn (_ PopulatedMessageReader[M]) system_param() {}

// init_param records read access to `Messages[M]`.
pub fn (mut r PopulatedMessageReader[M]) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	r.reader.init_param(mut w, mut meta, field)!
}

// fetch_param skips the system when no message is unread.
pub fn (mut r PopulatedMessageReader[M]) fetch_param(mut w World, meta &SystemMeta, field FieldInfo) ! {
	r.reader.fetch_param(mut w, meta, field)!
	if r.reader.is_empty() {
		return Skipped{
			param:   'PopulatedMessageReader<${M.name}>'
			message: 'No messages'
		}
	}
}

// read returns the unread messages, oldest first.
pub fn (mut r PopulatedMessageReader[M]) read() []M {
	return r.reader.read()
}

// MessageWriter writes messages of type `M` (Bevy's `MessageWriter`).
pub struct MessageWriter[M] {
mut:
	msgs &Messages[M] = unsafe { nil }
	mark Mut[Messages[M]]
}

// system_param marks `MessageWriter` as SystemParam; it is never called.
pub fn (_ MessageWriter[M]) system_param() {}

// init_param records write access to `Messages[M]`.
pub fn (mut wr MessageWriter[M]) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	id := w.components.register_with(typeof[Messages[M]]().idx, component_descriptor[Messages[M]])
	meta.add_param_access(w, resource_access(id, true), 'MessageWriter<${M.name}>',
		field.name, true)!
}

// fetch_param finds `Messages[M]`.
pub fn (mut wr MessageWriter[M]) fetch_param(mut w World, meta &SystemMeta, field FieldInfo) ! {
	mut m := w.get_resource_mut[Messages[M]]() or {
		return ParamValidationError{
			param:   'MessageWriter<${M.name}>'
			message: 'Message not initialized'
		}
	}
	m.last_run = meta.last_run
	m.this_run = meta.this_run
	wr.mark = m
	wr.msgs = m.bypass()
}

// write sends a message and returns its id.
pub fn (mut wr MessageWriter[M]) write(message M) int {
	wr.mark.set_changed()
	// `Messages.write`, written out (see `World.write_message`).
	mut msgs := wr.msgs
	id := msgs.message_count
	msgs.b << message
	msgs.message_count++
	return id
}

// write_batch sends several messages and returns their ids.
pub fn (mut wr MessageWriter[M]) write_batch(messages []M) []int {
	wr.mark.set_changed()
	return wr.msgs.write_batch(messages)
}

// write_default sends `M{}`.
pub fn (mut wr MessageWriter[M]) write_default() int {
	wr.mark.set_changed()
	return wr.msgs.write_default()
}

// MessageMutator reads unread messages of type `M` and may change them
// (Bevy's `MessageMutator`).
pub struct MessageMutator[M] {
mut:
	cursor MessageCursor
	msgs   &Messages[M] = unsafe { nil }
}

// system_param marks `MessageMutator` as SystemParam; it is never called.
pub fn (_ MessageMutator[M]) system_param() {}

// init_param records write access to `Messages[M]`.
pub fn (mut mm MessageMutator[M]) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	id := w.components.register_with(typeof[Messages[M]]().idx, component_descriptor[Messages[M]])
	meta.add_param_access(w, resource_access(id, true), 'MessageMutator<${M.name}>',
		field.name, true)!
}

// fetch_param finds `Messages[M]`.
pub fn (mut mm MessageMutator[M]) fetch_param(mut w World, meta &SystemMeta, field FieldInfo) ! {
	mut m := w.get_resource_mut[Messages[M]]() or {
		return ParamValidationError{
			param:   'MessageMutator<${M.name}>'
			message: 'Message not initialized'
		}
	}
	mm.msgs = m.get_mut()
}

// read returns pointers to the unread messages, oldest first, for writing.
pub fn (mut mm MessageMutator[M]) read() []&M {
	mut out := []&M{}
	m := mm.msgs
	start := if mm.cursor.last_message_count > m.a_start {
		mm.cursor.last_message_count
	} else {
		m.a_start
	}
	for id in start .. m.message_count {
		if id < m.b_start {
			out << &m.a[id - m.a_start]
		} else {
			out << &m.b[id - m.b_start]
		}
	}
	mm.cursor.last_message_count = m.message_count
	return out
}

// write sends a message and returns its id; this mutator reads it on its
// next `read` (Bevy's `MessageMutator::write`).
pub fn (mut mm MessageMutator[M]) write(message M) int {
	return mm.msgs.write(message)
}

// write_batch sends several messages and returns their ids.
pub fn (mut mm MessageMutator[M]) write_batch(messages []M) []int {
	return mm.msgs.write_batch(messages)
}

// write_default sends `M{}`.
pub fn (mut mm MessageMutator[M]) write_default() int {
	return mm.msgs.write_default()
}

// message_update_system returns `MessageUpdateSystem` as a system config,
// for `First` (Bevy's `message_update_system`).
pub fn message_update_system() SystemConfig {
	return system(MessageUpdateSystem{})
}

// signal_message_update_system returns `SignalMessageUpdateSystem` as a
// system config, for after `FixedMain` (Bevy's
// `signal_message_update_system`).
pub fn signal_message_update_system() SystemConfig {
	return system(SignalMessageUpdateSystem{})
}
