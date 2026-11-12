module ecs

// Typed access to the ECS's own resources (`Schedules`, `MessageRegistry`,
// `DefaultQueryFilters`) without generic calls.
//
// A V bug (pinned in spikes/v_capabilities/compile_test.v) miscompiles a
// generic call made with a bare ECS type inside this module, when the
// generic's return type contains its type parameter (`get_resource[H]`
// returns `?&H`, `resource_mut[H]` returns `Mut[H]`): in a `module main`
// program that imports `volery.app` and defines a system, V emits the
// instance with the return type resolved in `main` (`Mut_main__Schedules`)
// or not at all. Generics returning plain types (`init_resource`,
// `component_id`) are not affected. So the ECS reaches its own resources
// through their component ids, and other modules use these accessors too.

// resource_ptr_by_id returns a pointer to resource `id`'s live value, or
// none. It does not mark the resource changed (as `Mut.bypass`).
fn (w &World) resource_ptr_by_id(id ComponentId) ?voidptr {
	e := w.resource_entities[id] or { return none }
	return w.get_by_id(e, id)
}

// schedules returns the world's `Schedules`, creating it if needed,
// without marking it changed.
pub fn (mut w World) schedules() &Schedules {
	id := w.init_resource[Schedules]()
	p := w.resource_ptr_by_id(id) or { panic('ecs: Schedules resource is gone') }
	// p points at the live resource; the world is borrowed mutably.
	return unsafe { &Schedules(p) }
}

// get_schedules returns the world's `Schedules`, if it exists.
pub fn (w &World) get_schedules() ?&Schedules {
	id := w.components.component_id[Schedules]()?
	p := w.resource_ptr_by_id(id)?
	return unsafe { &Schedules(p) }
}

// message_registry returns the world's `MessageRegistry`, creating it if
// needed, without marking it changed.
pub fn (mut w World) message_registry() &MessageRegistry {
	id := w.init_resource[MessageRegistry]()
	p := w.resource_ptr_by_id(id) or { panic('ecs: MessageRegistry resource is gone') }
	// p points at the live resource; the world is borrowed mutably.
	return unsafe { &MessageRegistry(p) }
}

// get_message_registry returns the world's `MessageRegistry`, if it
// exists.
pub fn (w &World) get_message_registry() ?&MessageRegistry {
	id := w.components.component_id[MessageRegistry]()?
	p := w.resource_ptr_by_id(id)?
	return unsafe { &MessageRegistry(p) }
}

// get_default_query_filters returns the world's `DefaultQueryFilters`, if
// it exists.
pub fn (w &World) get_default_query_filters() ?&DefaultQueryFilters {
	id := w.components.component_id[DefaultQueryFilters]()?
	p := w.resource_ptr_by_id(id)?
	return unsafe { &DefaultQueryFilters(p) }
}

// default_query_filters_mut returns the world's `DefaultQueryFilters` and
// marks it changed.
fn (mut w World) default_query_filters_mut() &DefaultQueryFilters {
	id := w.init_resource[DefaultQueryFilters]()
	e := w.resource_entities[id] or { panic('ecs: DefaultQueryFilters resource is gone') }
	p := w.get_mut_by_id(e, id) or { panic('ecs: DefaultQueryFilters resource is gone') }
	// p points at the live resource; get_mut_by_id marked it changed.
	return unsafe { &DefaultQueryFilters(p) }
}
