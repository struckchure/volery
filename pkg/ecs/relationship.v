module ecs

// Relationships (Bevy's `relationship/` and `hierarchy.rs`).
//
// A relationship is a component on the source entity holding the target
// entity (`ChildOf { parent }`); its target component on the target entity
// lists the sources (`Children { entities }`). The two are paired by
// methods returning each other's zero value:
//
//	struct Likes { target Entity }
//	fn (l Likes) relationship_target() LikedBy { return LikedBy{} }
//	struct LikedBy { entities []Entity }
//	fn (l LikedBy) relationship() Likes { return Likes{} }
//	fn (l LikedBy) linked_spawn() bool { return false } // optional
//
// The relationship's first `Entity` field is the target; the target
// component's first `[]Entity` field holds the sources. Hooks keep both
// sides in sync, as Bevy's do: inserting or replacing the relationship
// updates the target's list (creating the target component when needed),
// removing it updates the list (removing the target component when it
// empties), and despawning a target with `linked_spawn` despawns its
// sources.

// ChildOf makes its entity a child of `parent` (Bevy's `ChildOf`).
pub struct ChildOf {
pub:
	parent Entity
}

// relationship_target pairs `ChildOf` with `Children`.
pub fn (c ChildOf) relationship_target() Children {
	return Children{}
}

// Children lists an entity's children, in insertion order (Bevy's
// `Children`). Despawning the parent despawns them.
pub struct Children {
pub mut:
	entities []Entity
}

// relationship pairs `Children` with `ChildOf`.
pub fn (c Children) relationship() ChildOf {
	return ChildOf{}
}

// linked_spawn makes despawning a parent despawn its children.
pub fn (c Children) linked_spawn() bool {
	return true
}

// len is the number of children.
pub fn (c &Children) len() int {
	return c.entities.len
}

// first returns the first child.
pub fn (c &Children) first() ?Entity {
	if c.entities.len == 0 {
		return none
	}
	return c.entities[0]
}

fn relation_target[R](r &R) Entity {
	$for f in R.fields {
		$if f.typ is Entity {
			return r.$(f.name)
		}
	}
	return entity_placeholder
}

fn target_sources[T](t &T) []Entity {
	$for f in T.fields {
		$if f.typ is []Entity {
			return t.$(f.name)
		}
	}
	return []
}

fn set_target_sources[T](mut t T, list []Entity) {
	$for f in T.fields {
		$if f.typ is []Entity {
			t.$(f.name) = list
		}
	}
}

fn new_target[T](list []Entity) T {
	mut t := T{}
	set_target_sources(mut t, list)
	return t
}

// relationship_hooks returns the hooks of relationship `R` with target
// `T`.
fn relationship_hooks[R, T](_ T) (HookFn, HookFn) {
	on_insert := fn [R, T](mut dw DeferredWorld, ctx HookContext) {
		r := dw.world.get[R](ctx.entity) or { return }
		target := relation_target(r)
		source := ctx.entity
		mut c := dw.commands()
		if target == source || !dw.world.contains(target) {
			msg := if target == source {
				'${R.name}(${target}) relationship on entity ${source} targets itself; the relationship is removed'
			} else {
				'${R.name} relationship on entity ${source} targets ${target}, which does not exist; the relationship is removed'
			}
			logger.warn(msg)
			c.entity(source).try_remove[R]()
			return
		}
		c.queue_command(RelationAdd[R, T]{source, target})
	}
	on_discard := fn [R, T](mut dw DeferredWorld, ctx HookContext) {
		r := dw.world.get[R](ctx.entity) or { return }
		target := relation_target(r)
		source := ctx.entity
		mut c := dw.commands()
		c.queue_command(RelationDrop[R, T]{source, target})
	}
	return on_insert, on_discard
}

// RelationAdd adds `source` to `target`'s relationship target `T`
// (commands are records, not closures: see commands.v).
struct RelationAdd[R, T] {
	source Entity
	target Entity
}

fn (c RelationAdd[R, T]) apply(mut w World) ! {
	source, target := c.source, c.target
	if !w.contains(target) {
		return
	}
	id := w.components.register_with(typeof[T]().idx, component_descriptor[T])
	if p := w.get_by_id(target, id) {
		mut t := unsafe { &T(p) }
		mut list := target_sources(t)
		if source !in list {
			list << source
			set_target_sources(mut t, list)
		}
		if _, changed := w.tick_ptrs(target, id) {
			unsafe {
				*changed = w.change_tick
			}
		}
	} else {
		w.insert(target, new_target[T]([source]))!
	}
}

// RelationDrop removes `source` from `target`'s relationship target `T`.
struct RelationDrop[R, T] {
	source Entity
	target Entity
}

fn (c RelationDrop[R, T]) apply(mut w World) ! {
	source, target := c.source, c.target
	id := w.components.register_with(typeof[T]().idx, component_descriptor[T])
	p := w.get_by_id(target, id) or { return }
	mut t := unsafe { &T(p) }
	list := target_sources(t).filter(it != source)
	if list.len == 0 {
		// Store the empty list first: the target's removal hook must not
		// see `source`, which may already relate to `target` again
		// (removed and re-inserted in one batch of commands; Bevy's
		// collection is empty when the target goes).
		set_target_sources(mut t, list)
		w.remove[T](target) or {}
	} else {
		set_target_sources(mut t, list)
	}
}

// target_hooks returns the despawn and remove hooks of target `T` whose
// relationship is `R`.
fn target_hooks[T, R](_ R, linked bool) (HookFn, HookFn) {
	on_despawn := fn [linked] [T, R](mut dw DeferredWorld, ctx HookContext) {
		t := dw.world.get[T](ctx.entity) or { return }
		sources := target_sources(t).clone()
		mut c := dw.commands()
		for s in sources {
			if linked {
				c.queue_command(DespawnIfAlive{s})
			}
		}
	}
	on_remove := fn [linked] [T, R](mut dw DeferredWorld, ctx HookContext) {
		t := dw.world.get[T](ctx.entity) or { return }
		sources := target_sources(t).clone()
		target := ctx.entity
		mut c := dw.commands()
		for s in sources {
			c.queue_command(RelationRemoveSource[R]{s, target})
		}
	}
	return on_despawn, on_remove
}

struct DespawnIfAlive {
	e Entity
}

fn (c DespawnIfAlive) apply(mut w World) ! {
	if w.contains(c.e) {
		w.despawn(c.e)
	}
}

// RelationRemoveSource removes `source`'s relationship `R` if it still
// targets `target`.
struct RelationRemoveSource[R] {
	source Entity
	target Entity
}

fn (c RelationRemoveSource[R]) apply(mut w World) ! {
	if r := w.get[R](c.source) {
		if relation_target(r) == c.target {
			w.remove[R](c.source) or {}
		}
	}
}

// add_relationship_hooks wires relationship and target hooks into `h`
// when `K` declares `relationship_target()` or `relationship()`.
fn add_relationship_hooks[K](mut h ComponentHooks) {
	$for m in K.methods {
		$if m.name == 'relationship_target' {
			ins, dis := relationship_hooks[K](K{}.relationship_target())
			h.on_insert = chain_hooks(ins, h.on_insert)
			h.on_discard = chain_hooks(dis, h.on_discard)
		} $else $if m.name == 'relationship' {
			mut linked := false
			$for m2 in K.methods {
				$if m2.name == 'linked_spawn' {
					linked = K{}.linked_spawn()
				}
			}
			des, rem := target_hooks[K](K{}.relationship(), linked)
			h.on_despawn = chain_hooks(des, h.on_despawn)
			h.on_remove = chain_hooks(rem, h.on_remove)
		}
	}
}

fn chain_hooks(first HookFn, second ?HookFn) HookFn {
	if s := second {
		return fn [first, s] (mut dw DeferredWorld, ctx HookContext) {
			first(mut dw, ctx)
			s(mut dw, ctx)
		}
	}
	return first
}

// Hierarchy helpers.

fn hierarchy_parent(w &World, e Entity) ?Entity {
	return w.get[ChildOf](e)?.parent
}

// add_child makes `child` a child of the entity.
pub fn (em EntityWorldMut) add_child(child Entity) EntityWorldMut {
	mut w := unsafe { em.world }
	w.insert(child, ChildOf{em.entity}) or { panic(err) }
	return em
}

// add_children makes `children` children of the entity, in order.
pub fn (em EntityWorldMut) add_children(children []Entity) EntityWorldMut {
	mut w := unsafe { em.world }
	for c in children {
		w.insert(c, ChildOf{em.entity}) or { panic(err) }
	}
	return em
}

// with_child spawns `b` as a child of the entity.
pub fn (em EntityWorldMut) with_child[K](b K) EntityWorldMut {
	mut w := unsafe { em.world }
	c := w.spawn(b)
	w.insert(c, ChildOf{em.entity}) or { panic(err) }
	return em
}

// ChildSpawner spawns children of one entity (Bevy's
// `ChildSpawnerCommands` / `RelatedSpawner`).
pub struct ChildSpawner {
mut:
	world  &World = unsafe { nil }
	cmds   Commands
	parent Entity
	queued bool
}

// spawn spawns `b` as a child and returns it.
pub fn (mut s ChildSpawner) spawn[K](b K) Entity {
	if s.queued {
		return s.cmds.spawn(b).insert(ChildOf{s.parent}).id()
	}
	mut w := s.world
	c := w.spawn(b)
	w.insert(c, ChildOf{s.parent}) or { panic(err) }
	return c
}

// parent returns the entity the children belong to.
pub fn (s &ChildSpawner) parent() Entity {
	return s.parent
}

// with_children spawns children through `f` (Bevy's `with_children`;
// children come through a closure because V has no `children![]`, D10).
pub fn (em EntityWorldMut) with_children(f fn (mut s ChildSpawner)) EntityWorldMut {
	mut s := ChildSpawner{
		world:  em.world
		parent: em.entity
	}
	f(mut s)
	return em
}

// remove_children detaches `children` from the entity.
pub fn (em EntityWorldMut) remove_children(children []Entity) EntityWorldMut {
	mut w := unsafe { em.world }
	for c in children {
		if p := w.get[ChildOf](c) {
			if p.parent == em.entity {
				w.remove[ChildOf](c) or {}
			}
		}
	}
	return em
}

// despawn_children despawns the entity's children (Bevy's
// `despawn_related::<Children>`).
pub fn (em EntityWorldMut) despawn_children() EntityWorldMut {
	mut w := unsafe { em.world }
	if ch := w.get[Children](em.entity) {
		for c in ch.entities.clone() {
			w.despawn(c)
		}
	}
	return em
}

// add_child queues making `child` a child.
pub fn (ec EntityCommands) add_child(child Entity) EntityCommands {
	parent := ec.id()
	return ec.queue_command(AddChildren{[child], parent})
}

// add_children queues making `children` children, in order.
pub fn (ec EntityCommands) add_children(children []Entity) EntityCommands {
	parent := ec.id()
	return ec.queue_command(AddChildren{children, parent})
}

struct AddChildren {
	children []Entity
	parent   Entity
}

fn (c AddChildren) apply(_ Entity, mut w World) ! {
	for ch in c.children {
		w.insert(ch, ChildOf{c.parent})!
	}
}

// with_child queues spawning `b` as a child.
pub fn (ec EntityCommands) with_child[K](b K) EntityCommands {
	mut c := ec.commands()
	c.spawn(b).insert(ChildOf{ec.id()})
	return ec
}

// with_children spawns children through `f`, deferred.
pub fn (ec EntityCommands) with_children(f fn (mut s ChildSpawner)) EntityCommands {
	mut s := ChildSpawner{
		cmds:   ec.commands()
		parent: ec.id()
		queued: true
	}
	f(mut s)
	return ec
}

// despawn_children queues despawning the entity's children.
pub fn (ec EntityCommands) despawn_children() EntityCommands {
	return ec.queue(fn (e Entity, mut w World) ! {
		if ch := w.get[Children](e) {
			for c in ch.entities.clone() {
				w.despawn(c)
			}
		}
	})
}

// parent returns `e`'s parent.
pub fn (w &World) parent(e Entity) ?Entity {
	return hierarchy_parent(w, e)
}

// children returns `e`'s children.
pub fn (w &World) children(e Entity) []Entity {
	if ch := w.get[Children](e) {
		return ch.entities.clone()
	}
	return []
}

// ancestors returns `e`'s parent, grandparent and so on (Bevy's
// `iter_ancestors`).
pub fn (w &World) ancestors(e Entity) []Entity {
	mut out := []Entity{}
	mut cur := e
	for {
		p := hierarchy_parent(w, cur) or { break }
		if p in out {
			break
		}
		out << p
		cur = p
	}
	return out
}

// root_ancestor returns the topmost ancestor of `e` (`e` itself when it
// has no parent).
pub fn (w &World) root_ancestor(e Entity) Entity {
	a := w.ancestors(e)
	return if a.len > 0 { a.last() } else { e }
}

// descendants returns `e`'s descendants, breadth first (Bevy's
// `iter_descendants`).
pub fn (w &World) descendants(e Entity) []Entity {
	mut out := []Entity{}
	mut queue := w.children(e)
	for queue.len > 0 {
		c := queue[0]
		queue.delete(0)
		out << c
		queue << w.children(c)
	}
	return out
}
