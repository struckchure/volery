module ecs

// Entity access and cloning (Bevy's `world/entity_access`,
// `entity/clone_entities.rs`).

// EntityWorldMut is one entity with full world access (Bevy's
// `EntityWorldMut`): read and write its components, add and remove them,
// despawn it. Methods that change the entity return it for chaining.
pub struct EntityWorldMut {
mut:
	world  &World
	entity Entity
}

// entity returns `e` with full access; it panics when `e` is not spawned
// (Bevy's `World::entity_mut`).
pub fn (mut w World) entity(e Entity) EntityWorldMut {
	if !w.contains(e) {
		panic('Entity ${e} does not exist')
	}
	return EntityWorldMut{
		world:  w
		entity: e
	}
}

// get_entity returns `e` with full access, or none when it is not spawned.
pub fn (mut w World) get_entity(e Entity) ?EntityWorldMut {
	if !w.contains(e) {
		return none
	}
	return EntityWorldMut{
		world:  w
		entity: e
	}
}

// id returns the entity.
pub fn (em &EntityWorldMut) id() Entity {
	return em.entity
}

// get returns the entity's `K`.
pub fn (em &EntityWorldMut) get[K]() ?&K {
	return em.world.get[K](em.entity)
}

// get_mut returns the entity's `K` for writing.
pub fn (mut em EntityWorldMut) get_mut[K]() ?Mut[K] {
	return em.world.get_mut[K](em.entity)
}

// contains reports whether the entity has `K`.
pub fn (em &EntityWorldMut) contains[K]() bool {
	return em.world.get[K](em.entity) != none
}

// contains_id reports whether the entity has component `id`.
pub fn (em &EntityWorldMut) contains_id(id ComponentId) bool {
	return em.world.get_by_id(em.entity, id) != none
}

// insert adds or replaces components.
pub fn (em EntityWorldMut) insert[K](b K) EntityWorldMut {
	mut w := unsafe { em.world }
	w.insert(em.entity, b) or { panic(err) }
	return em
}

// insert_if_new adds the components the entity lacks.
pub fn (em EntityWorldMut) insert_if_new[K](b K) EntityWorldMut {
	mut w := unsafe { em.world }
	w.insert_if_new(em.entity, b) or { panic(err) }
	return em
}

// remove removes components (one or a bundle).
pub fn (em EntityWorldMut) remove[K]() EntityWorldMut {
	mut w := unsafe { em.world }
	w.remove[K](em.entity) or {}
	return em
}

// take removes `K` and returns it.
pub fn (mut em EntityWorldMut) take[K]() ?K {
	return em.world.take[K](em.entity)
}

// despawn despawns the entity.
pub fn (mut em EntityWorldMut) despawn() {
	em.world.despawn(em.entity)
}

// observe adds an observer watching the entity.
pub fn (em EntityWorldMut) observe(o ObserverConfig) EntityWorldMut {
	mut w := unsafe { em.world }
	w.observe(em.entity, o)
	return em
}

// component_ids returns the ids of the entity's components.
pub fn (em &EntityWorldMut) component_ids() []ComponentId {
	loc := em.world.entities.get_spawned(em.entity) or { return [] }
	return em.world.archetypes.get(loc.archetype_id).components.clone()
}

// world returns the world.
pub fn (mut em EntityWorldMut) world() &World {
	return em.world
}

// EntityRef is read access to one entity's components (Bevy's
// `EntityRef`).
pub struct EntityRef {
	world  &World
	entity Entity
}

// entity_ref returns read access to `e`, or none when it is not spawned.
pub fn (w &World) entity_ref(e Entity) ?EntityRef {
	if !w.contains(e) {
		return none
	}
	return EntityRef{w, e}
}

// id returns the entity.
pub fn (er &EntityRef) id() Entity {
	return er.entity
}

// get returns the entity's `K`.
pub fn (er &EntityRef) get[K]() ?&K {
	return er.world.get[K](er.entity)
}

// contains reports whether the entity has `K`.
pub fn (er &EntityRef) contains[K]() bool {
	return er.world.get[K](er.entity) != none
}

// EntityCloner chooses which components `clone_entity_with` copies (Bevy's
// `EntityClonerBuilder`): all except denied ones by default, or only
// allowed ones after `deny_all`. Its methods do not chain: on the pinned V,
// a chained call on the `&EntityCloner` returned from a `mut` parameter
// changes a copy.
pub struct EntityCloner {
mut:
	world     &World
	allow_all bool = true
	allowed   []ComponentId
	denied    []ComponentId
}

// deny excludes `K`.
pub fn (mut c EntityCloner) deny[K]() {
	c.denied << c.world.components.register_with(typeof[K]().idx, component_descriptor[K])
}

// deny_all copies nothing unless allowed.
pub fn (mut c EntityCloner) deny_all() {
	c.allow_all = false
}

// allow includes `K` after `deny_all`.
pub fn (mut c EntityCloner) allow[K]() {
	c.allowed << c.world.components.register_with(typeof[K]().idx, component_descriptor[K])
}

fn (c &EntityCloner) copies(id ComponentId) bool {
	if id in c.denied {
		return false
	}
	return c.allow_all || id in c.allowed
}

// clone_entity spawns a copy of `src` with all its components and returns
// it (Bevy's `EntityCommands::clone_and_spawn`). Values are copied bit for
// bit: a component holding an array shares the array's buffer with the
// original (V has no `Clone` trait to call). Observers, `ObservedBy` and
// resource markers are not copied.
pub fn (mut w World) clone_entity(src Entity) !Entity {
	return w.clone_entity_with(src, fn (mut _ EntityCloner) {})
}

// clone_entity_with is `clone_entity` with a filter.
pub fn (mut w World) clone_entity_with(src Entity, config fn (mut c EntityCloner)) !Entity {
	dst := w.spawn_empty()
	w.clone_components(src, dst, config)!
	return dst
}

// clone_components copies `src`'s components to `dst` (Bevy's
// `EntityCommands::clone_with_opt_out` onto an existing target).
pub fn (mut w World) clone_components(src Entity, dst Entity, config fn (mut c EntityCloner)) ! {
	loc := w.entities.get_spawned(src)!
	mut cloner := EntityCloner{
		world: w
	}
	config(mut cloner)
	skip := [w.is_resource, w.components.component_id[ObservedBy]() or { ComponentId(max_u32) },
		w.components.component_id[ObserverState]() or { ComponentId(max_u32) }]
	mut parts := []BundlePart{}
	mut offset := 0
	for id in w.archetypes.get(loc.archetype_id).components {
		if id in skip || !cloner.copies(id) {
			continue
		}
		info := w.components.info(id)
		parts << BundlePart{
			id:     id
			offset: offset
			size:   info.size
		}
		offset += (info.size + 7) & ~7
	}
	if parts.len == 0 {
		return
	}
	mut buf := []u8{len: offset + 8}
	for p in parts {
		ptr := w.get_by_id(src, p.id) or { continue }
		if p.size > 0 {
			unsafe { vmemcpy(&buf[p.offset], ptr, p.size) }
		}
	}
	mut sorted := parts.map(it.id)
	sorted.sort()
	info := &BundleInfo{
		id:     -1
		name:   'clone'
		parts:  parts
		sorted: sorted
	}
	w.insert_parts(dst, info, buf.data)!
}
