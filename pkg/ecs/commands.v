module ecs

import log

// Commands: deferred world changes (Bevy's system/commands, D10). A system
// queues spawns, inserts, removals and despawns; they are applied at the
// next sync point (T10b), or by `CommandQueue.apply`. Consecutive inserts on
// one entity merge into one command, so `commands.spawn(a).insert(b)` is
// one archetype move. Component bytes are copied into GC-scanned memory
// (D7): a queued component may hold strings or references, which must stay
// visible to the GC while queued. Entity ids are reserved when a spawn is
// queued.

enum CommandKind {
	spawn
	insert
	custom
}

struct Command {
	kind   CommandKind
	entity Entity
mut:
	name      string // the bundle type, for error messages
	parts     []BundlePart
	data      &u8 = unsafe { nil } // the parts' bytes, packed; offsets point into it
	bundle_id int = -1           // the bundle's id while unmerged (edge cache key), else -1
	mode      InsertMode
	try_      bool // a missing entity is ignored
	custom    ?fn (mut w World) !
}

// CommandQueue holds commands until they are applied (Bevy's
// `CommandQueue`).
@[heap]
pub struct CommandQueue {
mut:
	cmds []Command
}

// len returns the number of queued commands.
pub fn (q &CommandQueue) len() int {
	return q.cmds.len
}

// is_empty reports whether no command is queued.
pub fn (q &CommandQueue) is_empty() bool {
	return q.cmds.len == 0
}

// append moves every command of `other` to the end of this queue.
pub fn (mut q CommandQueue) append(mut other CommandQueue) {
	q.cmds << other.cmds
	other.cmds.clear()
}

// apply runs every queued command on `w`, in order, and empties the
// queue. A failing command is passed to the default error handler, which
// panics unless the error's severity is lower (D8).
pub fn (mut q CommandQueue) apply(mut w World) {
	cmds := q.cmds.clone()
	q.cmds.clear()
	for cmd in cmds {
		w.apply_command(cmd) or {
			if w.contains_resource[FallbackErrorHandler]() {
				h := w.resource[FallbackErrorHandler]().handler
				h(err, ErrorContext{
					kind: .command
					name: cmd.name
				})
			} else {
				default_command_error_handler(err, cmd.name)
			}
		}
	}
}

fn (mut w World) apply_command(cmd Command) ! {
	match cmd.kind {
		.spawn {
			info := w.command_bundle(cmd)
			w.entities.check_can_spawn_at(cmd.entity)!
			to := w.insert_target(archetype_id_empty, info)
			w.place(cmd.entity, to)
			fresh := []bool{len: info.parts.len, init: true}
			w.write_parts(cmd.entity, info.parts, cmd.data, fresh)
			w.after_insert(cmd.entity, info)
			w.on_inserted(cmd.entity, info.parts, fresh)
		}
		.insert {
			info := w.command_bundle(cmd)
			w.insert_parts_mode(cmd.entity, info, cmd.data, cmd.mode) or {
				if cmd.try_ {
					return
				}
				return EcsError{
					message: 'Could not insert a bundle (of type `${cmd.name}`) for entity ${cmd.entity}, which does not exist: ${err.msg()}'
				}
			}
		}
		.custom {
			if f := cmd.custom {
				f(mut w)!
			}
		}
	}
}

// command_bundle returns the bundle info of a command: its parts (with
// offsets into the command's packed bytes), keyed for the edge cache by the
// bundle's id while the command holds one bundle (-1 once merged).
fn (mut w World) command_bundle(cmd Command) &BundleInfo {
	mut sorted := cmd.parts.map(it.id)
	sorted.sort()
	return &BundleInfo{
		id:     cmd.bundle_id
		name:   cmd.name
		parts:  cmd.parts
		sorted: sorted
	}
}

// default_command_error_handler is the default handler for commands (D8).
pub fn default_command_error_handler(err IError, command string) {
	if err is EcsError && err.severity != .panic {
		log.warn('Encountered an error in command `${command}`: ${err.msg()}')
		return
	}
	panic('Encountered an error in command `${command}`: ${err.msg()}')
}

fn (mut q CommandQueue) push_bundle(kind CommandKind, e Entity, info &BundleInfo, src voidptr, mode InsertMode, try_ bool) {
	if kind == .insert && q.cmds.len > 0 && mode == .replace && !try_ {
		mut last := &q.cmds[q.cmds.len - 1]
		if last.entity == e && last.kind in [.spawn, .insert] && last.mode == .replace
			&& !last.try_ {
			last.merge(info.parts, src)
			return
		}
	}
	mut cmd := Command{
		kind:      kind
		entity:    e
		name:      info.name
		bundle_id: info.id
		mode:      mode
		try_:      try_
	}
	cmd.merge(info.parts, src)
	cmd.bundle_id = info.id
	q.cmds << cmd
}

fn (mut q CommandQueue) push_custom(name string, f fn (mut w World) !) {
	q.cmds << Command{
		kind:   .custom
		name:   name
		custom: f
	}
}

// merge appends parts (replacing any already queued for the same
// component) and copies their bytes into one scanned block. Each part starts
// on an 8-byte boundary: the collector only finds pointers at aligned
// addresses, so a part packed after, say, a 20-byte component would hide its
// array or string pointers and the collector would free them (T8i-gc).
fn (mut c Command) merge(parts []BundlePart, src voidptr) {
	mut kept := []BundlePart{}
	for p in c.parts {
		if !parts.any(it.id == p.id) {
			kept << p
		}
	}
	mut size := 0
	for p in kept {
		size += align8(p.size)
	}
	for p in parts {
		size += align8(p.size)
	}
	data := unsafe { &u8(malloc(if size > 0 { size } else { 1 })) }
	mut at := 0
	mut out := []BundlePart{cap: kept.len + parts.len}
	for p in kept {
		unsafe { vmemcpy(data + at, c.data + p.offset, p.size) }
		out << BundlePart{p.id, at, p.size}
		at += align8(p.size)
	}
	for p in parts {
		unsafe { vmemcpy(data + at, &u8(src) + p.offset, p.size) }
		out << BundlePart{p.id, at, p.size}
		at += align8(p.size)
	}
	// A merged command no longer matches one bundle's edge cache entry.
	c.bundle_id = -1
	c.parts = out
	c.data = data
}

// align8 rounds `n` up to a multiple of 8.
@[inline]
fn align8(n int) int {
	return (n + 7) & ~7
}

// Commands queues world changes (Bevy's `Commands`). As a system param it
// owns a queue applied at the next sync point; `Commands.new` builds one
// over a queue of your own.
pub struct Commands {
mut:
	queue &CommandQueue = unsafe { nil }
	world &World        = unsafe { nil }
}

// Commands.new returns commands that queue into `queue`, reserving
// entities in `w`.
pub fn Commands.new(mut queue CommandQueue, w &World) Commands {
	return Commands{
		queue: queue
		world: w
	}
}

// system_param marks `Commands` as SystemParam; it is never called.
pub fn (_ Commands) system_param() {}

// init_param creates the system's queue. Commands need no component
// access, but cannot sit beside an exclusive `WorldAccess`.
pub fn (mut c Commands) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	meta.access.require_shared_access('Commands', meta.name)!
	c.queue = &CommandQueue{}
	meta.queues << c.queue
	meta.has_deferred = true
}

// fetch_param points the commands at the world.
pub fn (mut c Commands) fetch_param(mut w World, meta &SystemMeta, field FieldInfo) ! {
	c.world = w
}

fn (mut c Commands) reserve() Entity {
	mut w := unsafe { c.world }
	w.commands_mu.lock()
	defer {
		w.commands_mu.unlock()
	}
	return w.allocator.alloc()
}

// command_bundle_info is `bundle_info` for commands, which parallel systems
// queue concurrently: registering a new bundle or component mutates the
// world's registries.
fn (mut w World) command_bundle_info[K](b &K) &BundleInfo {
	w.commands_mu.lock()
	defer {
		w.commands_mu.unlock()
	}
	return w.bundle_info(b) or { panic(err) }
}

// spawn reserves an entity and queues its components (one component or an
// `@[volery.ecs.Bundle]` struct).
pub fn (mut c Commands) spawn[K](b K) EntityCommands {
	mut w := unsafe { c.world }
	info := w.command_bundle_info(&b)
	e := c.reserve()
	c.queue.push_bundle(.spawn, e, info, &b, .replace, false)
	return EntityCommands{
		queue:  c.queue
		world:  c.world
		entity: e
	}
}

// spawn_batch spawns one entity per bundle (Bevy's
// `Commands::spawn_batch`); the entities are reserved now, in order.
pub fn (mut c Commands) spawn_batch[K](bundles []K) {
	for b in bundles {
		c.spawn(b)
	}
}

// spawn_empty reserves an entity and queues it with no components.
pub fn (mut c Commands) spawn_empty() EntityCommands {
	e := c.reserve()
	c.queue.cmds << Command{
		kind:   .spawn
		entity: e
		name:   'empty'
	}
	return EntityCommands{
		queue:  c.queue
		world:  c.world
		entity: e
	}
}

// entity returns commands for an existing entity.
pub fn (mut c Commands) entity(e Entity) EntityCommands {
	return EntityCommands{
		queue:  c.queue
		world:  c.world
		entity: e
	}
}

// queue queues a custom command: a function run on the world when the
// queue is applied.
pub fn (mut c Commands) queue(f fn (mut w World) !) {
	c.queue.push_custom('custom', f)
}

// insert_resource queues inserting or replacing resource `H`.
pub fn (mut c Commands) insert_resource[H](value H) {
	c.queue.push_custom('insert_resource', fn [value] [H](mut w World) ! {
		w.insert_resource(value)
	})
}

// insert_resource_if_neq queues inserting resource `H`, or replacing it
// only when the new value differs (so an equal value is not marked
// changed).
pub fn (mut c Commands) insert_resource_if_neq[H](value H) {
	c.queue.push_custom('insert_resource_if_neq', fn [value] [H](mut w World) ! {
		if mut r := w.get_resource_mut[H]() {
			r.set_if_neq(value)
		} else {
			w.insert_resource(value)
		}
	})
}

// init_resource queues `init_resource[H]`.
pub fn (mut c Commands) init_resource[H]() {
	c.queue.push_custom('init_resource', fn [H](mut w World) ! {
		w.init_resource[H]()
	})
}

// remove_resource queues removing resource `H`.
pub fn (mut c Commands) remove_resource[H]() {
	c.queue.push_custom('remove_resource', fn [H](mut w World) ! {
		w.remove_resource[H]()
	})
}

// despawn_all queues despawning every entity matching filter struct `Q`.
pub fn (mut c Commands) despawn_all[Q]() {
	c.queue.push_custom('despawn_all', fn [Q](mut w World) ! {
		w.despawn_all[Q]()
	})
}

// despawn_all_where queues despawning every entity matching `Q` for which
// `cond` returns true.
pub fn (mut c Commands) despawn_all_where[Q](cond fn (Q) bool) {
	c.queue.push_custom('despawn_all_where', fn [cond] [Q](mut w World) ! {
		w.despawn_all_where[Q](cond)
	})
}

// EntityCommands queues commands for one entity; calls chain.
pub struct EntityCommands {
mut:
	queue  &CommandQueue
	world  &World
	entity Entity
}

// commands returns the `Commands` the entity commands queue into.
pub fn (ec EntityCommands) commands() Commands {
	return Commands{
		queue: ec.queue
		world: ec.world
	}
}

// world_ref returns the world the commands read from (for building other
// `Commands` over a queue of your own).
pub fn (c &Commands) world_ref() &World {
	return c.world
}

// append moves every command of `q` into these commands (Bevy's
// `Commands::append`).
pub fn (mut c Commands) append(mut q CommandQueue) {
	c.queue.append(mut q)
}

// id returns the entity (reserved immediately for a queued spawn).
pub fn (ec EntityCommands) id() Entity {
	return ec.entity
}

fn (ec EntityCommands) push[K](b K, mode InsertMode, try_ bool) EntityCommands {
	mut w := unsafe { ec.world }
	info := w.command_bundle_info(&b)
	mut q := ec.queue
	q.push_bundle(.insert, ec.entity, info, &b, mode, try_)
	return ec
}

// insert queues adding or replacing a component or bundle; right after
// `spawn` or another `insert` on the same entity it merges into that
// command. A missing entity is an error for the handler.
pub fn (ec EntityCommands) insert[K](b K) EntityCommands {
	return ec.push(b, .replace, false)
}

// try_insert is `insert` that ignores a missing entity.
pub fn (ec EntityCommands) try_insert[K](b K) EntityCommands {
	return ec.push(b, .replace, true)
}

// insert_if queues `insert` when `cond` returns true (checked now).
pub fn (ec EntityCommands) insert_if[K](b K, cond fn () bool) EntityCommands {
	if cond() {
		return ec.push(b, .replace, false)
	}
	return ec
}

// try_insert_if is `insert_if` that ignores a missing entity.
pub fn (ec EntityCommands) try_insert_if[K](b K, cond fn () bool) EntityCommands {
	if cond() {
		return ec.push(b, .replace, true)
	}
	return ec
}

// insert_if_new queues adding the components of `b` the entity lacks.
pub fn (ec EntityCommands) insert_if_new[K](b K) EntityCommands {
	return ec.push(b, .keep, false)
}

// try_insert_if_new is `insert_if_new` that ignores a missing entity.
pub fn (ec EntityCommands) try_insert_if_new[K](b K) EntityCommands {
	return ec.push(b, .keep, true)
}

// insert_if_new_and queues `insert_if_new` when `cond` returns true.
pub fn (ec EntityCommands) insert_if_new_and[K](b K, cond fn () bool) EntityCommands {
	if cond() {
		return ec.push(b, .keep, false)
	}
	return ec
}

// try_insert_if_new_and is `insert_if_new_and` that ignores a missing
// entity.
pub fn (ec EntityCommands) try_insert_if_new_and[K](b K, cond fn () bool) EntityCommands {
	if cond() {
		return ec.push(b, .keep, true)
	}
	return ec
}

// insert_if_neq queues inserting component `v`, or replacing the entity's
// `K` only when it differs (so an equal value is not marked changed).
pub fn (ec EntityCommands) insert_if_neq[K](v K) EntityCommands {
	e := ec.entity
	mut q := ec.queue
	q.push_custom('insert_if_neq', fn [e, v] [K](mut w World) ! {
		if mut m := w.get_mut[K](e) {
			m.set_if_neq(v)
		} else {
			w.insert(e, v)!
		}
	})
	return ec
}

// remove queues removing the components of `K` the entity has.
pub fn (ec EntityCommands) remove[K]() EntityCommands {
	e := ec.entity
	mut q := ec.queue
	q.push_custom('remove', fn [e] [K](mut w World) ! {
		w.remove[K](e)!
	})
	return ec
}

// try_remove is `remove` that ignores a missing entity.
pub fn (ec EntityCommands) try_remove[K]() EntityCommands {
	e := ec.entity
	mut q := ec.queue
	q.push_custom('try_remove', fn [e] [K](mut w World) ! {
		w.remove[K](e) or {}
	})
	return ec
}

// remove_by_id queues removing component `id`.
pub fn (ec EntityCommands) remove_by_id(id ComponentId) EntityCommands {
	e := ec.entity
	mut q := ec.queue
	q.push_custom('remove_by_id', fn [e, id] (mut w World) ! {
		w.remove_ids(e, [id])!
	})
	return ec
}

// despawn queues despawning the entity; a missing entity is logged as a
// warning (Bevy's despawn command warns).
pub fn (ec EntityCommands) despawn() {
	e := ec.entity
	mut q := ec.queue
	q.push_custom('despawn', fn [e] (mut w World) ! {
		w.despawn(e)
	})
}

// queue queues a custom command for this entity.
pub fn (ec EntityCommands) queue(f fn (e Entity, mut w World) !) EntityCommands {
	e := ec.entity
	mut q := ec.queue
	q.push_custom('entity_queue', fn [e, f] (mut w World) ! {
		f(e, mut w)!
	})
	return ec
}

// entry returns an entry for the entity's `K` (Bevy's `entry`), to insert
// it when missing or modify it when present.
pub fn (ec EntityCommands) entry[K]() EntityEntryCommands[K] {
	return EntityEntryCommands[K]{
		ec: ec
	}
}

// EntityEntryCommands queues commands on one component of one entity.
pub struct EntityEntryCommands[K] {
	ec EntityCommands
}

// entity returns the entity's commands.
pub fn (en EntityEntryCommands[K]) entity() EntityCommands {
	return en.ec
}

// and_modify queues `f` on the component when the entity has it.
pub fn (en EntityEntryCommands[K]) and_modify(f fn (mut v Mut[K])) EntityEntryCommands[K] {
	e := en.ec.entity
	mut q := en.ec.queue
	q.push_custom('entry.and_modify', fn [e, f] [K](mut w World) ! {
		if mut m := w.get_mut[K](e) {
			f(mut m)
		}
	})
	return en
}

// or_insert queues inserting `v` when the entity lacks the component.
pub fn (en EntityEntryCommands[K]) or_insert(v K) EntityEntryCommands[K] {
	en.ec.insert_if_new(v)
	return en
}

// or_insert_with queues inserting `f()` when the entity lacks the
// component.
pub fn (en EntityEntryCommands[K]) or_insert_with(f fn () K) EntityEntryCommands[K] {
	e := en.ec.entity
	mut q := en.ec.queue
	q.push_custom('entry.or_insert_with', fn [e, f] [K](mut w World) ! {
		if w.get[K](e) == none {
			w.insert(e, f())!
		}
	})
	return en
}

// or_default queues inserting `K{}` when the entity lacks the component.
pub fn (en EntityEntryCommands[K]) or_default() EntityEntryCommands[K] {
	en.ec.insert_if_new(K{})
	return en
}

// or_from_world queues inserting a value built with `K`'s `from_world`
// method when the entity lacks the component.
pub fn (en EntityEntryCommands[K]) or_from_world() EntityEntryCommands[K] {
	e := en.ec.entity
	mut q := en.ec.queue
	q.push_custom('entry.or_from_world', fn [e] [K](mut w World) ! {
		if w.get[K](e) == none {
			mut v := K{}
			init_local(mut v, mut w)
			w.insert(e, v)!
		}
	})
	return en
}

// commands returns commands over the world's own queue (Bevy's
// `World::commands`); apply them with `flush_commands`.
pub fn (mut w World) commands() Commands {
	return Commands.new(mut w.command_queue, w)
}

// flush_commands applies the commands queued through `commands()` (Bevy's
// `flush_commands`).
pub fn (mut w World) flush_commands() {
	mut q := w.command_queue
	q.apply(mut w)
}

// flush is `flush_commands` (Bevy's `World::flush` also flushes reserved
// entities, which Volery spawns when their commands apply).
pub fn (mut w World) flush() {
	w.flush_commands()
}
