module ecs

fn cids(n int) []ComponentId {
	return []ComponentId{len: n, init: ComponentId(u32(index))}
}

// query/access.rs:1543
fn test_read_all_access_conflicts() {
	id := cids(1)
	// read_all / single write
	mut access_a := Access{}
	access_a.add_write(id[0])
	mut access_b := Access{}
	access_b.read_all()
	assert !access_b.is_compatible(&access_a)
	// read_all / read_all
	mut access_c := Access{}
	access_c.read_all()
	mut access_d := Access{}
	access_d.read_all()
	assert access_d.is_compatible(&access_c)
}

// query/access.rs:1567
fn test_access_get_conflicts() {
	id := cids(2)
	mut access_a := Access{}
	access_a.add_read(id[0])
	access_a.add_read(id[1])
	mut access_b := Access{}
	access_b.add_read(id[0])
	access_b.add_write(id[1])
	assert access_a.get_conflicts(&access_b).ids == [id[1]]
	mut access_c := Access{}
	access_c.add_write(id[0])
	access_c.add_write(id[1])
	assert access_a.get_conflicts(&access_c).ids == [id[0], id[1]]
	assert access_b.get_conflicts(&access_c).ids == [id[0], id[1]]
	mut access_d := Access{}
	access_d.add_read(id[0])
	assert access_d.get_conflicts(&access_a).is_empty()
	assert access_d.get_conflicts(&access_b).is_empty()
	assert access_d.get_conflicts(&access_c).ids == [id[0]]
}

// query/access.rs:1598
fn test_filtered_combined_access() {
	id := cids(2)
	mut access_a := FilteredAccessSet{}
	access_a.add_unfiltered_component_read(id[1])
	mut filter_b := FilteredAccess{}
	filter_b.add_write(id[1])
	conflicts := access_a.get_conflicts_single(&filter_b)
	assert conflicts.ids == [id[1]]
}

// query/access.rs:1617
fn test_filtered_access_extend() {
	id := cids(5)
	mut access_a := FilteredAccess{}
	access_a.add_read(id[0])
	access_a.add_read(id[1])
	access_a.and_with(id[2])
	mut access_b := FilteredAccess{}
	access_b.add_read(id[0])
	access_b.add_write(id[3])
	access_b.and_without(id[4])
	access_a.extend(access_b)
	mut expected := FilteredAccess{}
	expected.add_read(id[0])
	expected.add_read(id[1])
	expected.and_with(id[2])
	expected.add_write(id[3])
	expected.and_without(id[4])
	assert access_a == expected
}

// query/access.rs:1648
fn test_filtered_access_extend_or() {
	id := cids(5)
	mut access_a := FilteredAccess{}
	// Exclusive access to `(&mut A, &mut B)`.
	access_a.add_write(id[0])
	access_a.add_write(id[1])
	// Filter by `With<C>`.
	mut access_b := FilteredAccess{}
	access_b.and_with(id[2])
	// Filter by `(With<D>, Without<E>)`.
	mut access_c := FilteredAccess{}
	access_c.and_with(id[3])
	access_c.and_without(id[4])
	// Turns `access_b` into `Or<(With<C>, (With<D>, Without<D>))>`.
	access_b.append_or(access_c)
	// Applies the filters to the initial query.
	access_a.extend(access_b)
	mut expected := FilteredAccess{}
	expected.add_write(id[0])
	expected.add_write(id[1])
	// `Or<((With<A>, With<B>, With<C>), (With<A>, With<B>, With<D>, Without<E>))>`
	expected.filter_sets = [
		AccessFilters{
			with: ComponentIdSet.from([id[0], id[1], id[2]])
		},
		AccessFilters{
			with:    ComponentIdSet.from([id[0], id[1], id[3]])
			without: ComponentIdSet.from([id[4]])
		},
	]
	assert access_a == expected
}

// query/access.rs:1701 (Bevy's `try_iter_access` lists shared, exclusive
// and archetypal ids; Volery's `Access` exposes the three sets)
fn test_try_iter_component_access_simple() {
	id := cids(5)
	mut access := Access{}
	access.add_read(id[1])
	access.add_read(id[2])
	access.add_write(id[3])
	access.add_archetypal(id[4])
	shared := access.reads.difference(&access.writes)
	assert shared == [id[1], id[2]]
	assert access.writes.iter() == [id[3]]
	assert access.archetypal.iter() == [id[4]]
}

// query/access.rs:1929
fn test_component_id_set_insert_remove_clear() {
	id := cids(3)
	mut set := ComponentIdSet{}
	assert !set.contains(id[0]) && !set.contains(id[1]) && !set.contains(id[2])
	assert set.is_clear()
	set.insert(id[2])
	set.insert(id[1])
	assert !set.contains(id[0]) && set.contains(id[1]) && set.contains(id[2])
	assert !set.is_clear()
	set.remove(id[1])
	assert !set.contains(id[0]) && !set.contains(id[1]) && set.contains(id[2])
	assert !set.is_clear()
	set.insert(id[2])
	set.insert(id[1])
	assert !set.contains(id[0]) && set.contains(id[1]) && set.contains(id[2])
	set.clear()
	assert !set.contains(id[0]) && !set.contains(id[1]) && !set.contains(id[2])
	assert set.is_clear()
}

// query/access.rs:1965
fn test_component_id_set_remove_out_of_range() {
	id := cids(3)
	mut set := ComponentIdSet{}
	set.remove(id[1])
	set.insert(id[0])
	set.remove(ComponentId(700))
	assert set.iter() == [id[0]]
}

// query/access.rs:1979
fn test_component_id_set_is_subset_is_disjoint() {
	id := cids(6)
	set_1234 := ComponentIdSet.from([id[1], id[2], id[3], id[4]])
	set_23 := ComponentIdSet.from([id[2], id[3]])
	set_45 := ComponentIdSet.from([id[4], id[5]])
	assert set_23.is_subset(&set_1234)
	assert !set_1234.is_subset(&set_23)
	assert set_23.is_disjoint(&set_45)
	assert set_45.is_disjoint(&set_23)
	assert !set_1234.is_disjoint(&set_23)
	assert !set_23.is_disjoint(&set_1234)
}

// query/access.rs:1999
fn test_component_id_set_union_intersection_difference() {
	id := cids(4)
	set_13 := ComponentIdSet.from([id[1], id[3]])
	set_23 := ComponentIdSet.from([id[2], id[3]])
	assert set_13.union(&set_23) == [id[1], id[3], id[2]]
	assert set_23.union(&set_13) == [id[2], id[3], id[1]]
	assert set_13.intersection(&set_23) == [id[3]]
	assert set_23.intersection(&set_13) == [id[3]]
	assert set_13.difference(&set_23) == [id[1]]
	assert set_23.difference(&set_13) == [id[2]]
}

// query/access.rs:2017
fn test_component_id_set_union_intersection_difference_with() {
	id := cids(4)
	set_13 := ComponentIdSet.from([id[1], id[3]])
	set_23 := ComponentIdSet.from([id[2], id[3]])
	mut s := ComponentIdSet.from(set_13.iter())
	s.union_with(&set_23)
	assert s.iter() == [id[1], id[2], id[3]]
	s = ComponentIdSet.from(set_23.iter())
	s.union_with(&set_13)
	assert s.iter() == [id[1], id[2], id[3]]
	s = ComponentIdSet.from(set_13.iter())
	s.intersect_with(&set_23)
	assert s.iter() == [id[3]]
	s = ComponentIdSet.from(set_23.iter())
	s.intersect_with(&set_13)
	assert s.iter() == [id[3]]
	s = ComponentIdSet.from(set_13.iter())
	s.difference_with(&set_23)
	assert s.iter() == [id[1]]
	s = ComponentIdSet.from(set_23.iter())
	s.difference_with(&set_13)
	assert s.iter() == [id[2]]
}

struct C1 {}

struct ReadC1 {
	c &C1
}

struct WriteC1 {
mut:
	c &C1
}

struct ReadReadC1 {
	a &C1
	b &C1
}

struct ReadWriteC1 {
	a &C1
mut:
	b &C1
}

struct WriteReadC1 {
	b &C1
mut:
	a &C1
}

struct WriteWriteC1 {
mut:
	a &C1
	b &C1
}

// query/access_iter.rs:357
fn test_simple_compatible() {
	mut world := World.new()
	world.try_query[WriteC1]()!
	world.try_query[ReadC1]()!
	world.try_query[ReadReadC1]()!
}

// query/access_iter.rs:365, :371, :377. Bevy panics with "conflicts"; V
// tests cannot catch a panic, so these check `try_query`'s error.
fn test_conflict_component_read_conflicts_write() {
	mut world := World.new()
	world.try_query[ReadWriteC1]() or {
		assert err.msg().contains('conflicts')
		return
	}
	assert false
}

fn test_conflict_component_write_conflicts_read() {
	mut world := World.new()
	world.try_query[WriteReadC1]() or {
		assert err.msg().contains('conflicts')
		return
	}
	assert false
}

fn test_conflict_component_write_conflicts_write() {
	mut world := World.new()
	world.try_query[WriteWriteC1]() or {
		assert err.msg().contains('conflicts')
		return
	}
	assert false
}

// entity_disabling.rs:255
fn test_filters_modify_access() {
	id := cids(4)
	id_1, id_2, id_4 := id[1], id[2], id[3]
	mut filters := DefaultQueryFilters{}
	filters.register_disabling_component(id_1)
	// A component access with an unrelated component
	mut component_access := FilteredAccess{}
	component_access.access.add_read(id_2)
	mut applied := component_access
	applied.filter_sets = component_access.filter_sets.map(AccessFilters{ with: ComponentIdSet.from(it.with.iter()), without: ComponentIdSet.from(it.without.iter()) })
	filters.modify_access(mut applied)
	assert applied.with_filters().len == 0
	assert applied.without_filters() == [id_1]
	// We add a with filter, now we expect to see both filters
	component_access.and_with(id_4)
	applied = copy_access(component_access)
	filters.modify_access(mut applied)
	assert applied.with_filters() == [id_4]
	assert applied.without_filters() == [id_1]
	copy := copy_access(component_access)
	// We add a rule targeting a default component, that filter should no
	// longer be added
	component_access.and_with(id_1)
	applied = copy_access(component_access)
	filters.modify_access(mut applied)
	assert applied.with_filters() == [id_1, id_4]
	assert applied.without_filters().len == 0
	// Archetypal access should also filter rules
	component_access = copy_access(copy)
	component_access.access.add_archetypal(id_1)
	applied = copy_access(component_access)
	filters.modify_access(mut applied)
	assert applied.with_filters() == [id_4]
	assert applied.without_filters().len == 0
}

// copy_access deep-copies an access (V copies structs shallowly, so the
// bitset word arrays would be shared; Bevy's `clone` is deep).
fn copy_access(f FilteredAccess) FilteredAccess {
	return FilteredAccess{
		access:      Access{
			reads:      ComponentIdSet.from(f.access.reads.iter())
			writes:     ComponentIdSet.from(f.access.writes.iter())
			archetypal: ComponentIdSet.from(f.access.archetypal.iter())
			read_all:   f.access.read_all
			write_all:  f.access.write_all
		}
		required:    ComponentIdSet.from(f.required.iter())
		filter_sets: f.filter_sets.map(AccessFilters{
			with:    ComponentIdSet.from(it.with.iter())
			without: ComponentIdSet.from(it.without.iter())
		})
	}
}

struct QW1 {
	w With[C1]
mut:
	c &C1
}

struct WithoutC1 {}

struct QW2 {
	n Without[C1]
mut:
	c &WithoutC1
}

// Two queries conflict unless their clauses rule each other out.
fn test_filtered_access_disjointness() {
	mut world := World.new()
	a := world.query[WriteC1]().plan.access
	b := world.query[ReadC1]().plan.access
	assert !a.is_compatible(&b)
	assert a.get_conflicts(&b).ids == [world.component_id[C1]()?]
	c := world.query[QW1]().plan.access
	d := world.query[QW2]().plan.access
	assert c.is_compatible(&d)
}
