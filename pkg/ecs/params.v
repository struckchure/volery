module ecs

// System params: Query, Single, Populated, Res, ResMut, WorldAccess and
// WorldId. Commands and the message params live in commands.v and
// message.v.

// system_param marks `Query` as SystemParam; it is never called.
pub fn (_ Query[Q]) system_param() {}

// init_param builds the query's plan and records its access.
pub fn (mut q Query[Q]) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	q.plan = build_plan[Q](mut w)!
	q.world = w
	meta.add_param_access(w, q.plan.access, 'Query<${Q.name}>', field.name, false)!
}

// fetch_param takes the running system's ticks; iteration picks up new
// archetypes by itself.
pub fn (mut q Query[Q]) fetch_param(mut w World, meta &SystemMeta, field FieldInfo) ! {
	q.world = w
	q.last_run = meta.last_run
	q.this_run = meta.this_run
}

// Single holds the only entity matching `Q`; when zero or several match,
// the system is skipped (Bevy's `Single`). Read the item with `get()`.
pub struct Single[Q] {
mut:
	q     Query[Q]
	items []Q // the match; an array because `Q`'s `&T` fields cannot default
}

// system_param marks `Single` as SystemParam; it is never called.
pub fn (_ Single[Q]) system_param() {}

// init_param records the access of the underlying query.
pub fn (mut s Single[Q]) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	s.q.init_param(mut w, mut meta, field)!
}

// fetch_param finds the single match or skips the system.
pub fn (mut s Single[Q]) fetch_param(mut w World, meta &SystemMeta, field FieldInfo) ! {
	s.q.fetch_param(mut w, meta, field)!
	item := s.q.single_mut() or {
		return Skipped{
			param:   'Single<${Q.name}>'
			message: err.msg()
		}
	}
	s.items.clear()
	s.items << item
}

// get returns the matched item.
pub fn (s &Single[Q]) get() Q {
	return s.items[0]
}

// Populated is a query that skips the system when nothing matches (Bevy's
// `Populated`). Use `query()` for everything a `Query` offers.
pub struct Populated[Q] {
mut:
	q Query[Q]
}

// count returns the number of matching entities.
pub fn (mut p Populated[Q]) count() int {
	return p.q.count()
}

// system_param marks `Populated` as SystemParam; it is never called.
pub fn (_ Populated[Q]) system_param() {}

// init_param records the access of the underlying query.
pub fn (mut p Populated[Q]) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	p.q.init_param(mut w, mut meta, field)!
}

// fetch_param skips the system when the query is empty.
pub fn (mut p Populated[Q]) fetch_param(mut w World, meta &SystemMeta, field FieldInfo) ! {
	p.q.fetch_param(mut w, meta, field)!
	if p.q.is_empty() {
		return Skipped{
			param:   'Populated<${Q.name}>'
			message: 'No matching entities'
		}
	}
}

// query returns the underlying query.
pub fn (mut p Populated[Q]) query() &Query[Q] {
	return &p.q
}

// iter returns a read-only cursor.
pub fn (mut p Populated[Q]) iter() QueryIter[Q] {
	return p.q.iter()
}

// iter_mut returns a cursor that marks plain `mut:` fields changed.
pub fn (mut p Populated[Q]) iter_mut() QueryIter[Q] {
	return p.q.iter_mut()
}

// Res is read access to resource `H` (Bevy's `Res`). V has no deref, so the
// value is reached through `get()`: `s.time.get().delta_secs()`. With
// `@[optional]` on the field, a missing resource is not an error: `opt()`
// returns none.
pub struct Res[H] {
mut:
	ptr      &H   = unsafe { nil }
	added    &u32 = unsafe { nil }
	changed  &u32 = unsafe { nil }
	last_run u32
	this_run u32
}

fn resource_access(id ComponentId, write bool) FilteredAccess {
	mut f := FilteredAccess{}
	if write {
		f.add_write(id)
	} else {
		f.add_read(id)
	}
	return f
}

// system_param marks `Res` as SystemParam; it is never called.
pub fn (_ Res[H]) system_param() {}

// init_param records read access to the resource.
pub fn (mut r Res[H]) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	id := w.components.register_with(typeof[H]().idx, component_descriptor[H])
	meta.add_param_access(w, resource_access(id, false), 'Res<${H.name}>', field.name,
		true)!
}

// fetch_param finds the resource; a missing one fails validation with
// Bevy's message, unless the field is `@[optional]`.
pub fn (mut r Res[H]) fetch_param(mut w World, meta &SystemMeta, field FieldInfo) ! {
	p, added, changed := fetch_resource(w, typeof[H]().idx, 'Res', H.name, field)!
	r.ptr = unsafe { &H(p) }
	r.added = added
	r.changed = changed
	r.last_run = meta.last_run
	r.this_run = meta.this_run
}

// fetch_resource finds the resource whose V type has index `type_idx` and
// its ticks, for a `kind` (`Res` or `ResMut`) param of resource `name`. A
// missing resource gives nil pointers for an `@[optional]` field.
fn fetch_resource(w &World, type_idx int, kind string, name string, field FieldInfo) !(voidptr, &u32, &u32) {
	if id := w.components.by_type[type_idx] {
		if e := w.resource_entities[id] {
			if p := w.get_by_id(e, id) {
				added, changed := w.tick_ptrs(e, id) or {
					return error('ecs: resource ticks missing')
				}
				return p, added, changed
			}
		}
	}
	if field.optional {
		return unsafe { nil }, unsafe { nil }, unsafe { nil }
	}
	return ParamValidationError{
		param:   '${kind}<${name}>'
		message: 'Resource does not exist'
	}
}

// get returns the resource. Use `opt()` for `@[optional]` fields.
pub fn (r &Res[H]) get() &H {
	return r.ptr
}

// opt returns the resource, or none when an `@[optional]` param found none.
pub fn (r &Res[H]) opt() ?&H {
	if r.ptr == unsafe { nil } {
		return none
	}
	return r.ptr
}

// is_added reports whether the resource was inserted since the system last
// ran.
pub fn (r &Res[H]) is_added() bool {
	return tick_is_newer(*r.added, r.last_run, r.this_run)
}

// is_changed reports whether the resource changed since the system last
// ran.
pub fn (r &Res[H]) is_changed() bool {
	return tick_is_newer(*r.changed, r.last_run, r.this_run)
}

// ResMut is write access to resource `H` (Bevy's `ResMut`); like `Mut`,
// it marks the resource changed only on `get_mut()`, `set_changed()` or
// `set_if_neq()` (D9).
pub struct ResMut[H] {
mut:
	ptr      &H   = unsafe { nil }
	added    &u32 = unsafe { nil }
	changed  &u32 = unsafe { nil }
	last_run u32
	this_run u32
}

// system_param marks `ResMut` as SystemParam; it is never called.
pub fn (_ ResMut[H]) system_param() {}

// init_param records write access to the resource.
pub fn (mut r ResMut[H]) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	id := w.components.register_with(typeof[H]().idx, component_descriptor[H])
	meta.add_param_access(w, resource_access(id, true), 'ResMut<${H.name}>', field.name,
		true)!
}

// fetch_param finds the resource; see `Res`.
pub fn (mut r ResMut[H]) fetch_param(mut w World, meta &SystemMeta, field FieldInfo) ! {
	p, added, changed := fetch_resource(w, typeof[H]().idx, 'ResMut', H.name, field)!
	r.ptr = unsafe { &H(p) }
	r.added = added
	r.changed = changed
	r.last_run = meta.last_run
	r.this_run = meta.this_run
}

// get reads the resource without marking it changed.
pub fn (r &ResMut[H]) get() &H {
	return r.ptr
}

// get_mut marks the resource changed and returns it for writing.
pub fn (mut r ResMut[H]) get_mut() &H {
	unsafe {
		*r.changed = r.this_run
	}
	return r.ptr
}

// set_changed marks the resource changed.
pub fn (mut r ResMut[H]) set_changed() {
	unsafe {
		*r.changed = r.this_run
	}
}

// set_if_neq writes `value` and marks the change only if it differs.
pub fn (mut r ResMut[H]) set_if_neq(value H) bool {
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
pub fn (mut r ResMut[H]) bypass() &H {
	return r.ptr
}

// opt returns the resource for writing (marking it changed), or none when
// an `@[optional]` param found none.
pub fn (mut r ResMut[H]) opt() ?&H {
	if r.ptr == unsafe { nil } {
		return none
	}
	return r.get_mut()
}

// is_added reports whether the resource was inserted since the system last
// ran.
pub fn (r &ResMut[H]) is_added() bool {
	return tick_is_newer(*r.added, r.last_run, r.this_run)
}

// is_changed reports whether the resource changed since the system last
// ran.
pub fn (r &ResMut[H]) is_changed() bool {
	return tick_is_newer(*r.changed, r.last_run, r.this_run)
}

// WorldAccess gives a system the whole world. In the `mut:` section it
// makes the system exclusive (Bevy's `&mut World`) and allows no other
// params; in the default section it is read access to everything (Bevy's
// `&World`). A plain `&World` field cannot be used: V requires reference
// fields to be initialised, so the system struct could not be built from
// its defaults.
pub struct WorldAccess {
mut:
	world &World = unsafe { nil }
}

// system_param marks `WorldAccess` as SystemParam; it is never called.
pub fn (_ WorldAccess) system_param() {}

// init_param makes the system exclusive or records read-all access.
pub fn (mut a WorldAccess) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	if field.write {
		meta.access.require_exclusive_access('&mut World', meta.name)!
		return
	}
	mut f := FilteredAccess{}
	f.read_all()
	meta.add_param_access(w, f, '&World', field.name, false)!
}

// fetch_param stores the world.
pub fn (mut a WorldAccess) fetch_param(mut w World, meta &SystemMeta, field FieldInfo) ! {
	a.world = w
}

// get returns the world.
pub fn (a &WorldAccess) get() &World {
	return a.world
}

// get_mut returns the world for writing (an exclusive `mut:` field).
pub fn (mut a WorldAccess) get_mut() &World {
	return a.world
}

// system_param marks `WorldId` as SystemParam; it is never called.
pub fn (_ WorldId) system_param() {}

// init_param needs no access: a `WorldId` field is the id of the world the
// system runs in (Bevy's `WorldId` param).
pub fn (mut id WorldId) init_param(mut w World, mut meta SystemMeta, field FieldInfo) ! {
	meta.access.require_shared_access('WorldId', meta.name)!
	id.id = w.id.id
}

// fetch_param stores the world's id.
pub fn (mut id WorldId) fetch_param(mut w World, meta &SystemMeta, field FieldInfo) ! {
	id.id = w.id.id
}
