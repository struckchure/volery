module ecs

struct Num {
	v int
}

struct BigNum {
mut:
	v u64
}

struct ResA {
	v int
}

struct RA {
	v int
}

@[ecs.SparseSet]
struct RSparse {
	v u32
}

// lib.rs:1250
fn test_resource() {
	mut world := World.new()
	assert world.get_resource[Num]() == none
	assert !world.contains_resource[Num]()
	assert !world.is_resource_added[Num]()
	assert !world.is_resource_changed[Num]()
	world.insert_resource(Num{123})
	resource_id := world.component_id[Num]()?
	assert world.resource[Num]().v == 123
	assert world.contains_resource[Num]()
	assert world.is_resource_added[Num]()
	assert world.is_resource_changed[Num]()
	world.insert_resource(BigNum{456})
	assert world.resource[BigNum]().v == 456
	world.insert_resource(BigNum{789})
	assert world.resource[BigNum]().v == 789
	{
		mut valuem := world.resource_mut[BigNum]()
		mut value := valuem.get_mut()
		assert value.v == 789
		value.v = 10
	}
	assert world.resource[BigNum]().v == 10, 'resource changes are preserved'
	assert world.remove_resource[BigNum]()? == BigNum{10}, 'removed resource has the correct value'
	assert world.get_resource[BigNum]() == none, 'removed resource no longer exists'
	assert world.remove_resource[BigNum]() == none, 'double remove returns nothing'
	world.insert_resource(BigNum{1})
	assert *world.get_resource[BigNum]()? == BigNum{1}, 're-inserting resources works'
	assert *world.get_resource[Num]()? == Num{123}, 'other resources are unaffected'
	assert world.component_id[Num]()? == resource_id, 'resource id does not change after removing / re-adding'
}

// lib.rs:1691 (counts through `values` until T5a)
fn test_clear_entities() {
	mut world := World.new()
	world.insert_resource(ResA{0})
	world.spawn(RA{1})
	world.spawn(RSparse{1})
	assert values[RA](world).len == 1
	assert values[RSparse](world).len == 1
	world.clear_entities()
	assert values[RA](world).len == 0, 'world should not contain table components'
	assert values[RSparse](world).len == 0, 'world should not contain sparse set components'
	assert world.get_resource[ResA]() == none, 'world should not contain resources'
}

struct TestResource1 {}

struct TestResource2 {
	s string
}

struct TestResource3 {
	v u8
}

// resource.rs:235 (Bevy's untyped `insert_resource_by_id` /
// `remove_resource_by_id` become the typed calls)
fn test_unique_resource_entities() {
	mut world := World.new()
	start := world.entities().count_spawned()
	id1 := world.init_resource[TestResource1]()
	assert world.entities().count_spawned() == start + 1
	world.insert_resource(TestResource2{'Foo'})
	assert world.entities().count_spawned() == start + 2
	// like component registration, which just makes it known to the world
	// that a component exists, registering a resource should not spawn an
	// entity.
	world.register_component[TestResource3]()
	assert world.entities().count_spawned() == start + 2
	world.insert_resource(TestResource3{20})
	assert world.entities().count_spawned() == start + 3
	e3 := world.resource_entity[TestResource3]()?
	assert world.remove_resource[TestResource3]() != none
	// the entity is stable: removing the resource should only remove the
	// component from the entity, not despawn the entity
	assert world.entities().count_spawned() == start + 3
	world.insert_resource(TestResource3{20})
	assert world.resource_entity[TestResource3]()? == e3
	e1 := world.resource_entity[TestResource1]()?
	world.remove_resource[TestResource1]()
	assert world.entities().count_spawned() == start + 3
	assert world.init_resource[TestResource1]() == id1
	assert world.resource_entity[TestResource1]()? == e1
	// trying to add a resource twice doesn't change the entity count
	world.insert_resource(TestResource2{'Bar'})
	assert world.entities().count_spawned() == start + 3
}

struct TestResource {}

@[ecs.Bundle]
struct ResourceByHand {
	r  TestResource
	is IsResource
}

// resource.rs:287. Bevy's `spawn(TestResource)` adds `IsResource` as a
// required component; Volery has no required components until Phase 3, so
// the conflicting entity is spawned with `IsResource` explicitly.
fn test_is_resource_presence() {
	mut world := World.new()
	id := world.init_resource[TestResource]()
	assert world.get_resource[TestResource]() != none
	first_entity := world.resource_entity[TestResource]()?
	assert world.get[IsResource](first_entity)?.resource_component_id() == id
	// Removing IsResource should invalidate the current TestResource entity
	world.remove[IsResource](first_entity)!
	assert world.get_resource[TestResource]() == none
	assert world.get[TestResource](first_entity) == none, 'Removing IsResource should also remove the Resource component it corresponds to'
	world.init_resource[TestResource]()
	second_entity := world.resource_entity[TestResource]()?
	assert world.get[IsResource](second_entity)?.resource_component_id() == id
	assert first_entity != second_entity, 'The first resource entity was invalidated, so the second initialization should be new'
	conflicting := world.spawn(ResourceByHand{TestResource{}, IsResource{id}})
	// This spawned resource conflicts with the canonical resource, so it was
	// cleaned up.
	assert world.get[TestResource](conflicting) == none
	assert world.get[IsResource](conflicting) == none
	assert world.get[TestResource](second_entity) != none
	assert world.get[IsResource](second_entity) != none
}

struct TestResourceValue {
	v u32
}

// Bevy's `TestFromWorld` implements `FromWorld`; in V the resource has a
// `from_world` method that `init_resource` calls on the new value.
struct TestFromWorld {
mut:
	v u32
}

fn (mut t TestFromWorld) from_world(mut w World) {
	t.v = w.resource[TestResourceValue]().v
}

// world/mod.rs:4415
fn test_init_resource_does_not_overwrite() {
	mut world := World.new()
	world.insert_resource(TestResourceValue{0})
	world.init_resource[TestFromWorld]()
	world.insert_resource(TestResourceValue{1})
	world.init_resource[TestFromWorld]()
	assert world.resource[TestFromWorld]().v == 0
}

struct R1 {}

struct R2 {}

// world/mod.rs:4836
fn test_world_resource_entity() {
	mut world := World.new()
	world.insert_resource(R1{})
	assert world.resource_entity[R1]() != none
	assert world.resource_entity[R2]() == none
}

// A new world holds one entity, the `DefaultQueryFilters` resource, with
// `Disabled` registered as a disabling component.
fn test_new_world_holds_default_query_filters() {
	mut world := World.new()
	assert world.entities().count_spawned() == 1
	filters := world.resource[DefaultQueryFilters]()
	assert filters.disabling_ids() == [world.component_id[Disabled]()?]
	world.register_disabling_component[R1]()
	assert world.resource[DefaultQueryFilters]().disabling_ids().len == 2
}

// Despawning a resource entity warns and forgets the resource.
fn test_despawning_a_resource_entity_forgets_the_resource() {
	mut world := World.new()
	world.insert_resource(R1{})
	e := world.resource_entity[R1]()?
	assert world.despawn(e)
	assert !world.contains_resource[R1]()
	world.insert_resource(R1{})
	assert world.resource_entity[R1]()? != e
}
