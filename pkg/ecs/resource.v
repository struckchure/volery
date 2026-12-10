module ecs

// Resources are singleton values stored as components on their own entity
// (Bevy 0.19+, resource.rs). Any struct can be a resource. The entity also
// holds `IsResource`, and the world keeps a cache from the resource's
// component id to its entity. Removing a resource takes the component but
// keeps the entity, so re-inserting reuses it. Bevy enforces the
// `IsResource` rules with component hooks; Volery has no hooks until
// Phase 3, so the world applies them directly (`apply_is_resource_rules`).

// IsResource marks a resource entity and names its resource component.
pub struct IsResource {
pub:
	component_id ComponentId
}

// resource_component_id returns the id of the resource this entity holds.
pub fn (r IsResource) resource_component_id() ComponentId {
	return r.component_id
}

// ResourceBundle is what a new resource entity is spawned with. V does not
// see struct attributes on instances of a generic struct (pinned in
// spikes/v_capabilities), so its bundle info is built by hand in
// `resource_bundle_info` instead of through `@[volery.ecs.Bundle]`.
struct ResourceBundle[H] {
mut:
	value H
	is    IsResource
}

// ResourceBundleLayout describes one `ResourceBundle[H]` to the non-generic
// resource code: its type, and where its two fields are.
struct ResourceBundleLayout {
	type_idx     int
	name         string
	value_offset int
	is_offset    int
}

// resource_bundle_info returns the cached bundle info of the resource bundle
// `layout`, whose resource component is `id`.
fn (mut w World) resource_bundle_info(layout ResourceBundleLayout, id ComponentId) &BundleInfo {
	if bundle := w.bundles.by_type[layout.type_idx] {
		return w.bundles.infos[bundle]
	}
	parts := [
		BundlePart{
			id:     id
			offset: layout.value_offset
			size:   w.components.info(id).size
		},
		BundlePart{
			id:     w.is_resource
			offset: layout.is_offset
			size:   w.components.info(w.is_resource).size
		},
	]
	return w.register_bundle(layout.name, layout.type_idx, parts) or { panic(err) }
}

// insert_resource_parts is the non-generic body of `insert_resource`.
// `bundle` points to a `ResourceBundle` of the resource `id`, laid out as
// `layout` says. A resource that has its entity is replaced there, as a
// single component; a new one is spawned with the bundle.
fn (mut w World) insert_resource_parts(id ComponentId, bundle voidptr, layout ResourceBundleLayout) {
	if e := w.resource_entities[id] {
		info := w.component_bundle_info(id)
		w.insert_parts(e, info, unsafe { &u8(bundle) + layout.value_offset }) or {
			panic('ecs: resource entity of ${w.components.info(id).name} is gone: ${err}')
		}
		return
	}
	info := w.resource_bundle_info(layout, id)
	e := w.allocator.alloc()
	w.spawn_at_parts(e, info, bundle)
}

// is_resource_id returns the component id of `IsResource` (registered
// first in every world, as Bevy's `IS_RESOURCE`).
pub fn (w &World) is_resource_id() ComponentId {
	return w.is_resource
}

// insert_resource inserts or replaces resource `R`. It is a shim: it
// registers `R` and hands the value to `insert_resource_parts`.
pub fn (mut w World) insert_resource[H](value H) {
	id := w.components.register_with(typeof[H]().idx, component_descriptor[H])
	$if debug || test {
		// Replacing a resource went through `insert`, which gives the
		// forgotten-bundle warning; keep it.
		if id in w.resource_entities {
			w.warn_unmarked_bundle(&value)
		}
	}
	b := ResourceBundle[H]{
		value: value
		is:    IsResource{id}
	}
	base := u64(voidptr(&b))
	w.insert_resource_parts(id, &b, ResourceBundleLayout{
		type_idx:     typeof[ResourceBundle[H]]().idx
		name:         typeof[ResourceBundle[H]]().name
		value_offset: int(u64(voidptr(&b.value)) - base)
		is_offset:    int(u64(voidptr(&b.is)) - base)
	})
}

// init_resource inserts `R{}` (V's field defaults are Bevy's `Default`) if
// `R` is not already present, and returns its component id. When `R` has a
// method `from_world(mut w World)`, it is called on the new value first
// (Bevy's `FromWorld`).
pub fn (mut w World) init_resource[H]() ComponentId {
	id := w.components.register_with(typeof[H]().idx, component_descriptor[H])
	if w.contains_resource_id(id) {
		return id
	}
	// The value is built in its bundle and handed to the non-generic body
	// directly, not through `insert_resource[H]`: one specialisation per
	// resource type, not two.
	mut b := ResourceBundle[H]{
		is: IsResource{id}
	}
	$for m in H.methods {
		$if m.name == 'from_world' {
			b.value.from_world(mut w)
		}
	}
	base := u64(voidptr(&b))
	w.insert_resource_parts(id, &b, ResourceBundleLayout{
		type_idx:     typeof[ResourceBundle[H]]().idx
		name:         typeof[ResourceBundle[H]]().name
		value_offset: int(u64(voidptr(&b.value)) - base)
		is_offset:    int(u64(voidptr(&b.is)) - base)
	})
	return id
}

// remove_resource removes resource `R` and returns it; its entity stays.
pub fn (mut w World) remove_resource[H]() ?H {
	id := w.components.component_id[H]()?
	e := w.resource_entities[id] or { return none }
	return w.take[H](e)
}

// contains_resource reports whether resource `R` is present.
pub fn (w &World) contains_resource[H]() bool {
	id := w.components.component_id[H]() or { return false }
	return w.contains_resource_id(id)
}

fn (w &World) contains_resource_id(id ComponentId) bool {
	e := w.resource_entities[id] or { return false }
	return w.get_by_id(e, id) != none
}

// resource_entity returns the entity holding resource `R`'s slot.
pub fn (w &World) resource_entity[H]() ?Entity {
	id := w.components.component_id[H]()?
	return w.resource_entities[id] or { return none }
}

// resource_ptr_by_id returns the data of the resource with component id
// `id`, if present (for code that works with ids instead of types).
pub fn (w &World) resource_ptr_by_id(id ComponentId) ?voidptr {
	e := w.resource_entities[id] or { return none }
	return w.get_by_id(e, id)
}

// get_resource returns resource `R`, if present.
pub fn (w &World) get_resource[H]() ?&H {
	id := w.components.component_id[H]()?
	e := w.resource_entities[id] or { return none }
	return w.get[H](e)
}

// resource returns resource `R`; it panics when `R` is missing, with
// Bevy's message.
pub fn (w &World) resource[H]() &H {
	return w.get_resource[H]() or { panic(missing_resource_message(H.name)) }
}

// get_resource_mut returns resource `H` as a `Mut`, which marks it
// changed only when written through (`get_mut`, `set_changed`,
// `set_if_neq`).
pub fn (mut w World) get_resource_mut[H]() ?Mut[H] {
	id := w.components.component_id[H]()?
	e := w.resource_entities[id] or { return none }
	return w.get_mut[H](e)
}

// resource_mut is `get_resource_mut` that panics when `H` is missing.
pub fn (mut w World) resource_mut[H]() Mut[H] {
	return w.get_resource_mut[H]() or { panic(missing_resource_message(H.name)) }
}

fn missing_resource_message(name string) string {
	return 'Requested resource ${name} does not exist in the `World`.\n                Did you forget to add it using `app.insert_resource` / `app.init_resource`?\n                Resources are also implicitly added via `app.add_message`,\n                and can be added by plugins.'
}

// is_resource_added reports whether resource `R` was added since the
// world's last change tick.
pub fn (w &World) is_resource_added[H]() bool {
	ticks := w.resource_ticks[H]() or { return false }
	return tick_is_newer(ticks.added, w.last_change_tick, w.change_tick)
}

// is_resource_changed reports whether resource `R` changed since the
// world's last change tick.
pub fn (w &World) is_resource_changed[H]() bool {
	ticks := w.resource_ticks[H]() or { return false }
	return tick_is_newer(ticks.changed, w.last_change_tick, w.change_tick)
}

// resource_ticks returns the change ticks of resource `H`.
pub fn (w &World) resource_ticks[H]() ?ComponentTicks {
	id := w.components.component_id[H]()?
	e := w.resource_entities[id] or { return none }
	return w.ticks_by_id(e, id)
}

// ticks_by_id returns the ticks of `e`'s component `id`.
pub fn (w &World) ticks_by_id(e Entity, id ComponentId) ?ComponentTicks {
	loc := w.entities.get_spawned(e) or { return none }
	if !w.archetypes.get(loc.archetype_id).contains(id) {
		return none
	}
	if col := w.tables.get(loc.table_id).get_column(id) {
		return ComponentTicks{col.added_tick(loc.table_row), col.changed_tick(loc.table_row)}
	}
	set := w.sparse_sets.get(id)?
	row := set.dense_row(e)?
	return ComponentTicks{set.dense.added_tick(row), set.dense.changed_tick(row)}
}

// apply_is_resource_rules runs after `IsResource` is inserted on or
// removed from `e` (Bevy's `IsResource` hooks, resource.rs):
// - inserted on a new resource: the cache records `e`;
// - inserted while another entity holds that resource: the new resource
//   component and `IsResource` are removed from `e`, with Bevy's warning;
// - removed from the cached entity: the resource component goes too, and
//   the cache forgets it.
fn (mut w World) apply_is_resource_rules(e Entity, inserted bool, marker IsResource) {
	id := marker.component_id
	if inserted {
		if existing := w.resource_entities[id] {
			if existing != e {
				name := w.components.info(id).name
				w.remove_ids(e, [id, w.is_resource]) or {}
				logger.warn('Tried inserting the resource ${name} while one already exists. Resources are unique components stored on a single entity. Inserting on a different entity, when one already exists, causes the new value to be removed.')
			}
			return
		}
		w.resource_entities[id] = e
		return
	}
	if existing := w.resource_entities[id] {
		if existing == e {
			w.resource_entities.delete(id)
			w.remove_ids(e, [id]) or {}
		}
	}
}

// Disabled hides an entity from queries that do not mention it (Bevy's
// entity_disabling.rs).
pub struct Disabled {}

// DefaultQueryFilters lists the components that queries exclude unless
// they mention them; `Disabled` is registered when a world is created.
// Removing the resource turns the filtering off.
pub struct DefaultQueryFilters {
mut:
	disabling []ComponentId
}

// from_world registers `Disabled` as a disabling component (Bevy's
// `FromWorld` impl).
pub fn (mut f DefaultQueryFilters) from_world(mut w World) {
	f.register_disabling_component(w.register_component[Disabled]())
}

// register_disabling_component makes queries skip entities with `id`.
pub fn (mut f DefaultQueryFilters) register_disabling_component(id ComponentId) {
	if id !in f.disabling {
		f.disabling << id
	}
}

// disabling_ids returns the disabling components.
pub fn (f &DefaultQueryFilters) disabling_ids() []ComponentId {
	return f.disabling
}

// register_disabling_component makes queries skip entities with `C`
// unless they mention it.
pub fn (mut w World) register_disabling_component[K]() {
	id := w.register_component[K]()
	mut filters := w.default_query_filters_mut()
	filters.register_disabling_component(id)
}

// resource_ptr returns resource `H` for writing as a plain pointer and
// marks it changed. Modules outside `ecs` use it where `resource_mut`'s
// `Mut[H]` hits the pinned V's cross-module generic bug (undeclared C
// type); it panics when the resource is missing.
pub fn (mut w World) resource_ptr[H]() &H {
	id := w.components.component_id[H]() or { panic(missing_resource_message(H.name)) }
	e := w.resource_entities[id] or { panic(missing_resource_message(H.name)) }
	p := w.get_mut_by_id(e, id) or { panic(missing_resource_message(H.name)) }
	return unsafe { &H(p) }
}
