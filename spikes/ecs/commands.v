// Commands: deferred structural changes (D10). A system queues spawns,
// inserts and despawns; the runner applies them after the system runs.
// Consecutive commands on one entity merge, so
// `commands.spawn(a).insert(b)` is applied as one archetype move.
//
// Component bytes are copied into scanned memory (D7): a component may hold
// strings or references, which must stay visible to the GC while queued.
module ecs

enum CommandKind {
	spawn
	insert
	despawn
}

struct Command {
	kind   CommandKind
	entity Entity
mut:
	parts []BundlePart
	data  &u8 = unsafe { nil } // parts' bytes, packed; offsets point into it
	size  int
	edge  int
}

@[heap]
struct CommandQueue {
mut:
	cmds []Command
}

// Commands queues structural changes for after the system's run.
pub struct Commands {
mut:
	queue &CommandQueue = unsafe { nil }
	world &World        = unsafe { nil }
}

// init_param creates the queue. Commands take no component access.
pub fn (mut c Commands) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	c.queue = &CommandQueue{}
	meta.params << ParamAccess{
		name: field.name
	}
}

// fetch_param registers the queue to be applied after the run.
pub fn (mut c Commands) fetch_param(mut w World, field FieldInfo) ! {
	c.world = w
	w.deferred << c.queue
}

// EntityCommands queues commands for one entity; calls chain.
pub struct EntityCommands {
	queue  &CommandQueue
	world  &World
	entity Entity
}

// id returns the entity, reserved immediately even though it is placed later.
pub fn (ec EntityCommands) id() Entity {
	return ec.entity
}

// spawn reserves an entity and queues its components (a component or a
// bundle).
pub fn (mut c Commands) spawn[T](v T) EntityCommands {
	e := c.world.entities.alloc()
	c.queue.push(mut c.world, .spawn, e, &v) or { panic(err) }
	return EntityCommands{c.queue, c.world, e}
}

// entity returns commands for an existing entity.
pub fn (mut c Commands) entity(e Entity) EntityCommands {
	return EntityCommands{c.queue, c.world, e}
}

// insert queues a component or bundle. Right after `spawn` or another
// `insert` on the same entity it merges into that command.
pub fn (ec EntityCommands) insert[T](v T) EntityCommands {
	mut q := ec.queue
	mut w := ec.world
	q.push(mut w, .insert, ec.entity, &v) or { panic(err) }
	return ec
}

// despawn queues the entity's removal.
pub fn (ec EntityCommands) despawn() {
	mut q := ec.queue
	q.cmds << Command{
		kind:   .despawn
		entity: ec.entity
	}
}

fn (mut q CommandQueue) push[T](mut w World, kind CommandKind, e Entity, v &T) ! {
	parts := w.erase_parts(v)!
	if q.cmds.len > 0 {
		mut last := &q.cmds[q.cmds.len - 1]
		if kind == .insert && last.entity == e && last.kind in [.spawn, .insert] {
			last.merge(parts, voidptr(v))
			return
		}
	}
	mut cmd := Command{
		kind:   kind
		entity: e
		edge:   typeof[T]().idx
	}
	cmd.merge(parts, voidptr(v))
	q.cmds << cmd
}

// merge appends parts (replacing any already queued for the same
// component) and copies their bytes.
fn (mut c Command) merge(parts []BundlePart, src voidptr) {
	mut kept := c.parts.filter(fn [parts] (p BundlePart) bool {
		return !parts.any(it.id == p.id)
	})
	mut size := 0
	for p in kept {
		size += p.size
	}
	for p in parts {
		size += p.size
	}
	data := unsafe { &u8(malloc(if size > 0 { size } else { 1 })) }
	mut at := 0
	mut out := []BundlePart{cap: kept.len + parts.len}
	for p in kept {
		unsafe { vmemcpy(data + at, c.data + p.offset, p.size) }
		out << BundlePart{p.id, at, p.size}
		at += p.size
	}
	for p in parts {
		unsafe { vmemcpy(data + at, &u8(src) + p.offset, p.size) }
		out << BundlePart{p.id, at, p.size}
		at += p.size
	}
	if c.parts.len > 0 {
		// A merged command is a new component set, not the first type's.
		c.edge = no_edge
	}
	c.parts = out
	c.data = data
	c.size = size
}

// apply_commands applies every queued command in order and clears the queues.
pub fn (mut w World) apply_commands() {
	for mut q in w.deferred {
		for cmd in q.cmds {
			match cmd.kind {
				.spawn {
					w.place(cmd.entity, cmd.parts, cmd.data, cmd.edge)
				}
				.insert {
					w.insert_parts(cmd.entity, cmd.parts, cmd.data, cmd.edge) or {}
				}
				.despawn {
					w.despawn(cmd.entity)
				}
			}
		}
		q.cmds.clear()
	}
	w.deferred.clear()
}
