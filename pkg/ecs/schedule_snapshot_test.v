module ecs

struct SnapPos {
	x f32
}

struct SnapWriteA {
mut:
	q Query[SnapRowMut]
}

struct SnapRowMut {
mut:
	p &SnapPos
}

fn (mut s SnapWriteA) run() ! {}

struct SnapWriteB {
mut:
	q Query[SnapRowMut]
}

fn (mut s SnapWriteB) run() ! {}

struct SnapRead {
	q Query[SnapRow]
}

struct SnapRow {
	p &SnapPos
}

fn (mut s SnapRead) run() ! {}

struct SnapCond {}

fn (mut c SnapCond) run() !bool {
	return true
}

enum SnapSet {
	a
}

fn test_snapshot() {
	mut w := World.new()
	mut s := Schedule.new(schedule_label('Snap'))
	s.add_systems(system(SnapWriteA{}).in_set(set(SnapSet.a)))
	s.add_systems(system(SnapWriteB{}))
	s.add_systems(system(SnapRead{}).after(system_set[SnapWriteA]()))
	s.configure_sets(set(SnapSet.a).run_if(condition(SnapCond{})))
	w.add_schedule(s)
	snap := w.schedule_snapshot(schedule_label('Snap'))!
	assert snap.name == 'Snap'
	names := snap.systems.map(it.name)
	assert names.len == 3
	ia := names.index(names.filter(it.contains('SnapWriteA'))[0])
	ib := names.index(names.filter(it.contains('SnapWriteB'))[0])
	ir := names.index(names.filter(it.contains('SnapRead'))[0])
	assert !snap.systems[ia].exclusive && !snap.systems[ia].apply_deferred
	assert snap.systems[ia].filtered_accesses.len == 1
	// The set and its condition.
	set_names := snap.sets.map(it.name)
	si := set_names.index(set_names.filter(it.ends_with('SnapSet.a'))[0] or { '' })
	assert si >= 0
	assert snap.sets[si].conditions.len == 1
	assert snap.hierarchy.any(it.from == ScheduleNodeRef{true, si}
		&& it.to == ScheduleNodeRef{false, ia})
	// SnapRead runs after SnapWriteA's type set.
	assert snap.dependency.any(it.to == ScheduleNodeRef{false, ir})
	// A and B both write SnapPos with no order: one ambiguity; B and the
	// reader conflict too.
	pair := snap.conflicts.filter((it.system_1 == ia && it.system_2 == ib)
		|| (it.system_1 == ib && it.system_2 == ia))
	assert pair.len == 1
	assert !pair[0].all
	assert pair[0].components == [w.register_component[SnapPos]()]
	assert w.schedule_labels().map(it.name) == ['Snap']
}
