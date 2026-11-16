module ecs

// --- graph (schedule/graph) ---

fn tn(i int) u64 {
	return u64(i)
}

// Bevy's dag.rs tests use `Key` and `Value` nodes; here keys are set nodes
// and values system nodes.
fn knode(i int) u64 {
	return node_set(i)
}

fn vnode(i int) u64 {
	return node_system(i)
}

// schedule/graph/dag.rs:746
fn test_mark_dirty() {
	mut d1 := Dag{}
	d1.add_node(tn(1))
	assert d1.is_dirty()
	mut d2 := Dag{}
	d2.add_edge(tn(1), tn(2))
	assert d2.is_dirty()
	mut d3 := Dag{}
	d3.toposort()!
	_ = d3.graph_mut()
	assert d3.is_dirty()
}

// schedule/graph/dag.rs:770
fn test_toposort() {
	mut dag := Dag{}
	dag.add_edge(tn(1), tn(2))
	dag.add_edge(tn(2), tn(3))
	dag.add_edge(tn(1), tn(3))
	assert dag.toposort()! == [tn(1), tn(2), tn(3)]
	assert dag.get_toposort()? == [tn(1), tn(2), tn(3)]
}

// schedule/graph/dag.rs:787
fn test_analyze() {
	mut dag1 := Dag{}
	dag1.add_edge(tn(1), tn(2))
	dag1.add_edge(tn(2), tn(3))
	dag1.add_edge(tn(1), tn(3)) // redundant edge
	a1 := dag1.analyze()!
	assert a1.connected(tn(1), tn(2))
	assert a1.connected(tn(2), tn(3))
	assert a1.connected(tn(1), tn(3))
	assert !a1.connected(tn(2), tn(1))
	assert !a1.connected(tn(3), tn(2))
	assert !a1.connected(tn(3), tn(1))
	assert a1.is_transitive_edge(tn(1), tn(3))
	if _ := a1.check_for_redundant_edges() {
		assert false
	}
	mut dag2 := Dag{}
	dag2.add_edge(tn(3), tn(4))
	a2 := dag2.analyze()!
	a2.check_for_redundant_edges()!
	a1.check_for_cross_dependencies(&a2)!
	mut dag3 := Dag{}
	dag3.add_edge(tn(1), tn(2))
	a3 := dag3.analyze()!
	if _ := a1.check_for_cross_dependencies(&a3) {
		assert false
	}
	dag1.remove_redundant_edges(&a1)
	a1b := dag1.analyze()!
	a1b.check_for_redundant_edges()!
}

// schedule/graph/dag.rs:911
fn test_group_by_key() {
	mut dag := Dag{}
	dag.add_edge(knode(1), vnode(10))
	dag.add_edge(knode(1), vnode(11))
	dag.add_edge(knode(2), vnode(20))
	dag.add_edge(knode(2), knode(1))
	dag.add_edge(vnode(10), vnode(11))
	groups := dag.group_by_key(node_is_set)!
	assert groups.len == 2
	g1 := groups[knode(1)]
	assert vnode(10) in g1 && vnode(11) in g1
	g2 := groups[knode(2)]
	assert vnode(10) in g2 && vnode(11) in g2 && vnode(20) in g2
}

// schedule/graph/dag.rs:933
fn test_flatten() {
	mut dag := Dag{}
	dag.add_edge(knode(1), vnode(10))
	dag.add_edge(knode(1), vnode(11))
	dag.add_edge(knode(2), vnode(20))
	dag.add_edge(knode(2), vnode(21))
	dag.add_edge(vnode(30), knode(1))
	dag.add_edge(knode(1), vnode(40))
	groups := dag.group_by_key(node_is_set)!
	// Bevy flattens the hierarchy's member edges away and keeps the
	// dependency edges through the group.
	mut dep := DiGraph{}
	dep.add_edge(vnode(30), knode(1))
	dep.add_edge(knode(1), vnode(40))
	for n in [vnode(10), vnode(11), vnode(20), vnode(21)] {
		dep.add_node(n)
	}
	flat := flatten_groups(dep, groups, node_is_set)
	for n in [10, 11, 20, 21, 30, 40] {
		assert flat.contains_node(vnode(n))
	}
	assert flat.contains_edge(vnode(30), vnode(10))
	assert flat.contains_edge(vnode(30), vnode(11))
	assert flat.contains_edge(vnode(10), vnode(40))
	assert flat.contains_edge(vnode(11), vnode(40))
}

// schedule/graph/dag.rs:988
fn test_overlapping_groups() {
	mut dag := Dag{}
	dag.add_edge(knode(1), vnode(10))
	dag.add_edge(knode(1), vnode(11))
	dag.add_edge(knode(2), vnode(11)) // overlap
	dag.add_edge(knode(2), vnode(20))
	dag.add_edge(knode(1), knode(2))
	groups := dag.group_by_key(node_is_set)!
	analysis := dag.analyze()!
	if _ := analysis.check_for_overlapping_groups(groups) {
		assert false
	}
}

// schedule/graph/dag.rs:1004
fn test_disjoint_groups() {
	mut dag := Dag{}
	dag.add_edge(knode(1), vnode(10))
	dag.add_edge(knode(1), vnode(11))
	dag.add_edge(knode(2), vnode(20))
	dag.add_edge(knode(2), vnode(21))
	groups := dag.group_by_key(node_is_set)!
	analysis := dag.analyze()!
	analysis.check_for_overlapping_groups(groups)!
}

// schedule/graph/graph_map.rs:563
fn test_node_order_preservation() {
	mut g := DiGraph{}
	for i in 1 .. 5 {
		g.add_node(vnode(i))
	}
	assert g.nodes() == [vnode(1), vnode(2), vnode(3), vnode(4)]
	g.remove_node(vnode(1))
	assert g.nodes() == [vnode(4), vnode(2), vnode(3)]
	g.remove_node(vnode(4))
	assert g.nodes() == [vnode(3), vnode(2)]
	g.remove_node(vnode(2))
	assert g.nodes() == [vnode(3)]
	g.remove_node(vnode(3))
	assert g.nodes() == []u64{}
}

// schedule/graph/graph_map.rs:611
fn test_strongly_connected_components() {
	mut g := DiGraph{}
	g.add_edge(vnode(1), vnode(2))
	g.add_edge(vnode(2), vnode(1))
	g.add_edge(vnode(2), vnode(3))
	g.add_edge(vnode(3), vnode(2))
	g.add_edge(vnode(4), vnode(5))
	g.add_edge(vnode(5), vnode(4))
	g.add_edge(vnode(6), vnode(2))
	assert g.iter_sccs() == [[vnode(3), vnode(2), vnode(1)], [vnode(5), vnode(4)], [vnode(6)]]
}

// schedule/graph/tarjan_scc.rs:264
fn test_a_b_c_a() {
	mut g := DiGraph{}
	g.add_node(tn(1))
	g.add_node(tn(2))
	g.add_node(tn(3))
	g.add_edge(tn(1), tn(2))
	g.add_edge(tn(2), tn(3))
	g.add_edge(tn(3), tn(1))
	sccs := g.iter_sccs()
	assert sccs.len == 1
	assert sccs[0].len == 3
	for n in [1, 2, 3] {
		assert tn(n) in sccs[0]
	}
}

// --- systems used by the schedule tests ---

struct SystemOrder {
mut:
	v []u32
}

struct FnSys {
	tag u32
mut:
	order ResMut[SystemOrder]
}

fn (mut s FnSys) run() ! {
	mut o := s.order.get_mut()
	o.v << s.tag
}

struct NamedSys {
mut:
	order ResMut[SystemOrder]
}

fn (mut s NamedSys) run() ! {
	mut o := s.order.get_mut()
	o.v << max_u32
}

struct ExSys {
	tag u32
mut:
	world WorldAccess
}

fn (mut s ExSys) run() ! {
	mut w := s.world.get_mut()
	mut o := w.resource_mut[SystemOrder]()
	mut v := o.get_mut()
	v.v << s.tag
}

struct NamedExSys {
mut:
	world WorldAccess
}

fn (mut s NamedExSys) run() ! {
	mut w := s.world.get_mut()
	mut o := w.resource_mut[SystemOrder]()
	mut v := o.get_mut()
	v.v << max_u32
}

fn fsys(tag u32) SystemConfig {
	return system(FnSys{
		tag: tag
	})
}

fn exsys(tag u32) SystemConfig {
	return system(ExSys{
		tag: tag
	})
}

enum TestSystems {
	a
	b
	c
	x
}

fn order_of(w &World) []u32 {
	return w.resource[SystemOrder]().v
}

// schedule/mod.rs:97
fn test_run_system() {
	mut world := World.new()
	mut schedule := Schedule.new(default_schedule_label)
	world.init_resource[SystemOrder]()
	schedule.add_systems(fsys(0))
	schedule.run(mut world)
	assert order_of(world) == [u32(0)]
}

// schedule/mod.rs:110
fn test_run_exclusive_system() {
	mut world := World.new()
	mut schedule := Schedule.new(default_schedule_label)
	world.init_resource[SystemOrder]()
	schedule.add_systems(exsys(0))
	schedule.run(mut world)
	assert order_of(world) == [u32(0)]
}

struct TestResource {
mut:
	v bool
}

struct ChangeHistory {
mut:
	v []bool
}

struct ExclusiveChangeSystem {
mut:
	world WorldAccess
}

fn (mut s ExclusiveChangeSystem) run() ! {
	mut w := s.world.get_mut()
	changed := w.is_resource_changed[TestResource]()
	mut h := w.resource_mut[ChangeHistory]()
	mut hv := h.get_mut()
	hv.v << changed
}

// schedule/mod.rs:123
fn test_exclusive_system_change_detection() {
	mut world := World.new()
	mut schedule := Schedule.new(default_schedule_label)
	world.init_resource[TestResource]()
	world.init_resource[ChangeHistory]()
	schedule.add_systems(system(ExclusiveChangeSystem{}))
	schedule.run(mut world)
	schedule.run(mut world)
	mut r := world.resource_mut[TestResource]()
	mut rv := r.get_mut()
	rv.v = true
	schedule.run(mut world)
	assert world.resource[ChangeHistory]().v == [true, false, true]
}

// schedule/mod.rs:199
fn test_order_systems() {
	mut world := World.new()
	mut schedule := Schedule.new(default_schedule_label)
	world.init_resource[SystemOrder]()
	named := system_set[NamedSys]()
	schedule.add_systems(group([system(NamedSys{}), fsys(1).before(named),
		fsys(0).after(named).in_set(set(TestSystems.a))]))
	schedule.run(mut world)
	assert order_of(world) == [u32(1), max_u32, 0]
	world.insert_resource(SystemOrder{})
	schedule.configure_sets(set(TestSystems.a).after(named))
	schedule.add_systems(group([fsys(3).before(set(TestSystems.a)).after(named),
		fsys(4).after(set(TestSystems.a))]))
	schedule.run(mut world)
	assert order_of(world) == [u32(1), max_u32, 3, 0, 4]
}

// schedule/mod.rs:237
fn test_order_exclusive_systems() {
	mut world := World.new()
	mut schedule := Schedule.new(default_schedule_label)
	world.init_resource[SystemOrder]()
	named := system_set[NamedExSys]()
	schedule.add_systems(group([system(NamedExSys{}), exsys(1).before(named), exsys(0).after(named)]))
	schedule.run(mut world)
	assert order_of(world) == [u32(1), max_u32, 0]
}

// schedule/mod.rs:254
fn test_add_systems_correct_order() {
	mut world := World.new()
	mut schedule := Schedule.new(default_schedule_label)
	world.init_resource[SystemOrder]()
	schedule.add_systems(chain([fsys(0), fsys(1), exsys(2), fsys(3)]))
	schedule.run(mut world)
	assert order_of(world) == [u32(0), 1, 2, 3]
}

// schedule/mod.rs:275
fn test_add_systems_correct_order_nested() {
	mut world := World.new()
	mut schedule := Schedule.new(default_schedule_label)
	world.init_resource[SystemOrder]()
	schedule.add_systems(chain([chain([fsys(0), fsys(1)]), fsys(2), chain([fsys(3), fsys(4)]),
		group([fsys(5), group([fsys(6), fsys(7)])]), group([chain([fsys(8), fsys(9)]), fsys(10)])]))
	schedule.run(mut world)
	order := order_of(world)
	assert order[0..5] == [u32(0), 1, 2, 3, 4], 'first five items should be exactly ordered'
	unordered := order[5..8]
	assert 5 in unordered && 6 in unordered && 7 in unordered
	partially := order[8..11]
	assert partially == [u32(8), 9, 10] || partially == [u32(10), 8, 9]
	assert order.len == 11
}

fn build_error(mut schedule Schedule) ScheduleBuildErrorKind {
	mut world := World.new()
	schedule.initialize(mut world) or {
		if err is ScheduleBuildError {
			return err.kind
		}
		panic('not a build error: ${err}')
	}
	panic('expected a build error')
}

// schedule/mod.rs:629
fn test_dependency_loop() {
	mut schedule := Schedule.new(default_schedule_label)
	schedule.configure_sets(set(TestSystems.x).after(set(TestSystems.x)))
	assert build_error(mut schedule) == .dependency_loop
}

// schedule/mod.rs:643
fn test_dependency_loop_from_chain() {
	mut schedule := Schedule.new(default_schedule_label)
	schedule.configure_sets(chain_sets([set(TestSystems.x), set(TestSystems.x)]))
	assert build_error(mut schedule) == .dependency_loop
}

struct Foo {}

fn (mut s Foo) run() ! {}

struct Bar {}

fn (mut s Bar) run() ! {}

// schedule/mod.rs:657
fn test_dependency_cycle() {
	mut schedule := Schedule.new(default_schedule_label)
	schedule.configure_sets(set(TestSystems.a).after(set(TestSystems.b)))
	schedule.configure_sets(set(TestSystems.b).after(set(TestSystems.a)))
	assert build_error(mut schedule) == .dependency_cycle
	mut s2 := Schedule.new(default_schedule_label)
	s2.add_systems(group([system(Foo{}).after(system_set[Bar]()),
		system(Bar{}).after(system_set[Foo]())]))
	// The cycle runs through the systems' type sets, so it is found before
	// flattening.
	kind := build_error(mut s2)
	assert kind in [.dependency_cycle, .flat_dependency_cycle]
}

// schedule/mod.rs:689
fn test_hierarchy_loop() {
	mut schedule := Schedule.new(default_schedule_label)
	schedule.configure_sets(set(TestSystems.x).in_set(set(TestSystems.x)))
	assert build_error(mut schedule) == .hierarchy_loop
}

// schedule/mod.rs:703
fn test_hierarchy_cycle() {
	mut schedule := Schedule.new(default_schedule_label)
	schedule.configure_sets(set(TestSystems.a).in_set(set(TestSystems.b)))
	schedule.configure_sets(set(TestSystems.b).in_set(set(TestSystems.a)))
	assert build_error(mut schedule) == .hierarchy_cycle
}

// schedule/mod.rs:720 (the `ambiguous_with` half is Phase 3)
fn test_system_type_set_ambiguity() {
	mut world := World.new()
	mut schedule := Schedule.new(default_schedule_label)
	schedule.add_systems(group([system(Foo{}), system(Bar{}).after(system_set[Foo]())]))
	schedule.initialize(mut world)!
	schedule.add_systems(system(Foo{}))
	schedule.initialize(mut world) or {
		assert (err as ScheduleBuildError).kind == .system_type_set_ambiguity
		return
	}
	assert false
}

// schedule/mod.rs:762 (Bevy panics in `configure_sets`; Volery reports
// the error when the schedule is built)
fn test_configure_system_type_set() {
	mut schedule := Schedule.new(default_schedule_label)
	schedule.configure_sets(system_set[Foo]())
	assert build_error(mut schedule) == .configure_system_type_set
}

// schedule/mod.rs:798
fn test_cross_dependency() {
	mut schedule := Schedule.new(default_schedule_label)
	schedule.configure_sets(set(TestSystems.b).in_set(set(TestSystems.a)))
	schedule.configure_sets(set(TestSystems.b).after(set(TestSystems.a)))
	assert build_error(mut schedule) == .cross_dependency
}

// schedule/mod.rs:813
fn test_sets_have_order_but_intersect() {
	mut schedule := Schedule.new(default_schedule_label)
	schedule.add_systems(system(Foo{}).in_set(set(TestSystems.a)).in_set(set(TestSystems.c)))
	schedule.configure_sets(group_sets([IntoSetConfigs(set(TestSystems.a)),
		set(TestSystems.b).after(set(TestSystems.a)), set(TestSystems.c).after(set(TestSystems.b))]))
	assert build_error(mut schedule) == .sets_have_order_but_intersect
}

// schedule/node.rs:927 (Bevy's `Systems` store: systems are kept with no
// run conditions in Phase 2)
fn test_systems() {
	mut schedule := Schedule.new(default_schedule_label)
	schedule.add_systems(group([system(Foo{}), system(Bar{})]))
	mut world := World.new()
	schedule.initialize(mut world)!
	assert schedule.executable_systems().len == 2
	assert schedule.graph().systems.len == 2
}

// schedule/schedule.rs:2773
fn test_get_a_system_key() {
	mut schedule := Schedule.new(default_schedule_label)
	schedule.add_systems(system(Foo{}))
	mut world := World.new()
	schedule.initialize(mut world)!
	assert schedule.graph().systems_in_set(system_set[Foo]())!.len == 1
}

enum TestSet {
	first
	second
}

// schedule/schedule.rs:2789
fn test_get_system_keys_in_set() {
	mut schedule := Schedule.new(default_schedule_label)
	schedule.add_systems(group([system(Foo{}), system(Bar{})]).in_set(set(TestSet.first)))
	mut world := World.new()
	schedule.initialize(mut world)!
	assert schedule.graph().systems_in_set(set(TestSet.first))!.len == 2
}

// schedule/schedule.rs:2806
fn test_get_system_keys_with_same_name() {
	mut schedule := Schedule.new(default_schedule_label)
	schedule.add_systems(group([system(Foo{}), system(Foo{})]))
	mut world := World.new()
	schedule.initialize(mut world)!
	assert schedule.graph().systems_in_set(system_set[Foo]())!.len == 2
}

// schedule/set.rs:547, :556 (Bevy compares `into_system_set` with the
// system's default set: here, the type set of the system's config)
fn test_system_set_matches_default_system_set() {
	cfg := system(Foo{})
	assert type_set_of(cfg.system) == system_set[Foo]()
}

fn test_system_set_matches_default_system_set_exclusive() {
	cfg := system(ExSys{})
	assert type_set_of(cfg.system) == system_set[ExSys]()
}

// --- executor and sync points ---

struct Resource1 {}

struct Resource2 {}

struct InsertR1 {
mut:
	commands Commands
}

fn (mut s InsertR1) run() ! {
	s.commands.insert_resource(Resource1{})
}

struct InsertR2 {
mut:
	commands Commands
}

fn (mut s InsertR2) run() ! {
	s.commands.insert_resource(Resource2{})
}

struct ReadR1 {
mut:
	r Res[Resource1]
}

fn (mut s ReadR1) run() ! {}

struct ReadR1R2 {
mut:
	r1 Res[Resource1]
	r2 Res[Resource2]
}

fn (mut s ReadR1R2) run() ! {}

struct Nothing {}

fn (mut s Nothing) run() ! {}

// schedule/schedule.rs:2029
fn test_inserts_a_sync_point() {
	mut schedule := Schedule.new(default_schedule_label)
	mut world := World.new()
	schedule.add_systems(chain([system(InsertR1{}), system(ReadR1{})]))
	schedule.run(mut world)
	assert schedule.executable_systems().len == 3
}

// schedule/schedule.rs:2046
fn test_explicit_sync_point_used_as_auto_sync_point() {
	mut schedule := Schedule.new(default_schedule_label)
	mut world := World.new()
	schedule.add_systems(chain([system(InsertR1{}), system(ReadR1{})]))
	schedule.add_systems(chain([system(Nothing{}), apply_deferred(), system(Nothing{})]))
	schedule.run(mut world)
	assert schedule.executable_systems().len == 5
}

// schedule/schedule.rs:2148
fn test_merges_sync_points_into_one() {
	mut schedule := Schedule.new(default_schedule_label)
	mut world := World.new()
	schedule.add_systems(chain([group([system(InsertR1{}), system(InsertR2{})]), system(ReadR1R2{})]))
	schedule.run(mut world)
	assert schedule.executable_systems().len == 4
	schedule.add_systems(group([chain([
		group([system(InsertR1{}), system(InsertR2{})]),
		system(ReadR1R2{}),
	])]))
	schedule.run(mut world)
	assert schedule.executable_systems().len == 7
}

// schedule/schedule.rs:2182
fn test_adds_multiple_consecutive_syncs() {
	mut schedule := Schedule.new(default_schedule_label)
	mut world := World.new()
	schedule.add_systems(chain([system(InsertR1{}), system(InsertR2{}), system(ReadR1R2{})]))
	schedule.run(mut world)
	assert schedule.executable_systems().len == 5
}

struct AssertNoR1 {
mut:
	r Res[Resource1] @[optional]
}

fn (mut s AssertNoR1) run() ! {
	assert s.r.opt() == none
}

// schedule/schedule.rs:2257
fn test_disable_auto_sync_points() {
	mut schedule := Schedule.new(default_schedule_label)
	schedule.set_build_settings(ScheduleBuildSettings{
		auto_insert_apply_deferred: false
	})
	mut world := World.new()
	schedule.add_systems(chain([system(InsertR1{}), system(AssertNoR1{})]))
	schedule.run(mut world)
	assert schedule.executable_systems().len == 2
}

struct CheckSystemRan {
mut:
	v int
}

struct CountRan {
mut:
	ran ResMut[CheckSystemRan]
}

fn (mut s CountRan) run() ! {
	mut r := s.ran.get_mut()
	r.v++
}

struct FirstSys {
mut:
	ran ResMut[CheckSystemRan]
}

fn (mut s FirstSys) run() ! {
	mut r := s.ran.get_mut()
	assert r.v == 0
	r.v++
}

struct SecondSys {
mut:
	ran ResMut[CheckSystemRan]
}

fn (mut s SecondSys) run() ! {
	mut r := s.ran.get_mut()
	assert r.v == 1
	r.v++
}

const test_schedule = schedule_label('TestSchedule')

// schedule/schedule.rs:2628
fn test_add_systems_to_existing_schedule() {
	mut schedules := Schedules{}
	schedules.insert(Schedule.new(test_schedule))
	schedules.add_systems(test_schedule, system(CountRan{}))
	mut world := World.new()
	world.insert_resource(CheckSystemRan{0})
	world.insert_resource(schedules)
	world.run_schedule(test_schedule)
	assert world.resource[CheckSystemRan]().v == 1
}

// schedule/schedule.rs:2648
fn test_add_systems_to_non_existing_schedule() {
	mut schedules := Schedules{}
	schedules.add_systems(test_schedule, system(CountRan{}))
	mut world := World.new()
	world.insert_resource(CheckSystemRan{0})
	world.insert_resource(schedules)
	world.run_schedule(test_schedule)
	assert world.resource[CheckSystemRan]().v == 1
}

// schedule/schedule.rs:2672
fn test_configure_set_on_existing_schedule() {
	mut schedules := Schedules{}
	schedules.insert(Schedule.new(test_schedule))
	schedules.configure_sets(test_schedule, chain_sets([set(TestSet.first), set(TestSet.second)]))
	schedules.add_systems(test_schedule, system(FirstSys{}).in_set(set(TestSet.first)))
	schedules.add_systems(test_schedule, system(SecondSys{}).in_set(set(TestSet.second)))
	mut world := World.new()
	world.insert_resource(CheckSystemRan{0})
	world.insert_resource(schedules)
	world.run_schedule(test_schedule)
	assert world.resource[CheckSystemRan]().v == 2
}

// schedule/schedule.rs:2710
fn test_configure_set_on_new_schedule() {
	mut schedules := Schedules{}
	schedules.configure_sets(test_schedule, chain_sets([set(TestSet.first), set(TestSet.second)]))
	schedules.add_systems(test_schedule, system(FirstSys{}).in_set(set(TestSet.first)))
	schedules.add_systems(test_schedule, system(SecondSys{}).in_set(set(TestSet.second)))
	mut world := World.new()
	world.insert_resource(CheckSystemRan{0})
	world.insert_resource(schedules)
	world.run_schedule(test_schedule)
	assert world.resource[CheckSystemRan]().v == 2
}

struct Flag {
mut:
	v bool
}

struct SetFlag {
mut:
	flag ResMut[Flag]
}

fn (mut s SetFlag) run() ! {
	mut fl := s.flag.get_mut()
	fl.v = true
}

// schedule/set.rs:308
fn test_schedule_label() {
	a := schedule_label('A')
	b := schedule_label('B')
	mut world := World.new()
	mut schedule := Schedule.new(a)
	schedule.add_systems(system(SetFlag{}))
	world.add_schedule(schedule)
	world.insert_resource(Flag{false})
	world.run_schedule(schedule_label('A'))
	assert world.resource[Flag]().v
	assert a != b
}

// --- executor validation ---

struct TestComponent {}

struct QTest {
	t &TestComponent
}

struct Counter {
mut:
	v int
}

struct SingleCounts {
mut:
	s Single[QTest]
	c ResMut[Counter]
}

fn (mut s SingleCounts) run() ! {
	mut c := s.c.get_mut()
	c.v++
}

struct PopulatedCounts {
mut:
	p Populated[QTest]
	c ResMut[Counter]
}

fn (mut s PopulatedCounts) run() ! {
	mut c := s.c.get_mut()
	c.v++
}

// schedule/executor/mod.rs:361, :368 (the multi-threaded variant runs on
// the single-threaded executor)
fn test_single_and_populated_skipped_and_run() {
	mut world := World.new()
	world.init_resource[Counter]()
	mut schedule := Schedule.new(default_schedule_label)
	schedule.add_systems(group([system(SingleCounts{}), system(PopulatedCounts{})]))
	schedule.run(mut world)
	assert world.resource[Counter]().v == 0
	world.spawn(TestComponent{})
	schedule.run(mut world)
	assert world.resource[Counter]().v == 2
}

fn test_single_and_populated_skipped_and_run_multithreaded() {
	test_single_and_populated_skipped_and_run()
}

@[heap]
struct Seen {
mut:
	errors []string
}

struct MissingRes {}

struct NeedsMissing {
mut:
	r Res[MissingRes]
}

fn (mut s NeedsMissing) run() ! {}

// schedule/executor/mod.rs:400, :411. Bevy's default handler panics on
// the validation failure; this installs a recording handler to see the
// same error without the panic.
fn test_missing_resource_panics() {
	mut world := World.new()
	mut schedule := Schedule.new(default_schedule_label)
	mut seen := &Seen{}
	schedule.error_handler = fn [mut seen] (err IError, system string) {
		if err is Skipped {
			return
		}
		seen.errors << handler_message(err, system)
	}
	schedule.add_systems(system(NeedsMissing{}))
	schedule.run(mut world)
	assert seen.errors.len == 1
	assert seen.errors[0].contains('Resource does not exist')
}

fn test_missing_resource_panics_multi_threaded() {
	test_missing_resource_panics()
}

struct SkipsSingle {
mut:
	s   Single[QTest]
	ran &bool = unsafe { nil }
}

fn (mut s SkipsSingle) run() ! {
	unsafe {
		*s.ran = true
	}
}

// schedule/executor/mod.rs:847, :854
fn test_validation_skips_system_in_schedule() {
	mut world := World.new()
	mut ran := false
	mut schedule := Schedule.new(default_schedule_label)
	schedule.add_systems(system(SkipsSingle{
		ran: &ran
	}))
	schedule.run(mut world)
	assert !ran
}

fn test_validation_skips_system_in_schedule_multithreaded() {
	test_validation_skips_system_in_schedule()
}

struct Flipper {
	v bool
}

struct AddedCount {
mut:
	v int
}

struct ChangedCount {
mut:
	v int
}

struct IncrOnFlip {
mut:
	value   Res[Flipper]
	changed ResMut[ChangedCount]
	added   ResMut[AddedCount]
}

fn (mut s IncrOnFlip) run() ! {
	if s.value.is_added() {
		mut a := s.added.get_mut()
		a.v++
	}
	if s.value.is_changed() {
		mut c := s.changed.get_mut()
		c.v++
	}
}

struct ClearTrackers {
mut:
	world WorldAccess
}

fn (mut s ClearTrackers) run() ! {
	mut w := s.world.get_mut()
	w.clear_trackers()
}

// system/mod.rs:578
fn test_changed_resource_system() {
	mut world := World.new()
	world.insert_resource(Flipper{false})
	world.insert_resource(AddedCount{0})
	world.insert_resource(ChangedCount{0})
	mut schedule := Schedule.new(default_schedule_label)
	schedule.add_systems(chain([system(IncrOnFlip{}), apply_deferred(), system(ClearTrackers{})]))
	schedule.run(mut world)
	assert world.resource[AddedCount]().v == 1
	assert world.resource[ChangedCount]().v == 1
	schedule.run(mut world)
	assert world.resource[AddedCount]().v == 1
	assert world.resource[ChangedCount]().v == 1
	world.insert_resource(Flipper{true})
	schedule.run(mut world)
	assert world.resource[AddedCount]().v == 1
	assert world.resource[ChangedCount]().v == 2
}
