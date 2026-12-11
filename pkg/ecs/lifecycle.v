module ecs

import volery.pkg.reflect

// Component lifecycle: hooks, required components, removal tracking
// (Bevy's `component/hooks`, `component/required.rs`,
// `lifecycle.rs` `RemovedComponents`).
//
// Hooks are methods on the component, found at compile time when the type
// is registered:
//
//	fn (p &Player) on_add(mut w ecs.DeferredWorld, ctx ecs.HookContext) { … }
//
// (`on_add`, `on_insert`, `on_discard`, `on_remove`, `on_despawn`), or
// closures set with `world.register_component_hooks[T]()`. Hooks run
// before observers on add and insert, after them on discard, remove and
// despawn. Structural changes from a hook go through
// `DeferredWorld.commands()` and are applied when the world operation that
// ran the hook ends.

// HookContext is what a hook knows about its trigger.
pub struct HookContext {
pub:
	entity       Entity
	component_id ComponentId
}

// HookFn is a component hook.
pub type HookFn = fn (mut w DeferredWorld, ctx HookContext)

// ComponentHooks holds a component's hooks.
pub struct ComponentHooks {
pub mut:
	on_add     ?HookFn
	on_insert  ?HookFn
	on_discard ?HookFn
	on_remove  ?HookFn
	on_despawn ?HookFn
}

fn (h &ComponentHooks) any() bool {
	return h.on_add != none || h.on_insert != none || h.on_discard != none
		|| h.on_remove != none || h.on_despawn != none
}

// LifecycleKind is a component lifecycle event (Bevy's `Add`, `Insert`,
// `Discard`, `Remove`, `Despawn`).
pub enum LifecycleKind {
	add
	insert
	discard
	remove
	despawn
}

// component_hooks finds `K`'s hook methods.
fn component_hooks[K]() ComponentHooks {
	mut h := ComponentHooks{}
	$for m in K.methods {
		$if m.name == 'on_add' {
			h.on_add = fn [K](mut dw DeferredWorld, ctx HookContext) {
				if p := dw.world.get_by_id(ctx.entity, ctx.component_id) {
					mut c := unsafe { &K(p) }
					c.on_add(mut dw, ctx)
				}
			}
		} $else $if m.name == 'on_insert' {
			h.on_insert = fn [K](mut dw DeferredWorld, ctx HookContext) {
				if p := dw.world.get_by_id(ctx.entity, ctx.component_id) {
					mut c := unsafe { &K(p) }
					c.on_insert(mut dw, ctx)
				}
			}
		} $else $if m.name == 'on_discard' {
			h.on_discard = fn [K](mut dw DeferredWorld, ctx HookContext) {
				if p := dw.world.get_by_id(ctx.entity, ctx.component_id) {
					mut c := unsafe { &K(p) }
					c.on_discard(mut dw, ctx)
				}
			}
		} $else $if m.name == 'on_remove' {
			h.on_remove = fn [K](mut dw DeferredWorld, ctx HookContext) {
				if p := dw.world.get_by_id(ctx.entity, ctx.component_id) {
					mut c := unsafe { &K(p) }
					c.on_remove(mut dw, ctx)
				}
			}
		} $else $if m.name == 'on_despawn' {
			h.on_despawn = fn [K](mut dw DeferredWorld, ctx HookContext) {
				if p := dw.world.get_by_id(ctx.entity, ctx.component_id) {
					mut c := unsafe { &K(p) }
					c.on_despawn(mut dw, ctx)
				}
			}
		}
	}
	add_relationship_hooks[K](mut h)
	return h
}

// register_component_hooks returns `K`'s hooks for setting closures
// (Bevy's `World::register_component_hooks`).
pub fn (mut w World) register_component_hooks[K]() &ComponentHooks {
	id := w.components.register_with(typeof[K]().idx, component_descriptor[K])
	return &w.components.infos[id].hooks
}

// Required is one required component: its type, how to register it and the
// value to insert. Registration and insertion are not generic: the type's
// index and `component_descriptor` function register it, and the value is
// inserted by component id, so a required type costs no function of its own.
// No closures either: `required()` runs on every insert of the requiring
// component, and on wasm32 each live closure holds one slot of a fixed pool.
pub struct Required {
pub:
	name       string
	type_idx   int
	descriptor fn () ComponentDescriptor @[required]
	value      voidptr
	// bundle_insert_fn is set when the required type is marked
	// `@[volery.ecs.Bundle]`: its value is then inserted as a bundle.
	bundle_insert_fn fn (mut w World, e Entity, value voidptr) ! = unsafe { nil }
	// check_fn is set in debug and test builds: the forgotten-bundle warning.
	check_fn fn (mut w World, value voidptr) = unsafe { nil }
}

// id registers the required component and returns its id.
pub fn (r Required) id(mut w World) ComponentId {
	return w.components.register_with(r.type_idx, r.descriptor)
}

// insert inserts the required component's value into `e`.
pub fn (r Required) insert(mut w World, e Entity) ! {
	r.insert_as(mut w, e, r.id(mut w))!
}

// insert_as is `insert` for a caller that already has the component's `id`.
fn (r Required) insert_as(mut w World, e Entity, id ComponentId) ! {
	if r.bundle_insert_fn != unsafe { nil } {
		r.bundle_insert_fn(mut w, e, r.value)!
		return
	}
	if r.check_fn != unsafe { nil } {
		r.check_fn(mut w, r.value)
	}
	w.insert_parts(e, w.component_bundle_info(id), r.value)!
}

fn required_bundle_insert[T](mut w World, e Entity, value voidptr) ! {
	w.insert(e, unsafe { *&T(value) })!
}

fn required_check[T](mut w World, value voidptr) {
	w.warn_unmarked_bundle(unsafe { &T(value) })
}

// require names a required component with the value to insert (Bevy's
// `#[require(T = value)]`):
//
//	fn (p Player) required() []ecs.Required {
//		return [ecs.require(Transform{}), ecs.require(Health{100})]
//	}
pub fn require[T](v T) Required {
	value := &T{
		...v
	}
	$for a in T.attributes {
		// Matched by type and by name; see is_bundle.
		$if a is Bundle {
			return Required{
				name:             T.name
				type_idx:         typeof[T]().idx
				descriptor:       component_descriptor[T]
				value:            value
				bundle_insert_fn: required_bundle_insert[T]
			}
		} $else $if a.name == 'Bundle' {
			return Required{
				name:             T.name
				type_idx:         typeof[T]().idx
				descriptor:       component_descriptor[T]
				value:            value
				bundle_insert_fn: required_bundle_insert[T]
			}
		}
	}
	$if debug || test {
		return Required{
			name:       T.name
			type_idx:   typeof[T]().idx
			descriptor: component_descriptor[T]
			value:      value
			check_fn:   required_check[T]
		}
	} $else {
		return Required{
			name:       T.name
			type_idx:   typeof[T]().idx
			descriptor: component_descriptor[T]
			value:      value
		}
	}
}

fn required_of[K]() ?fn () []Required {
	$for m in K.methods {
		$if m.name == 'required' {
			return fn [K]() []Required {
				return K{}.required()
			}
		}
	}
	return none
}

// required_components returns the components `id` requires, directly.
fn (mut w World) required_components(id ComponentId) []Required {
	f := w.components.infos[id].required_fn or { return [] }
	return f()
}

// insert_required inserts the components that the newly added `ids`
// require and `e` lacks, recursively (each insert runs its own required
// components and hooks). Components given explicitly win, since only
// missing ones are added.
fn (mut w World) insert_required(e Entity, ids []ComponentId) {
	for id in ids {
		if w.components.infos[id].required_fn == none {
			continue
		}
		for r in w.required_components(id) {
			rid := r.id(mut w)
			if w.get_by_id(e, rid) == none {
				r.insert_as(mut w, e, rid) or {}
			}
		}
	}
}

// DeferredWorld is the world as a hook or observer sees it (Bevy's
// `DeferredWorld`): components and resources can be read and changed, but
// structural changes go through `commands()`.
pub struct DeferredWorld {
mut:
	world &World
}

// commands returns commands applied when the triggering operation ends.
pub fn (mut dw DeferredWorld) commands() Commands {
	return Commands.new(mut dw.world.hook_queue, dw.world)
}

// world returns the world for reading.
pub fn (dw &DeferredWorld) world() &World {
	return dw.world
}

// get returns `e`'s `K`.
pub fn (dw &DeferredWorld) get[K](e Entity) ?&K {
	return dw.world.get[K](e)
}

// get_mut returns `e`'s `K` for writing.
pub fn (mut dw DeferredWorld) get_mut[K](e Entity) ?Mut[K] {
	return dw.world.get_mut[K](e)
}

// resource returns resource `H`.
pub fn (dw &DeferredWorld) resource[H]() &H {
	return dw.world.resource[H]()
}

// resource_mut returns resource `H` for writing.
pub fn (mut dw DeferredWorld) resource_mut[H]() Mut[H] {
	return dw.world.resource_mut[H]()
}

// contains_resource reports whether resource `H` exists.
pub fn (dw &DeferredWorld) contains_resource[H]() bool {
	return dw.world.contains_resource[H]()
}

// lifecycle runs the hooks (and, from T6, the observers) of `kind` for
// components `ids` of `e`: hooks first on add and insert, observers first
// on discard, remove and despawn.
fn (mut w World) lifecycle(kind LifecycleKind, e Entity, ids []ComponentId) {
	if kind in [.discard, .remove, .despawn] {
		w.trigger_lifecycle_observers(kind, e, ids)
	}
	{
		mut dw := DeferredWorld{
			world: unsafe { w }
		}
		for id in ids {
			// Insert/discard bracket structural replacement; remove must
			// not release the same claim twice.
			if kind == .discard {
				w.release_component_claims(e, [id])
			} else if kind == .remove {
				if detach := w.components.infos[id].reference_source_removed {
					if value := w.get_by_id(e, id) {
						w.invalidate_reference_source(detach(value, mut dw))
					}
				}
			} else if kind == .insert {
				if source := w.components.infos[id].reference_source {
					if value := w.get_by_id(e, id) {
						w.refresh_component_claims(source(value, mut dw))
					}
				}
				// An Add observer may already have replaced this value.
				w.release_component_claims(e, [id])
				if visit := w.components.infos[id].references {
					if value := w.get_by_id(e, id) {
						claims := component_claims(visit, value, mut dw)
						if claims.len > 0 {
							w.components.infos[id].reference_claims[e.to_bits()] = claims
						}
					}
				}
			}
			h := w.components.infos[id].hooks
			f := match kind {
				.add { h.on_add }
				.insert { h.on_insert }
				.discard { h.on_discard }
				.remove { h.on_remove }
				.despawn { h.on_despawn }
			}
			if hook := f {
				hook(mut dw, HookContext{e, id})
			}
		}
	}
	if kind in [.add, .insert] {
		w.trigger_lifecycle_observers(kind, e, ids)
	}
}

// flush_hook_commands applies commands queued by hooks and observers, once
// the outermost world operation ends.
fn (mut w World) flush_hook_commands() {
	if w.flushing || w.hook_queue.is_empty() {
		return
	}
	w.flushing = true
	for !w.hook_queue.is_empty() {
		w.hook_queue.apply(mut w)
	}
	w.flushing = false
}

// on_inserted runs after a bundle's values were written to `e`: required
// components of the added ones, then `add` hooks for added ones and
// `insert` hooks for every written one.
fn (mut w World) on_inserted(e Entity, parts []BundlePart, fresh []bool) {
	mut added := []ComponentId{}
	mut written := []ComponentId{cap: parts.len}
	for i, p in parts {
		written << p.id
		if fresh[i] {
			added << p.id
		}
	}
	w.insert_required(e, added)
	w.lifecycle(.add, e, added)
	w.lifecycle(.insert, e, written)
	w.flush_hook_commands()
}

// on_removing runs before components `ids` leave `e`: `discard` then
// `remove`, and records the removals.
fn (mut w World) on_removing(e Entity, ids []ComponentId, despawn bool) {
	if despawn {
		w.lifecycle(.despawn, e, ids)
	}
	w.lifecycle(.discard, e, ids)
	w.lifecycle(.remove, e, ids)
	for id in ids {
		w.removed.record(id, e)
	}
}

// Removal observers can add more components the outer operation will drop.
// Process newly encountered ids, but never retrigger a reinserted trigger id.
fn (mut w World) reconcile_removing(e Entity, initial []ComponentId, targets []ComponentId, despawn bool) ! {
	mut processed := initial.clone()
	for {
		loc := w.entities.get_spawned(e)!
		current := w.archetypes.get(loc.archetype_id).components
		additional := current.filter(!processed.contains(it) && (despawn || targets.contains(it)))
		if additional.len == 0 {
			return
		}
		processed << additional
		w.on_removing(e, additional, despawn)
	}
}

// RemovedBuffer holds the entities that lost one component, in two
// frames (Bevy's `RemovedComponentMessages`, double-buffered).
struct RemovedBuffer {
mut:
	start u64 // sequence number of prev[0]
	prev  []Entity
	cur   []Entity
}

// RemovedTracker holds removals per component.
struct RemovedTracker {
mut:
	bufs map[ComponentId]RemovedBuffer
}

fn (mut t RemovedTracker) record(id ComponentId, e Entity) {
	mut b := t.bufs[id] or { RemovedBuffer{} }
	b.cur << e
	t.bufs[id] = b
}

// clear_removed ends a frame for removal detection: removals older than
// one frame are dropped (part of `clear_trackers`).
fn (mut w World) clear_removed() {
	for id, mut b in w.removed.bufs {
		b.start += u64(b.prev.len)
		b.prev = b.cur
		b.cur = []Entity{}
		w.removed.bufs[id] = b
	}
}

// removed returns the entities that lost component `K` in this frame and
// the previous one (Bevy's `World::removed`).
pub fn (w &World) removed[K]() []Entity {
	id := w.components.component_id[K]() or { return [] }
	b := w.removed.bufs[id] or { return [] }
	mut out := b.prev.clone()
	out << b.cur
	return out
}

// RemovedComponents reads the entities that lost component `K` since the
// system last read it (Bevy's `RemovedComponents<T>`).
pub struct RemovedComponents[K] {
mut:
	world &World = unsafe { nil }
	id    ComponentId
	seen  u64
}

// system_param marks `RemovedComponents` as SystemParam; it is never called.
pub fn (_ RemovedComponents[K]) system_param() {}

// init_param registers `K`.
pub fn (mut r RemovedComponents[K]) init_param(mut w World, mut _ SystemMeta, _ FieldInfo) ! {
	r.id = w.components.register_with(typeof[K]().idx, component_descriptor[K])
}

// fetch_param keeps the world for `read`.
pub fn (mut r RemovedComponents[K]) fetch_param(mut w World, _ &SystemMeta, _ FieldInfo) ! {
	r.world = w
}

// read returns the unread removals and marks them read.
pub fn (mut r RemovedComponents[K]) read() []Entity {
	b := r.world.removed.bufs[r.id] or { return [] }
	end := b.start + u64(b.prev.len + b.cur.len)
	mut from := r.seen
	if from < b.start {
		from = b.start
	}
	mut out := []Entity{}
	for s in from .. end {
		i := int(s - b.start)
		out << if i < b.prev.len { b.prev[i] } else { b.cur[i - b.prev.len] }
	}
	r.seen = end
	return out
}

// is_empty reports whether there are unread removals.
pub fn (r &RemovedComponents[K]) is_empty() bool {
	b := r.world.removed.bufs[r.id] or { return true }
	return b.start + u64(b.prev.len + b.cur.len) <= r.seen
}

// modify_component changes `e`'s `K` with `f`, running its `discard` and
// `insert` hooks and observers around the change; it is how immutable
// components change in place (Bevy's `World::modify_component`).
pub fn (mut w World) modify_component[K](e Entity, f fn (mut v K)) ! {
	id := w.components.component_id[K]() or { return error('ecs: ${K.name} is not registered') }
	p := w.get_by_id(e, id) or { return error('ecs: ${e} has no ${K.name}') }
	w.lifecycle(.discard, e, [id])
	mut v := unsafe { &K(p) }
	f(mut v)
	if added, changed := w.tick_ptrs(e, id) {
		_ = added
		unsafe {
			*changed = w.change_tick
		}
	}
	w.lifecycle(.insert, e, [id])
	w.flush_hook_commands()
}

// Name is a name for an entity (Bevy's `Name`), shown in debug output.
// It serialises as a bare string, as in Bevy's scenes.
pub struct Name {
pub:
	name string
}

// Name.new returns a name.
pub fn Name.new(name string) Name {
	return Name{name}
}

// str returns the name.
pub fn (n Name) str() string {
	return n.name
}

// as_str returns the name.
pub fn (n &Name) as_str() string {
	return n.name
}

// to_ron writes the name as a string.
pub fn (n Name) to_ron() reflect.Value {
	return reflect.str_value(n.name)
}

// from_ron reads the name from a string.
pub fn (mut n Name) from_ron(v reflect.Value) ! {
	n = Name{v.text}
}
