// The param types: Query, Single, Res, ResMut and WorldAccess. Resources
// are singleton entities, as in Bevy 0.19+: `insert_resource` spawns an
// entity holding the value.
module ecs

// insert_resource adds or replaces the resource `T`.
pub fn (mut w World) insert_resource[T](value T) {
	id := w.component_id[T]()
	if e := w.resources[id] {
		w.insert(e, value) or { panic(err) }
		return
	}
	w.resources[id] = w.spawn(value)
}

// resource returns the resource `T`, or none.
pub fn (mut w World) resource[T]() ?&T {
	e := w.resources[w.component_id[T]()] or { return none }
	return w.get[T](e)
}

// resource_ticks returns the resource's value pointer and its added and
// changed tick slots.
fn (mut w World) resource_ticks(id ComponentId) ?(voidptr, &u32, &u32) {
	e := w.resources[id] or { return none }
	loc := w.entities.locations[e.index]
	a := w.archetypes[loc.archetype]
	c := a.columns[a.column_index(id)]
	return c.ptr(loc.row), unsafe { &c.added[loc.row] }, unsafe { &c.changed[loc.row] }
}

// init_param records the query's access.
pub fn (mut q Query[D]) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	q.state = new_query_state[D](mut w)
	q.world = w
	meta.params << ParamAccess{
		name:   field.name
		access: q.state.access
		query:  true
	}
}

// fetch_param takes the running system's ticks; iteration picks up new
// archetypes by itself.
pub fn (mut q Query[D]) fetch_param(mut w World, field FieldInfo) ! {
	q.last_run = w.run_last
	q.this_run = w.run_this
}

// Single holds the only entity matching `D`. When zero or several match,
// the system is skipped.
pub struct Single[D] {
mut:
	q    Query[D]
	item &D = unsafe { nil }
}

// init_param records the access of the underlying query.
pub fn (mut s Single[D]) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	s.q.init_param(mut w, mut meta, field)!
}

// fetch_param finds the single match or skips the system.
pub fn (mut s Single[D]) fetch_param(mut w World, field FieldInfo) ! {
	s.q.fetch_param(mut w, field)!
	item := s.q.single() or {
		return Skipped{
			param:  field.name
			reason: err.msg()
		}
	}
	s.item = &item
}

// get returns the matched item.
pub fn (s &Single[D]) get() D {
	return *s.item
}

// Res is read access to the resource `T`. V has no deref, so the value is
// reached through `get()`: `s.time.get().delta_secs()`. Same layout as
// `Ref[T]`, with change ticks.
pub struct Res[T] {
	ptr      &T   = unsafe { nil }
	added    &u32 = unsafe { nil }
	changed  &u32 = unsafe { nil }
	last_run u32
	this_run u32
}

// init_param records read access.
pub fn (mut r Res[T]) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	meta.params << ParamAccess{
		name:   field.name
		access: Access{
			reads: [w.component_id[T]()]
		}
	}
}

// fetch_param finds the resource. A missing resource is an error, or
// `none` from `opt()` when the field has `@[optional]`.
pub fn (mut r Res[T]) fetch_param(mut w World, field FieldInfo) ! {
	unsafe {
		r.ptr, r.added, r.changed = fetch_resource[T](mut w, field)!
	}
	r.last_run = w.run_last
	r.this_run = w.run_this
}

fn fetch_resource[T](mut w World, field FieldInfo) !(&T, &u32, &u32) {
	p, added, changed := w.resource_ticks(w.component_id[T]()) or {
		if field.optional {
			return unsafe { nil }, unsafe { nil }, unsafe { nil }
		}
		return EcsError{
			message: 'param `${field.name}`: resource ${T.name} does not exist'
		}
	}
	return unsafe { &T(p) }, added, changed
}

// get returns the resource. Use `opt()` for `@[optional]` fields.
pub fn (r &Res[T]) get() &T {
	return r.ptr
}

// opt returns the resource, or none when an `@[optional]` param found none.
pub fn (r &Res[T]) opt() ?&T {
	if r.ptr == unsafe { nil } {
		return none
	}
	return r.ptr
}

// is_added reports whether the resource was inserted since the system last ran.
pub fn (r &Res[T]) is_added() bool {
	return is_newer(*r.added, r.last_run, r.this_run)
}

// is_changed reports whether the resource changed since the system last ran.
pub fn (r &Res[T]) is_changed() bool {
	return is_newer(*r.changed, r.last_run, r.this_run)
}

// ResMut is write access to the resource `T`; it marks changes only on
// explicit writes, like `Mut[T]` (D9).
pub struct ResMut[T] {
	ptr      &T   = unsafe { nil }
	added    &u32 = unsafe { nil }
	changed  &u32 = unsafe { nil }
	last_run u32
	this_run u32
}

// init_param records write access.
pub fn (mut r ResMut[T]) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	meta.params << ParamAccess{
		name:   field.name
		access: Access{
			writes: [w.component_id[T]()]
		}
	}
}

// fetch_param finds the resource; see `Res`.
pub fn (mut r ResMut[T]) fetch_param(mut w World, field FieldInfo) ! {
	unsafe {
		r.ptr, r.added, r.changed = fetch_resource[T](mut w, field)!
	}
	r.last_run = w.run_last
	r.this_run = w.run_this
}

// get reads the resource without marking it changed.
pub fn (r &ResMut[T]) get() &T {
	return r.ptr
}

// get_mut marks the resource changed and returns it for writing.
pub fn (mut r ResMut[T]) get_mut() &T {
	unsafe {
		*r.changed = r.this_run
	}
	return r.ptr
}

// set_if_neq writes `value` and marks the change only if it differs.
pub fn (mut r ResMut[T]) set_if_neq(value T) bool {
	if *r.ptr == value {
		return false
	}
	unsafe {
		*r.ptr = value
		*r.changed = r.this_run
	}
	return true
}

// bypass returns the resource for writing without marking it changed.
pub fn (mut r ResMut[T]) bypass() &T {
	return r.ptr
}

// opt returns the resource, or none when an `@[optional]` param found none.
pub fn (mut r ResMut[T]) opt() ?&T {
	if r.ptr == unsafe { nil } {
		return none
	}
	return r.ptr
}

// is_changed reports whether the resource changed since the system last ran.
pub fn (r &ResMut[T]) is_changed() bool {
	return is_newer(*r.changed, r.last_run, r.this_run)
}

// WorldAccess gives a system the whole world. In the `mut:` section it makes
// the system exclusive (Bevy's `&mut World`); in the default section it is
// read access to everything (Bevy's `&World`). A plain `&World` field cannot
// be used: V requires reference fields to be initialised, so the system
// struct could not be created from its defaults.
pub struct WorldAccess {
mut:
	world &World = unsafe { nil }
}

// init_param marks the system exclusive or read-all.
pub fn (mut a WorldAccess) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	if field.write {
		meta.exclusive = true
	} else {
		meta.reads_all = true
	}
	meta.params << ParamAccess{
		name: field.name
	}
}

// fetch_param stores the world.
pub fn (mut a WorldAccess) fetch_param(mut w World, field FieldInfo) ! {
	a.world = w
}

// get returns the world.
pub fn (a &WorldAccess) get() &World {
	return a.world
}
