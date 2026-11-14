module ecs

struct ReentrantA {}

struct ReentrantB {
	value int
}

struct ReentrantLog {
mut:
	acted    bool
	adds     int
	discards int
}

fn (b &ReentrantB) on_add(mut world DeferredWorld, ctx HookContext) {
	_ = ctx
	world.resource_mut[ReentrantLog]().value.adds++
}

fn (b &ReentrantB) on_discard(mut world DeferredWorld, ctx HookContext) {
	_ = ctx
	world.resource_mut[ReentrantLog]().value.discards++
}

@[ecs.Bundle]
struct ReentrantBundle {
	a ReentrantA
	b ReentrantB
}

struct ChangeBundleOnDiscard {
	insert_b bool
mut:
	event On[Discard[ReentrantA]]
	world WorldAccess
}

fn (mut observer ChangeBundleOnDiscard) run() ! {
	mut world := observer.world.get_mut()
	if world.resource[ReentrantLog]().acted {
		return
	}
	world.resource_mut[ReentrantLog]().value.acted = true
	if observer.insert_b {
		world.insert(observer.event.entity(), ReentrantB{ value: 10 })!
	} else {
		world.remove[ReentrantB](observer.event.entity())!
	}
}

fn test_discard_observer_inserts_initially_absent_bundle_member() {
	mut world := World.new()
	world.insert_resource(ReentrantLog{})
	world.add_observer(observer(ChangeBundleOnDiscard{ insert_b: true }))
	entity := world.spawn(ReentrantA{})
	world.increment_change_tick()
	world.insert(entity, ReentrantBundle{ b: ReentrantB{ value: 20 } })!
	assert world.get[ReentrantB](entity)?.value == 20
	assert world.resource[ReentrantLog]().adds == 1
	assert world.resource[ReentrantLog]().discards == 1
	id := world.register_component[ReentrantB]()
	assert world.ticks_by_id(entity, id)?.added == world.change_tick()
}

fn test_discard_observer_removes_existing_bundle_member_before_write() {
	mut world := World.new()
	world.insert_resource(ReentrantLog{})
	world.add_observer(observer(ChangeBundleOnDiscard{}))
	entity := world.spawn(ReentrantBundle{ b: ReentrantB{ value: 10 } })
	world.increment_change_tick()
	world.insert(entity, ReentrantBundle{ b: ReentrantB{ value: 20 } })!
	assert world.get[ReentrantB](entity)?.value == 20
	assert world.resource[ReentrantLog]().adds == 2
	assert world.resource[ReentrantLog]().discards == 1
	id := world.register_component[ReentrantB]()
	assert world.ticks_by_id(entity, id)?.added == world.change_tick()
}
