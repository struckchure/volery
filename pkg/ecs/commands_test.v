module ecs

struct W32 {
	v u32
}

struct W64 {
	v u64
}

struct W8 {
mut:
	v u8
}

struct W16 {
	v u16
}

struct WStr {
mut:
	s string
}

fn (mut w WStr) from_world(mut world World) {
	w.s = '*'.repeat(int(world.resource[VSize]().v))
}

struct VSize {
	v u64
}

@[ecs.Bundle]
struct W32W64 {
	a W32
	b W64
}

struct Q3264 {
	a &W32
	b &W64
}

struct QW32 {
	a &W32
}

// system/commands/mod.rs:2549
fn test_entity_commands_entry() {
	mut world := World.new()
	mut queue := CommandQueue{}
	mut commands := Commands.new(mut queue, world)
	entity := commands.spawn_empty().id()
	commands.entity(entity).entry[W32]().and_modify(fn (mut _ Mut[W32]) {
		panic('unreachable')
	})
	queue.apply(mut world)
	assert world.get[W32](entity) == none
	commands = Commands.new(mut queue, world)
	commands.entity(entity).entry[W8]().or_insert(W8{0}).and_modify(fn (mut val Mut[W8]) {
		mut v := val.get_mut()
		v.v = 21
	})
	queue.apply(mut world)
	assert world.get[W8](entity)?.v == 21
	commands = Commands.new(mut queue, world)
	commands.entity(entity).entry[W64]().and_modify(fn (mut _ Mut[W64]) {
		panic('unreachable')
	}).or_insert(W64{42})
	queue.apply(mut world)
	assert world.get[W64](entity)?.v == 42
	world.insert_resource(VSize{5})
	commands = Commands.new(mut queue, world)
	commands.entity(entity).entry[WStr]().or_from_world()
	queue.apply(mut world)
	assert world.get[WStr](entity)?.s == '*****'
	commands = Commands.new(mut queue, world)
	id := commands.entity(entity).entry[W64]().entity().id()
	queue.apply(mut world)
	assert id == entity
	commands = Commands.new(mut queue, world)
	commands.entity(entity).entry[W16]().or_insert_with(fn () W16 {
		return W16{5}
	}).or_insert_with(fn () W16 {
		panic('unreachable')
	}).or_default().or_from_world()
	queue.apply(mut world)
	assert world.get[W16](entity)?.v == 5
}

// system/commands/mod.rs:2601
fn test_commands() {
	mut world := World.new()
	mut queue := CommandQueue{}
	mut c := Commands.new(mut queue, world)
	entity := c.spawn(W32W64{W32{1}, W64{2}}).id()
	queue.apply(mut world)
	assert world.query[QW32]().count(world) == 1
	assert world.query[Q3264]().iter(world).collect().map('${it.a.v} ${it.b.v}') == ['1 2']
	// test entity despawn
	c = Commands.new(mut queue, world)
	c.entity(entity).despawn()
	c.entity(entity).despawn() // double despawn shouldn't panic
	queue.apply(mut world)
	assert world.query[Q3264]().count(world) == 0
	// test adding simple commands
	c = Commands.new(mut queue, world)
	c.queue(fn (mut w World) ! {
		w.spawn(W32W64{W32{42}, W64{0}})
	})
	c.queue(simple_command)
	queue.apply(mut world)
	assert world.query[Q3264]().iter(world).collect().map('${it.a.v} ${it.b.v}') == [
		'42 0',
		'0 42',
	]
}

fn simple_command(mut w World) ! {
	w.spawn(W32W64{W32{0}, W64{42}})
}

@[ecs.Bundle]
struct Empty {}

struct Q8_16_32 {
	a &W8
	b &W16
	c &W32
}

// system/commands/mod.rs:2652
fn test_insert_components() {
	mut world := World.new()
	mut q1 := CommandQueue{}
	mut c := Commands.new(mut q1, world)
	entity := c.spawn(Empty{}).insert_if(W8{1}, fn () bool {
		return true
	}).insert_if(W8{2}, fn () bool {
		return false
	}).insert_if_new(W16{1}).insert_if_new(W16{2}).insert_if_new_and(W32{1}, fn () bool {
		return false
	}).insert_if_new_and(W32{2}, fn () bool {
		return true
	}).insert_if_new_and(W32{3}, fn () bool {
		return true
	}).id()
	q1.apply(mut world)
	got := world.query[Q8_16_32]().iter(world).collect().map('${it.a.v} ${it.b.v} ${it.c.v}')
	assert got == ['1 1 2']
	// try to insert components after despawning entity in another queue
	c = Commands.new(mut q1, world)
	c.entity(entity).try_insert_if_new_and(W64{1}, fn () bool {
		return true
	})
	mut q2 := CommandQueue{}
	mut c2 := Commands.new(mut q2, world)
	c2.entity(entity).despawn()
	q2.apply(mut world)
	q1.apply(mut world)
}

struct P {
	v u8
}

struct AddedP {
	a Added[P]
}

// system/commands/mod.rs:2691
fn test_insert_component_if_not_equal() {
	mut world := World.new()
	mut queue := CommandQueue{}
	mut c := Commands.new(mut queue, world)
	entity := c.spawn(P{41}).id()
	c.entity(entity).insert_if_neq(P{42})
	queue.apply(mut world)
	assert world.query[AddedP]().count(world) == 1
	assert world.get[P](entity)?.v == 42
	world.clear_trackers()
	c = Commands.new(mut queue, world)
	c.entity(entity).insert_if_neq(P{42})
	queue.apply(mut world)
	assert world.query[AddedP]().count(world) == 0
	assert world.get[P](entity)?.v == 42
}

@[ecs.SparseSet]
struct SparseW {}

struct TableW {}

@[ecs.Bundle]
struct ManyW {
	a W32
	b W64
	s SparseW
	t TableW
}

@[ecs.Bundle]
struct RemoveAll {
	a W32
	b W64
	s SparseW
	t TableW
}

// system/commands/mod.rs:2789 (Bevy's drop counts are Rust-only)
fn test_remove_components() {
	mut world := World.new()
	mut queue := CommandQueue{}
	mut c := Commands.new(mut queue, world)
	entity := c.spawn(ManyW{W32{1}, W64{2}, SparseW{}, TableW{}}).id()
	queue.apply(mut world)
	assert world.query[Q3264]().iter(world).collect().map('${it.a.v} ${it.b.v}') == ['1 2']
	c = Commands.new(mut queue, world)
	c.entity(entity).remove[W32]().remove[RemoveAll]()
	queue.apply(mut world)
	assert world.query[Q3264]().count(world) == 0
	assert world.get[W64](entity) == none
	assert world.get[SparseW](entity) == none
}

// system/commands/mod.rs:2835
fn test_remove_components_by_id() {
	mut world := World.new()
	mut queue := CommandQueue{}
	mut c := Commands.new(mut queue, world)
	entity := c.spawn(ManyW{W32{1}, W64{2}, SparseW{}, TableW{}}).id()
	queue.apply(mut world)
	c = Commands.new(mut queue, world)
	c.entity(entity).remove_by_id(world.component_id[W32]()?).remove_by_id(world.component_id[W64]()?).remove_by_id(world.component_id[TableW]()?).remove_by_id(world.component_id[SparseW]()?)
	queue.apply(mut world)
	assert world.query[Q3264]().count(world) == 0
	assert world.get[W64](entity) == none
}

struct VI32 {
	v i32
}

struct VF64 {
	v f64
}

// system/commands/mod.rs:2888
fn test_remove_resources() {
	mut world := World.new()
	mut queue := CommandQueue{}
	mut c := Commands.new(mut queue, world)
	c.insert_resource(VI32{123})
	c.insert_resource(VF64{456.0})
	queue.apply(mut world)
	assert world.contains_resource[VI32]()
	assert world.contains_resource[VF64]()
	c = Commands.new(mut queue, world)
	c.remove_resource[VI32]()
	queue.apply(mut world)
	assert !world.contains_resource[VI32]()
	assert world.contains_resource[VF64]()
}

struct RP {
	v u8
}

// system/commands/mod.rs:2912
fn test_insert_resource_if_not_equal() {
	mut world := World.new()
	mut queue := CommandQueue{}
	mut c := Commands.new(mut queue, world)
	c.insert_resource_if_neq(RP{41})
	queue.apply(mut world)
	assert world.is_resource_added[RP]()
	assert world.get_resource[RP]()?.v == 41
	world.clear_trackers()
	c = Commands.new(mut queue, world)
	c.insert_resource_if_neq(RP{42})
	queue.apply(mut world)
	assert world.is_resource_changed[RP]()
	assert world.get_resource[RP]()?.v == 42
	world.clear_trackers()
	c = Commands.new(mut queue, world)
	c.insert_resource_if_neq(RP{42})
	queue.apply(mut world)
	assert !world.is_resource_changed[RP]()
	assert world.get_resource[RP]()?.v == 42
}

// system/commands/mod.rs:3081
fn test_append() {
	mut world := World.new()
	mut queue_1 := CommandQueue{}
	mut c1 := Commands.new(mut queue_1, world)
	c1.insert_resource(VI32{123})
	mut queue_2 := CommandQueue{}
	mut c2 := Commands.new(mut queue_2, world)
	c2.insert_resource(VF64{456.0})
	queue_1.append(mut queue_2)
	queue_1.apply(mut world)
	assert world.contains_resource[VI32]()
	assert world.contains_resource[VF64]()
}

struct CA {}

struct CB {}

struct CC {}

@[ecs.Bundle]
struct CAB {
	a CA
	b CB
}

struct AWithoutB {
	a With[CA]
	n Without[CB]
}

struct WithCOrAWithoutB {
	c  With[CC]
	ab AWithoutB
}

struct DespawnFilter {
	o Or[WithCOrAWithoutB]
}

// system/commands/mod.rs:3113
fn test_despawn_all_command_despawns() {
	mut world := World.new()
	a_1 := world.spawn(CA{})
	a_2 := world.spawn(CA{})
	a_b := world.spawn(CAB{})
	c := world.spawn(CC{})
	mut commands := world.commands()
	commands.despawn_all[DespawnFilter]()
	world.flush_commands()
	assert !world.contains(a_1)
	assert !world.contains(a_2)
	assert !world.contains(c)
	assert world.contains(a_b)
}

struct CompA {
	v int
}

struct QCompA {
	a &CompA
}

// system/commands/mod.rs:3144
fn test_despawn_all_where_command_checks() {
	mut world := World.new()
	a_1 := world.spawn(CompA{1})
	a_2 := world.spawn(CompA{2})
	a_3 := world.spawn(CompA{3})
	mut commands := world.commands()
	commands.despawn_all_where[QCompA](fn (d QCompA) bool {
		return d.a.v < 3
	})
	world.flush_commands()
	assert !world.contains(a_1)
	assert !world.contains(a_2)
	assert world.contains(a_3)
}

struct TA {}

struct TB {}

struct QTATB {
	a &TA
	b &TB
}

struct TwoCommands {
mut:
	c1     Commands
	c2     Commands
	entity Entity
}

fn (mut s TwoCommands) run() ! {
	s.c1.entity(s.entity).insert(TA{})
	s.c2.entity(s.entity).insert(TB{})
}

// system/mod.rs:1639 (Bevy's `ParamSet<(Commands, Commands)>`: two
// `Commands` fields)
fn test_commands_param_set() {
	mut world := World.new()
	entity := world.spawn_empty()
	world.run_system_once(TwoCommands{
		entity: entity
	})!
	assert world.get[TA](entity) != none
	assert world.get[TB](entity) != none
}

struct QTA {
	a &TA
}

struct SpawnEntity {
mut:
	commands Commands
}

fn (mut s SpawnEntity) run() ! {
	s.commands.spawn(TA{})
}

// system/system.rs:456
fn test_command_processing() {
	mut world := World.new()
	assert world.query[QTA]().count(world) == 0
	world.run_system_once(SpawnEntity{})!
	assert world.query[QTA]().count(world) == 1
}

// system/system_param.rs:3187, :3194: `&mut World` beside `Commands` is
// rejected (Bevy panics; `run_system_once` returns the B0002 error)
struct MutWorldThenCommands {
mut:
	world    WorldAccess
	commands Commands
}

fn (mut s MutWorldThenCommands) run() ! {}

struct CommandsThenMutWorld {
mut:
	commands Commands
	world    WorldAccess
}

fn (mut s CommandsThenMutWorld) run() ! {}

fn test_mutable_world_conflicts_with_commands_first() {
	mut world := World.new()
	world.run_system_once(MutWorldThenCommands{}) or {
		assert err.msg().contains('error[B0002]')
		return
	}
	assert false
}

fn test_mutable_world_conflicts_with_commands_second() {
	mut world := World.new()
	world.run_system_once(CommandsThenMutWorld{}) or {
		assert err.msg().contains('error[B0002]')
		return
	}
	assert false
}

struct MetadataReaders {
	world WorldAccess
mut:
	commands Commands
}

fn (mut s MetadataReaders) run() ! {}

// system/system_param.rs:3314 (read-only world access beside `Commands`)
fn test_metadata_readers_work() {
	mut world := World.new()
	world.run_system_once(MetadataReaders{})!
}

// world/command_queue.rs:477 (Bevy's `Command` trait objects are queued
// functions)
fn test_command_queue_inner() {
	mut queue := CommandQueue{}
	mut world := World.new()
	mut c := Commands.new(mut queue, world)
	c.queue(fn (mut w World) ! {
		w.spawn(TA{})
	})
	c.queue(fn (mut w World) ! {
		w.spawn(TA{})
	})
	queue.apply(mut world)
	assert world.query[QTA]().count(world) == 2
	// The previous call to `apply` cleared the queue; this does nothing.
	queue.apply(mut world)
	assert world.query[QTA]().count(world) == 2
}

// Spike bundle_test.v: a chain applies as one archetype move; entity ids
// are reserved when queued; queued strings survive GC.
fn test_commands_merge_chains_into_one_move() {
	mut world := World.new()
	mut queue := CommandQueue{}
	mut c := Commands.new(mut queue, world)
	e := c.spawn(W32{1}).insert(W64{2}).insert(W8{3}).id()
	assert queue.len() == 1
	before := world.archetypes().len()
	queue.apply(mut world)
	// one new archetype (W32 + W64 + W8), no intermediate ones
	assert world.archetypes().len() == before + 1
	assert world.get[W8](e)?.v == 3
}

fn test_queued_references_survive_gc() {
	mut world := World.new()
	mut queue := CommandQueue{}
	mut c := Commands.new(mut queue, world)
	mut es := []Entity{}
	for i in 0 .. 100 {
		es << c.spawn(WStr{'queued ${i}'}).id()
	}
	gc_collect()
	queue.apply(mut world)
	for i, e in es {
		assert world.get[WStr](e)?.s == 'queued ${i}'
	}
}

struct W12 {
	a u32
	b u32
	c u32
}

struct WList {
mut:
	xs []u32
}

// Queued component bytes start on 8-byte boundaries, so the collector sees the
// pointers inside them even after an odd-sized component (T8i-gc).
fn test_queued_parts_are_pointer_aligned() {
	mut world := World.new()
	mut queue := CommandQueue{}
	mut commands := Commands.new(mut queue, world)
	commands.spawn(W12{1, 2, 3}).insert(W8{4}).insert(WList{[u32(5), 6]})
	assert queue.cmds.len == 1
	for p in queue.cmds[0].parts {
		assert p.offset % 8 == 0
	}
	queue.apply(mut world)
	gc_collect()
	mut found := false
	for e in world.entities_with_id(world.component_id[WList]() or { panic('no WList id') }) {
		got := world.get[WList](e) or { panic('missing WList') }
		assert got.xs == [u32(5), 6]
		found = true
	}
	assert found
}
