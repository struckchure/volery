module ecs

// Bevy's system/mod.rs test components and resources.
struct A {}

struct B {}

struct C {}

struct D {}

struct E {}

struct BufferRes {
	v []int
}

struct ResA {}

struct ResB {}

struct W {
	v int
}

enum SystemRan {
	no
	yes
}

struct Ran {
mut:
	v SystemRan
}

// expect_b0001 runs `s` once on a new world and checks that its params are
// rejected with Bevy's B0001 (or, for resources, B0002) error. Bevy panics
// at system init; V tests cannot catch a panic, so `run_system_once`
// returns the error instead.
fn expect_conflict(cfg SystemConfig, code string) {
	mut world := World.new()
	mut sys := cfg
	sys.system.initialize(mut world) or {
		assert err.msg().contains(code), err.msg()
		return
	}
	assert false, 'expected ${code}'
}

fn expect_ok(cfg SystemConfig) {
	mut world := World.new()
	mut sys := cfg
	sys.system.initialize(mut world) or { assert false, err.msg() }
}

// --- simple systems ---

struct QW {
	w &W
}

struct GetManySystem {
mut:
	ran      ResMut[Ran]
	entities Res[EntityList]
	q        Query[QW]
}

struct EntityList {
	v []Entity
}

fn (mut s GetManySystem) run() ! {
	for i, w in s.q.get_many(s.entities.get().v)! {
		assert w.w.v == i
	}
	s.ran.set_if_neq(Ran{.yes})
}

struct QWMut {
mut:
	w &W
}

struct GetManyMutSystem {
mut:
	ran      ResMut[Ran]
	entities Res[EntityList]
	q        Query[QWMut]
}

fn (mut s GetManyMutSystem) run() ! {
	for i, w in s.q.get_many_mut(s.entities.get().v)! {
		assert w.w.v == i
	}
	s.ran.set_if_neq(Ran{.yes})
}

// system/mod.rs:497
fn test_get_many_is_ordered() {
	mut world := World.new()
	world.insert_resource(Ran{.no})
	mut ids := []Entity{}
	for i in 0 .. 1000 {
		ids << world.spawn(W{i})
	}
	world.insert_resource(EntityList{ids})
	world.run_system_once(GetManySystem{})!
	assert world.resource[Ran]().v == .yes
	world.insert_resource(Ran{.no})
	world.run_system_once(GetManyMutSystem{})!
	assert world.resource[Ran]().v == .yes
}

struct ChangedAOrB {
	a Changed[A]
	b Changed[B]
}

struct AddedAOrB {
	a Added[A]
	b Added[B]
}

struct QChangedOr {
	o Or[ChangedAOrB]
}

struct QAddedOr {
	o Or[AddedAOrB]
}

struct OrParamSetSystem {
mut:
	ran     ResMut[Ran]
	changed Query[QChangedOr]
	added   Query[QAddedOr]
}

fn (mut s OrParamSetSystem) run() ! {
	assert s.changed.count() == 1
	assert s.added.count() == 1
	s.ran.set_if_neq(Ran{.yes})
}

@[ecs.Bundle]
struct AB {
	a A
	b B
}

// system/mod.rs:550 (Bevy's `ParamSet` of two read-only queries: two
// plain queries, which do not conflict)
fn test_or_param_set_system() {
	mut world := World.new()
	world.insert_resource(Ran{.no})
	world.spawn(AB{})
	world.run_system_once(OrParamSetSystem{})!
	assert world.resource[Ran]().v == .yes
}

// --- conflict rules ---

struct OptAMutB {
	a ?&A
mut:
	b &B
}

struct MutBWithoutA {
	n Without[A]
mut:
	b &B
}

struct OptionHasNoFilterWith {
mut:
	q1 Query[OptAMutB]
	q2 Query[MutBWithoutA]
}

fn (mut s OptionHasNoFilterWith) run() ! {}

// system/mod.rs:629
fn test_option_has_no_filter_with() {
	expect_conflict(system(OptionHasNoFilterWith{}), 'error[B0001]')
}

struct OptAMutBA {
	o ?&A
	a &A
mut:
	b &B
}

struct OptionKeepsWith {
mut:
	q1 Query[OptAMutBA]
	q2 Query[MutBWithoutA]
}

fn (mut s OptionKeepsWith) run() ! {}

// system/mod.rs:636
fn test_option_doesnt_remove_unrelated_filter_with() {
	expect_ok(system(OptionKeepsWith{}))
}

struct WithAOrWithB {
	a With[A]
	b With[B]
}

struct MutBOrAB {
	o Or[WithAOrWithB]
mut:
	b &B
}

struct OrHasNoFilterWith {
mut:
	q1 Query[MutBOrAB]
	q2 Query[MutBWithoutA]
}

fn (mut s OrHasNoFilterWith) run() ! {}

// system/mod.rs:733
fn test_or_has_no_filter_with() {
	expect_conflict(system(OrHasNoFilterWith{}), 'error[B0001]')
}

struct WithAOrWithA {
	a  With[A]
	a2 With[A]
}

struct MutBOrAA {
	o Or[WithAOrWithA]
mut:
	b &B
}

struct OrBothHaveIt {
mut:
	q1 Query[MutBOrAA]
	q2 Query[MutBWithoutA]
}

fn (mut s OrBothHaveIt) run() ! {}

// system/mod.rs:740
fn test_or_has_filter_with_when_both_have_it() {
	expect_ok(system(OrBothHaveIt{}))
}

struct MutCOrAB {
	o Or[WithAOrWithB]
mut:
	c &C
}

struct MutCWithoutAB {
	na Without[A]
	nb Without[B]
mut:
	c &C
}

struct OrHasFilterWith {
mut:
	q1 Query[MutCOrAB]
	q2 Query[MutCWithoutAB]
}

fn (mut s OrHasFilterWith) run() ! {}

// system/mod.rs:747
fn test_or_has_filter_with() {
	expect_ok(system(OrHasFilterWith{}))
}

struct WithBOrWithC {
	b With[B]
	c With[C]
}

struct MutDWithAOrBC {
	a With[A]
	o Or[WithBOrWithC]
mut:
	d &D
}

struct MutDWithoutA {
	n Without[A]
mut:
	d &D
}

struct OrExpandedWithAndWithoutCommon {
mut:
	q1 Query[MutDWithAOrBC]
	q2 Query[MutDWithoutA]
}

fn (mut s OrExpandedWithAndWithoutCommon) run() ! {}

// system/mod.rs:758
fn test_or_expanded_with_and_without_common() {
	expect_ok(system(OrExpandedWithAndWithoutCommon{}))
}

struct WithBC {
	b With[B]
	c With[C]
}

struct WithCD {
	c With[C]
	d With[D]
}

struct BCOrCD {
	bc WithBC
	cd WithCD
}

struct MutENested {
	o Or[BCOrCD]
	a With[A]
mut:
	e &E
}

struct MutEWithoutBD {
	nb Without[B]
	nd Without[D]
mut:
	e &E
}

struct OrExpandedNestedCommon {
mut:
	q1 Query[MutENested]
	q2 Query[MutEWithoutBD]
}

fn (mut s OrExpandedNestedCommon) run() ! {}

// system/mod.rs:765
fn test_or_expanded_nested_with_and_without_common() {
	expect_ok(system(OrExpandedNestedCommon{}))
}

struct MutEWithoutD {
	nd Without[D]
mut:
	e &E
}

struct OrExpandedNestedDisjointWithout {
mut:
	q1 Query[MutENested]
	q2 Query[MutEWithoutD]
}

fn (mut s OrExpandedNestedDisjointWithout) run() ! {}

// system/mod.rs:777
fn test_or_expanded_nested_with_and_disjoint_without() {
	expect_conflict(system(OrExpandedNestedDisjointWithout{}), 'error[B0001]')
}

struct WithAOrWithC {
	a With[A]
	c With[C]
}

struct OrOfOrs {
	ab Or[WithAOrWithB]
	ac Or[WithAOrWithC]
}

struct MutDOrOfOrs {
	o Or[OrOfOrs]
mut:
	d &D
}

struct OrExpandedNestedOrDisjoint {
mut:
	q1 Query[MutDOrOfOrs]
	q2 Query[MutDWithoutA]
}

fn (mut s OrExpandedNestedOrDisjoint) run() ! {}

// system/mod.rs:789
fn test_or_expanded_nested_or_with_and_disjoint_without() {
	expect_conflict(system(OrExpandedNestedOrDisjoint{}), 'error[B0001]')
}

struct WithAB {
	a With[A]
	b With[B]
}

struct ABOrBC {
	ab WithAB
	bc WithBC
}

struct MutDABOrBC {
	o Or[ABOrBC]
mut:
	d &D
}

struct WithoutDOrWithoutB {
	nd Without[D]
	nb Without[B]
}

struct MutDOrWithoutDB {
	o Or[WithoutDOrWithoutB]
mut:
	d &D
}

struct OrNestedCommonNestedWithout {
mut:
	q1 Query[MutDABOrBC]
	q2 Query[MutDOrWithoutDB]
}

fn (mut s OrNestedCommonNestedWithout) run() ! {}

// system/mod.rs:800
fn test_or_expanded_nested_with_and_common_nested_without() {
	expect_ok(system(OrNestedCommonNestedWithout{}))
}

struct WithAOrWithoutB {
	a  With[A]
	nb Without[B]
}

struct MutCOrAWithoutB {
	o Or[WithAOrWithoutB]
mut:
	c &C
}

struct MutCWithBWithoutA {
	b  With[B]
	na Without[A]
mut:
	c &C
}

struct OrWithWithoutCompatible {
mut:
	q1 Query[MutCOrAWithoutB]
	q2 Query[MutCWithBWithoutA]
}

fn (mut s OrWithWithoutCompatible) run() ! {}

// system/mod.rs:811
fn test_or_with_without_and_compatible_with_without() {
	expect_ok(system(OrWithWithoutCompatible{}))
}

struct MutBWithA {
	a With[A]
mut:
	b &B
}

struct NoFilters {}

struct EmptyOrWithoutA {
	empty NoFilters
	na    Without[A]
}

struct MutBEmptyOrWithoutA {
	o Or[EmptyOrWithoutA]
mut:
	b &B
}

struct WithAndDisjointOrEmpty {
mut:
	q1 Query[MutBWithA]
	q2 Query[MutBEmptyOrWithoutA]
}

fn (mut s WithAndDisjointOrEmpty) run() ! {}

// system/mod.rs:823 (Rust's `()` alternative is an empty struct)
fn test_with_and_disjoint_or_empty_without() {
	expect_conflict(system(WithAndDisjointOrEmpty{}), 'error[B0001]')
}

struct WithoutAOrWithoutB {
	na Without[A]
	nb Without[B]
}

struct MutDOrAB {
	o Or[WithAOrWithB]
mut:
	d &D
}

struct MutDOrWithoutAB {
	o Or[WithoutAOrWithoutB]
mut:
	d &D
}

struct OrWithAndDisjointNestedWithout {
mut:
	q1 Query[MutDOrAB]
	q2 Query[MutDOrWithoutAB]
}

fn (mut s OrWithAndDisjointNestedWithout) run() ! {}

// system/mod.rs:831
fn test_or_expanded_with_and_disjoint_nested_without() {
	expect_conflict(system(OrWithAndDisjointNestedWithout{}), 'error[B0001]')
}

struct OrNestedDisjointNestedWithout {
mut:
	q1 Query[MutDABOrBC]
	q2 Query[MutDOrWithoutAB]
}

fn (mut s OrNestedDisjointNestedWithout) run() ! {}

// system/mod.rs:843
fn test_or_expanded_nested_with_and_disjoint_nested_without() {
	expect_conflict(system(OrNestedDisjointNestedWithout{}), 'error[B0001]')
}

struct MutBOrABWithA {
	o Or[WithAOrWithB]
	a With[A]
mut:
	b &B
}

struct OrKeepsUnrelatedWith {
mut:
	q1 Query[MutBOrABWithA]
	q2 Query[MutBWithoutA]
}

fn (mut s OrKeepsUnrelatedWith) run() ! {}

// system/mod.rs:854
fn test_or_doesnt_remove_unrelated_filter_with() {
	expect_ok(system(OrKeepsUnrelatedWith{}))
}

struct MutA {
mut:
	a &A
}

struct ReadA {
	a &A
}

struct ConflictingQueryMut {
mut:
	q1 Query[MutA]
	q2 Query[MutA]
}

fn (mut s ConflictingQueryMut) run() ! {}

// system/mod.rs:862
fn test_conflicting_query_mut_system() {
	expect_conflict(system(ConflictingQueryMut{}), 'error[B0001]')
}

struct MutAWithB {
	w With[B]
mut:
	a &A
}

struct MutAWithoutB {
	n Without[B]
mut:
	a &A
}

struct DisjointQueryMut {
mut:
	q1 Query[MutAWithB]
	q2 Query[MutAWithoutB]
}

fn (mut s DisjointQueryMut) run() ! {}

// system/mod.rs:870
fn test_disjoint_query_mut_system() {
	expect_ok(system(DisjointQueryMut{}))
}

struct MutAReadB {
	b &B
mut:
	a &A
}

struct DisjointQueryMutReadComponent {
mut:
	q1 Query[MutAReadB]
	q2 Query[MutAWithoutB]
}

fn (mut s DisjointQueryMutReadComponent) run() ! {}

// system/mod.rs:878
fn test_disjoint_query_mut_read_component_system() {
	expect_ok(system(DisjointQueryMutReadComponent{}))
}

struct ConflictingQueryImmut {
mut:
	q1 Query[ReadA]
	q2 Query[MutA]
}

fn (mut s ConflictingQueryImmut) run() ! {}

// system/mod.rs:887
fn test_conflicting_query_immut_system() {
	expect_conflict(system(ConflictingQueryImmut{}), 'error[B0001]')
}

struct OnlyChangedA {
	a Changed[A]
}

struct OrChangedA {
	o Or[OnlyChangedA]
}

struct ChangedTrackersOrConflict {
mut:
	q1 Query[MutA]
	q2 Query[OrChangedA]
}

fn (mut s ChangedTrackersOrConflict) run() ! {}

// system/mod.rs:896
fn test_changed_trackers_or_conflict() {
	expect_conflict(system(ChangedTrackersOrConflict{}), 'error[B0001]')
}

struct ConflictingSystemResources {
mut:
	a ResMut[BufferRes]
	b Res[BufferRes]
}

fn (mut s ConflictingSystemResources) run() ! {}

struct ConflictingSystemResourcesReverse {
mut:
	a Res[BufferRes]
	b ResMut[BufferRes]
}

fn (mut s ConflictingSystemResourcesReverse) run() ! {}

struct ConflictingSystemResourcesMultipleMutable {
mut:
	a ResMut[BufferRes]
	b ResMut[BufferRes]
}

fn (mut s ConflictingSystemResourcesMultipleMutable) run() ! {}

// system/mod.rs:970, :977, :984
fn test_conflicting_system_resources() {
	expect_conflict(system(ConflictingSystemResources{}), 'error[B0002]')
}

fn test_conflicting_system_resources_reverse_order() {
	expect_conflict(system(ConflictingSystemResourcesReverse{}), 'error[B0002]')
}

fn test_conflicting_system_resources_multiple_mutable() {
	expect_conflict(system(ConflictingSystemResourcesMultipleMutable{}), 'error[B0002]')
}

struct LocalA {}

struct NonconflictingSystemResources {
mut:
	local1 BufferRes
	a      ResMut[BufferRes]
	local2 LocalA
	b      ResMut[ResA]
}

fn (mut s NonconflictingSystemResources) run() ! {}

// system/mod.rs:990 (Bevy's `Local<T>` params are plain fields; Bevy's
// `Local<A>` uses its own `LocalA` here: in this large test file, V fails
// with "cannot evaluate `$if` condition `f.typ is SystemParam`" for a local
// whose type is also a component; a small program does not reproduce it)
fn test_nonconflicting_system_resources() {
	mut world := World.new()
	world.insert_resource(BufferRes{})
	world.insert_resource(ResA{})
	world.insert_resource(ResB{})
	world.run_system_once(NonconflictingSystemResources{})!
}

// Bevy's `local_system` test: a `Local` initialised `FromWorld`.
struct Foo {
mut:
	value u32
}

fn (mut f Foo) from_world(mut w World) {
	f.value = w.resource[Count]().v + 1
}

struct Count {
	v u32
}

struct AddedCount {
mut:
	v u32
}

struct LocalSystem {
mut:
	local Foo
	added ResMut[AddedCount]
}

fn (mut s LocalSystem) run() ! {
	assert s.local.value == 2
	s.local.value += 1
	mut a := s.added.get_mut()
	a.v = s.local.value
}

// system/mod.rs:996
fn test_local_system() {
	mut world := World.new()
	world.insert_resource(Count{1})
	world.insert_resource(AddedCount{0})
	world.run_system_once(LocalSystem{})!
	assert world.resource[AddedCount]().v == 3
}

struct ReadAWithoutB {
	n Without[B]
	a &A
}

struct SysX {
mut:
	q Query[MutA]
}

fn (mut s SysX) run() ! {}

struct SysY {
mut:
	q Query[ReadAWithoutB]
}

fn (mut s SysY) run() ! {}

// system/mod.rs:1205 (Bevy compares two initialised systems' access)
fn test_get_system_conflicts() {
	mut world := World.new()
	mut x := system(SysX{})
	mut y := system(SysY{})
	x.system.initialize(mut world)!
	y.system.initialize(mut world)!
	conflicts := x.system.meta.access.get_conflicts(&y.system.meta.access)
	a_id := world.component_id[A]()?
	assert conflicts.ids == [a_id]
}

struct QAWithB {
	a &A
	w With[B]
}

struct QueryIsEmpty {
mut:
	q1 Query[ReadA]
	q2 Query[QAWithB]
}

fn (mut s QueryIsEmpty) run() ! {
	assert !s.q1.is_empty()
	assert s.q2.is_empty()
}

// system/mod.rs:1223
fn test_query_is_empty() {
	mut world := World.new()
	world.spawn(A{})
	world.run_system_once(QueryIsEmpty{})!
}

struct Num {
mut:
	v int
}

struct QNumMut {
mut:
	n &Num
}

struct ImmutableMutSystem {
mut:
	q Query[QNumMut]
}

fn (mut s ImmutableMutSystem) run() ! {
	for item in s.q.iter() {
		_ = item.n.v
	}
	for mut item in s.q.iter_mut() {
		item.n.v += 1
	}
}

// system/mod.rs:1476
fn test_immutable_mut_test() {
	mut world := World.new()
	world.spawn(Num{1})
	world.spawn(Num{2})
	world.run_system_once(ImmutableMutSystem{})!
	mut vals := world.query[QNumMut]().iter(world).collect().map(it.n.v)
	vals.sort()
	assert vals == [2, 3]
}

struct IntoIterSystem {
mut:
	q Query[QNumMut]
}

fn (mut s IntoIterSystem) run() ! {
	for mut item in s.q.iter_mut() {
		item.n.v *= 10
	}
	for item in s.q.iter() {
		assert item.n.v % 10 == 0
	}
}

// system/mod.rs:1658
fn test_into_iter_impl() {
	mut world := World.new()
	world.spawn(Num{1})
	world.run_system_once(IntoIterSystem{})!
	assert world.query[QNumMut]().iter(world).collect()[0].n.v == 10
}

struct TwoMutA {
mut:
	a  &A
	a2 &A
}

struct DoesNotConflict {
mut:
	q Query[TwoMutA]
}

fn (mut s DoesNotConflict) run() ! {}

// system/mod.rs:1674 (Bevy's `assert_system_does_not_conflict` on a query
// that writes `A` twice)
fn test_assert_system_does_not_conflict() {
	mut world := World.new()
	world.run_system_once(DoesNotConflict{}) or {
		assert err.msg().contains('conflicts')
		return
	}
	assert false
}

// --- Single, Populated, optional params, param groups ---

struct C1 {}

struct RefC1 {
	r Ref[C1]
}

struct ChangeExpiration {
mut:
	single Single[RefC1] @[optional]
	result &bool = unsafe { nil }
}

fn (mut s ChangeExpiration) run() ! {
	unsafe {
		*s.result = s.single.get().r.is_changed()
	}
}

// change_detection/mod.rs:70 (Bevy reads `Option<Single<Ref<C>>>`; a
// `Single` with no match skips the system, so the test always spawns one)
fn test_change_expiration() {
	mut world := World.new()
	// component added: 1, changed: 1
	world.spawn(C1{})
	mut result := false
	mut sys := system(ChangeExpiration{
		result: &result
	})
	sys.system.run(mut world)!
	assert result, 'the first run sees the component as changed'
	// world: 1 + MAX_CHANGE_AGE
	world.set_change_tick(Tick.new(world.read_change_tick().get() + max_change_age))
	sys.system.run(mut world)!
	// Both the system and component appeared `MAX_CHANGE_AGE` ticks ago.
	// Since we clamp things to `MAX_CHANGE_AGE` for determinism,
	// `is_changed` sees `MAX_CHANGE_AGE > MAX_CHANGE_AGE` and returns false.
	assert !result
}

struct P1 {}

struct P2 {}

struct P3 {}

struct P4 {}

struct P5 {}

struct P6 {}

struct P7 {}

struct P8 {}

struct P9 {}

struct P10 {}

struct P11 {}

struct P12 {}

struct P13 {}

struct P14 {}

struct P15 {}

struct P16 {}

struct P17 {}

struct LongParam {
mut:
	p1  Res[P1]
	p2  Res[P2]
	p3  Res[P3]
	p4  Res[P4]
	p5  Res[P5]
	p6  Res[P6]
	p7  Res[P7]
	p8  Res[P8]
	p9  Res[P9]
	p10 Res[P10]
	p11 Res[P11]
	p12 Res[P12]
	p13 Res[P13]
	p14 Res[P14]
	p15 Res[P15]
	p16 Res[P16]
	p17 Res[P17]
}

struct LongParamSystem {
mut:
	group LongParam
	ran   ResMut[Ran]
}

fn (mut s LongParamSystem) run() ! {
	_ = s.group.p17.get()
	s.ran.set_if_neq(Ran{.yes})
}

// system/system_param.rs:2958 (a param group with 17 fields)
fn test_system_param_field_limit() {
	mut world := World.new()
	world.insert_resource(P1{})
	world.insert_resource(P2{})
	world.insert_resource(P3{})
	world.insert_resource(P4{})
	world.insert_resource(P5{})
	world.insert_resource(P6{})
	world.insert_resource(P7{})
	world.insert_resource(P8{})
	world.insert_resource(P9{})
	world.insert_resource(P10{})
	world.insert_resource(P11{})
	world.insert_resource(P12{})
	world.insert_resource(P13{})
	world.insert_resource(P14{})
	world.insert_resource(P15{})
	world.insert_resource(P16{})
	world.insert_resource(P17{})
	world.insert_resource(Ran{.no})
	world.run_system_once(LongParamSystem{})!
	assert world.resource[Ran]().v == .yes
}

// --- WorldAccess ---

struct ExclusiveParams {
mut:
	world   WorldAccess
	counter u32
}

fn (mut s ExclusiveParams) run() ! {
	s.counter++
	mut w := s.world.get_mut()
	w.spawn(A{})
}

// system/system_param.rs:3161
fn test_exclusive_system_params() {
	mut world := World.new()
	mut sys := system(ExclusiveParams{})
	sys.system.run(mut world)!
	sys.system.run(mut world)!
	assert world.query[ReadA]().count(world) == 2
}

struct MutWorldThenRead {
	read WorldAccess
mut:
	world WorldAccess
}

fn (mut s MutWorldThenRead) run() ! {}

// system/system_param.rs:3243
fn test_mutable_world_conflicts_with_immutable_world() {
	expect_conflict(system(MutWorldThenRead{}), 'error[B0002]')
}

struct MutWorldOptionalQuery {
mut:
	world WorldAccess
	q     Query[ReadA] @[optional]
}

fn (mut s MutWorldOptionalQuery) run() ! {}

struct MutWorldQuery {
mut:
	world WorldAccess
	q     Query[ReadA]
}

fn (mut s MutWorldQuery) run() ! {}

struct EmptyQuery {}

struct MutWorldEmptyQuery {
mut:
	world WorldAccess
	q     Query[EmptyQuery]
}

fn (mut s MutWorldEmptyQuery) run() ! {}

// system/system_param.rs:3290, :3299, :3308
fn test_mutable_world_conflicts_with_optional_query() {
	expect_conflict(system(MutWorldOptionalQuery{}), 'error[B0002]')
}

fn test_mutable_world_conflicts_with_query() {
	expect_conflict(system(MutWorldQuery{}), 'error[B0002]')
}

fn test_mutable_world_conflicts_with_empty_query() {
	expect_conflict(system(MutWorldEmptyQuery{}), 'error[B0002]')
}

// --- WorldId ---

struct WorldIdSystem {
mut:
	id     WorldId
	result &WorldId = unsafe { nil }
}

fn (mut s WorldIdSystem) run() ! {
	unsafe {
		*s.result = s.id
	}
}

// world/identifier.rs:123
fn test_world_id_system_param() {
	mut world := World.new()
	mut got := WorldId{}
	world.run_system_once(WorldIdSystem{
		result: &got
	})!
	assert got == world.id()
}

struct WorldIdExclusive {
mut:
	world WorldAccess
	id    WorldId
}

fn (mut s WorldIdExclusive) run() ! {}

// world/identifier.rs:136 (Bevy rejects `WorldId` beside `&mut World`)
fn test_world_id_cannot_be_exclusive_system_param() {
	expect_conflict(system(WorldIdExclusive{}), 'error[B0002]')
}

// Spike system_test.v: param groups and field defaults; `@[optional]`
// resources; `Single` skips when not exactly one matches.
struct Speed {
	v f32
}

struct Group {
mut:
	speed Res[Speed]
	q     Query[ReadA]
}

struct GroupSystem {
mut:
	g     Group
	scale f32  = 2.0
	out   &f32 = unsafe { nil }
}

fn (mut s GroupSystem) run() ! {
	unsafe {
		*s.out = s.g.speed.get().v * s.scale * f32(s.g.q.count())
	}
}

fn test_param_group_and_field_defaults() {
	mut world := World.new()
	world.insert_resource(Speed{3})
	world.spawn(A{})
	mut out := f32(0)
	world.run_system_once(GroupSystem{
		out: &out
	})!
	assert out == 6
}

struct OptionalRes {
mut:
	speed Res[Speed] @[optional]
	seen  &bool = unsafe { nil }
}

fn (mut s OptionalRes) run() ! {
	unsafe {
		*s.seen = s.speed.opt() != none
	}
}

struct RequiredRes {
mut:
	speed Res[Speed]
}

fn (mut s RequiredRes) run() ! {}

fn test_optional_and_missing_resources() {
	mut world := World.new()
	mut seen := true
	world.run_system_once(OptionalRes{
		seen: &seen
	})!
	assert !seen
	world.run_system_once(RequiredRes{}) or {
		assert err is ParamValidationError
		assert err.msg() == 'Parameter `Res<ecs.Speed>` failed validation: Resource does not exist'
		return
	}
	assert false
}

struct SingleSystem {
mut:
	s   Single[ReadA]
	ran &int = unsafe { nil }
}

fn (mut s SingleSystem) run() ! {
	unsafe {
		*s.ran += 1
	}
}

fn test_single_skips_when_not_exactly_one() {
	mut world := World.new()
	mut ran := 0
	world.run_system_once(SingleSystem{
		ran: &ran
	}) or { assert err is Skipped }
	assert ran == 0
	world.spawn(A{})
	world.run_system_once(SingleSystem{
		ran: &ran
	})!
	assert ran == 1
	world.spawn(A{})
	world.run_system_once(SingleSystem{
		ran: &ran
	}) or { assert err is Skipped }
	assert ran == 1
}

struct PopulatedSystem {
mut:
	p   Populated[ReadA]
	ran &int = unsafe { nil }
}

fn (mut s PopulatedSystem) run() ! {
	unsafe {
		*s.ran += s.p.query().count()
	}
}

fn test_populated_skips_when_empty() {
	mut world := World.new()
	mut ran := 0
	world.run_system_once(PopulatedSystem{
		ran: &ran
	}) or { assert err is Skipped }
	assert ran == 0
	world.spawn(A{})
	world.spawn(A{})
	world.run_system_once(PopulatedSystem{
		ran: &ran
	})!
	assert ran == 2
}

// Spike system_test.v: the spec §3.6 example compiles and keeps local
// state between runs.
struct Position {
mut:
	x f32
}

struct Velocity {
	x f32
}

struct Moving {
	vel &Velocity
mut:
	pos &Position
}

struct Movement {
mut:
	q     Query[Moving]
	count int
}

fn (mut s Movement) run() ! {
	for mut m in s.q.iter_mut() {
		m.pos.x += m.vel.x
	}
	s.count++
}

@[ecs.Bundle]
struct Body {
	p Position
	v Velocity = Velocity{1}
}

fn test_spec_example_runs_and_keeps_local_state() {
	mut world := World.new()
	world.spawn(Body{})
	mut sys := system(Movement{})
	for _ in 0 .. 3 {
		sys.system.run(mut world)!
	}
	assert world.query[Moving]().iter(world).collect()[0].pos.x == 3
}
