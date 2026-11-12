module ecs

fn read_set(id ComponentId) FilteredAccessSet {
	mut set := FilteredAccessSet{}
	set.add_unfiltered_component_read(id)
	return set
}

// system/access.rs:303
fn test_check_default_access() {
	mut access := SystemAccess{}
	assert access == SystemAccess{}
	assert access.is_none()
	assert access != SystemAccess.shared(FilteredAccessSet{})
	assert !access.is_shared()
	assert access != SystemAccess.exclusive()
	assert !access.is_exclusive()
	access.ensure_metadata_access()
	assert access.is_shared()
	assert access == SystemAccess.shared(FilteredAccessSet{})
}

// system/access.rs:320
fn test_check_shared_access() {
	mut access := SystemAccess.shared(FilteredAccessSet{})
	assert access != SystemAccess{}
	assert !access.is_none()
	assert access.is_shared()
	assert access != SystemAccess.exclusive()
	assert !access.is_exclusive()
	access.ensure_metadata_access()
	assert access.is_shared()
	access.ensure_filtered_access(FilteredAccess{})
	assert access.is_shared()
}

// system/access.rs:339
fn test_check_exclusive_access() {
	mut access := SystemAccess.exclusive()
	assert access != SystemAccess{}
	assert !access.is_none()
	assert access != SystemAccess.shared(FilteredAccessSet{})
	assert !access.is_shared()
	assert access.is_exclusive()
	access.ensure_metadata_access()
	assert access.is_exclusive()
	access.ensure_filtered_access(FilteredAccess{})
	assert access.is_exclusive()
}

// system/access.rs:358
fn test_check_compatibility() {
	none_ := SystemAccess{}
	sh := SystemAccess.shared(read_set(0))
	exclusive := SystemAccess.exclusive()
	assert none_.is_compatible(&none_)
	assert none_.is_compatible(&sh)
	assert none_.is_compatible(&exclusive)
	assert sh.is_compatible(&none_)
	assert sh.is_compatible(&sh)
	assert !sh.is_compatible(&exclusive)
	assert exclusive.is_compatible(&none_)
	assert !exclusive.is_compatible(&sh)
	assert !exclusive.is_compatible(&exclusive)
}

// system/access.rs:382
fn test_conflict_reporting() {
	none_ := SystemAccess{}
	sh := SystemAccess.shared(read_set(0))
	exclusive := SystemAccess.exclusive()
	assert none_.get_conflicts(&none_).is_empty()
	assert none_.get_conflicts(&sh).is_empty()
	assert none_.get_conflicts(&exclusive).is_empty()
	assert sh.get_conflicts(&none_).is_empty()
	assert sh.get_conflicts(&sh).is_empty()
	assert sh.get_conflicts(&exclusive).all
	assert exclusive.get_conflicts(&none_).is_empty()
	assert exclusive.get_conflicts(&sh).all
	assert exclusive.get_conflicts(&exclusive).all
}

// system/access.rs:416, :423, :430. Bevy panics; Volery returns the B0002
// error.
fn test_require_shared_access_panics_on_exclusive() {
	mut access := SystemAccess.exclusive()
	access.require_shared_access('()', '()') or {
		assert err.msg().starts_with('error[B0002]')
		return
	}
	assert false
}

fn test_require_exclusive_access_panics_on_shared() {
	mut access := SystemAccess.shared(FilteredAccessSet{})
	access.require_exclusive_access('()', '()') or { return }
	assert false
}

fn test_require_exclusive_access_panics_on_exclusive() {
	mut access := SystemAccess.exclusive()
	access.require_exclusive_access('()', '()') or { return }
	assert false
}

// system/access.rs:436
fn test_try_add_returns_correctly() {
	mut access := SystemAccess{}
	access.try_add(FilteredAccess{})!
	assert access.is_shared()
	mut sh := SystemAccess.shared(FilteredAccessSet{})
	sh.try_add(FilteredAccess{})!
	mut exclusive := SystemAccess.exclusive()
	exclusive.try_add(FilteredAccess{}) or { return }
	assert false
}

// system/access.rs:451
fn test_conversion_to_access_sets() {
	assert SystemAccess{}.to_filtered_access_set() == FilteredAccessSet{}
	assert SystemAccess.shared(read_set(1)).to_filtered_access_set() == read_set(1)
	mut want := FilteredAccessSet{}
	mut f := FilteredAccess{}
	f.write_all()
	want.add(f)
	assert SystemAccess.exclusive().to_filtered_access_set() == want
}

// system/access.rs:482
fn test_extending_access() {
	mut access := SystemAccess{}
	sh := SystemAccess.shared(read_set(0))
	access.extend(SystemAccess{})
	assert access == SystemAccess{}
	access.extend(sh)
	assert access == sh
	access.extend(SystemAccess.exclusive())
	assert access == SystemAccess.exclusive()
}

struct SA {
mut:
	v int
}

struct SB {}

struct QSA {
	a &SA
}

struct ReadWorldSystem {
	world WorldAccess
mut:
	seen &int = unsafe { nil }
}

fn (mut s ReadWorldSystem) run() ! {
	w := s.world.get()
	unsafe {
		*s.seen = w.archetypes().len() * 100 + w.bundles().len()
	}
}

// system/mod.rs:1161 (Bevy's `&Archetypes`, `&Components`, `&Entities`,
// `&Bundles` params are read through a read-only `WorldAccess`)
fn test_world_collections_system() {
	mut world := World.new()
	world.spawn(SA{1})
	mut seen := 0
	world.run_system_once(ReadWorldSystem{
		seen: &seen
	})!
	assert seen == world.archetypes().len() * 100 + world.bundles().len()
}

struct ChangedSA {
	a  &SA
	ch Changed[SA]
}

struct ChangeParams {
mut:
	q Query[ChangedSA]
}

// system/mod.rs:1347
fn test_system_state_change_detection() {
	mut world := World.new()
	entity := world.spawn(SA{1})
	mut state := SystemState.new[ChangeParams](mut world)!
	mut p := state.get(mut world)!
	assert p.q.iter().collect().len == 1, 'the first fetch sees the new component'
	p = state.get(mut world)!
	assert p.q.iter().collect().len == 0, 'nothing changed since'
	mut a := world.get_mut[SA](entity)?
	a.set_changed()
	p = state.get(mut world)!
	assert p.q.iter().collect().len == 1, 'the change is seen'
}

struct ArchetypeParams {
mut:
	q Query[QSA]
}

// system/mod.rs:1402
fn test_system_state_archetype_update() {
	mut world := World.new()
	world.spawn(SA{1})
	mut state := SystemState.new[ArchetypeParams](mut world)!
	mut p := state.get(mut world)!
	assert p.q.count() == 1
	world.spawn(SB{})
	world.spawn(SA{2})
	p = state.get(mut world)!
	assert p.q.count() == 2
}

// Spike system_test.v: an exclusive `WorldAccess` gives the world; a
// read-only one coexists with other read params; an exclusive one beside
// another param is rejected.
struct ExclusiveSpawner {
mut:
	world WorldAccess
}

fn (mut s ExclusiveSpawner) run() ! {
	mut w := s.world.get_mut()
	w.spawn(SA{7})
}

struct ReadAllWithQuery {
	world WorldAccess
mut:
	q Query[QSA]
}

fn (mut s ReadAllWithQuery) run() ! {}

struct ExclusiveWithQuery {
mut:
	world WorldAccess
	q     Query[QSA]
}

fn (mut s ExclusiveWithQuery) run() ! {}

fn test_world_access_exclusive_read_only_and_rejected() {
	mut world := World.new()
	world.run_system_once(ExclusiveSpawner{})!
	assert world.query[QSA]().count(world) == 1
	world.run_system_once(ReadAllWithQuery{})!
	world.run_system_once(ExclusiveWithQuery{}) or {
		assert err.msg().contains('error[B0002]')
		return
	}
	assert false
}
