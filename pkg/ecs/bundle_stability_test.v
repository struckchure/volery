module ecs

@[heap]
struct MetadataClaimCounts {
mut:
	claims   int
	releases int
}

struct MetadataReference {
	counts &MetadataClaimCounts
}

// component_reference marks `MetadataReference` as ComponentReference; it is never called.
fn (_ MetadataReference) component_reference() {}

fn (reference MetadataReference) component_claim(mut world DeferredWorld) ?ComponentClaim {
	mut counts := reference.counts
	counts.claims++
	return ComponentClaim{
		release_fn: fn (data voidptr) {
			mut c := unsafe { &MetadataClaimCounts(data) }
			c.releases++
		}
		data:       counts
	}
}

struct MetadataRequired {
	value int = 9
}

struct MetadataOuter {
	value     int
	reference MetadataReference
}

fn (value MetadataOuter) required() []Required {
	return [require(MetadataRequired{})]
}

struct MetadataState {
mut:
	acted    bool
	adds     int
	inserts  int
	discards int
}

fn (value &MetadataOuter) on_add(mut world DeferredWorld, context HookContext) {
	world.resource_mut[MetadataState]().value.adds++
}

fn (value &MetadataOuter) on_insert(mut world DeferredWorld, context HookContext) {
	world.resource_mut[MetadataState]().value.inserts++
}

fn (value &MetadataOuter) on_discard(mut world DeferredWorld, context HookContext) {
	world.resource_mut[MetadataState]().value.discards++
}

struct MetadataNestedA {
	value int
}

struct MetadataNestedB {
	value int
}

@[Bundle]
struct MetadataNestedBundle {
	a MetadataNestedA
	b MetadataNestedB
}

struct RegisterMetadataOnDiscard {
mut:
	event On[Discard[MetadataOuter]]
	world WorldAccess
}

fn (mut observer RegisterMetadataOnDiscard) run() ! {
	mut world := observer.world.get_mut()
	if world.resource[MetadataState]().acted {
		return
	}
	world.resource_mut[MetadataState]().value.acted = true
	// Force relocation even when the array has spare capacity. Keep the old
	// allocation alive: cached metadata addresses must not point into it.
	old := world.bundles.infos
	cached := world.bundles.get(0)
	world.bundles.infos = old.clone()
	assert voidptr(world.bundles.get(0)) == voidptr(cached)
	assert old.len == world.bundles.infos.len
	// The nested operation registers and uses a previously unseen real bundle
	// while the outer insertion still holds its metadata pointer.
	nested := world.spawn_empty()
	world.insert(nested, MetadataNestedBundle{
		a: MetadataNestedA{13}
		b: MetadataNestedB{17}
	})!
	nested_a := world.get[MetadataNestedA](nested) or { panic('missing nested A') }
	nested_b := world.get[MetadataNestedB](nested) or { panic('missing nested B') }
	outer := world.get[MetadataOuter](observer.event.entity()) or { panic('missing outer component') }
	assert nested_a.value == 13
	assert nested_b.value == 17
	assert outer.value == 1
}

fn exercise_reentrant_metadata_registration(by_id bool) {
	mut world := World.new()
	world.insert_resource(MetadataState{})
	world.add_observer(observer(RegisterMetadataOnDiscard{}))
	first_counts := &MetadataClaimCounts{}
	second_counts := &MetadataClaimCounts{}
	first := MetadataOuter{1, MetadataReference{first_counts}}
	second := MetadataOuter{2, MetadataReference{second_counts}}
	id := world.register_component[MetadataOuter]()
	entity := world.spawn_empty()
	world.change_tick = 3
	if by_id {
		world.insert_by_id(entity, id, &first) or { panic(err) }
	} else {
		world.insert(entity, first) or { panic(err) }
	}
	cached := if by_id {
		world.component_bundle_info(id)
	} else {
		world.bundle_info(&first) or { panic(err) }
	}
	bundle_id := cached.id
	world.change_tick = 5
	if by_id {
		world.insert_by_id(entity, id, &second) or { panic(err) }
	} else {
		world.insert(entity, second) or { panic(err) }
	}
	assert world.resource[MetadataState]().acted
	assert voidptr(world.bundles.get(bundle_id)) == voidptr(cached)
	assert cached.parts.len == 1 && cached.parts[0].id == id
	current := world.get[MetadataOuter](entity) or { panic('missing replacement') }
	required := world.get[MetadataRequired](entity) or { panic('missing required component') }
	assert current.value == 2
	assert required.value == 9
	added, changed := world.tick_ptrs(entity, id) or { panic('missing component ticks') }
	assert world.change_tick == 6
	assert *added == 3
	assert *changed == world.change_tick
	assert first_counts.claims == 1 && first_counts.releases == 1
	assert second_counts.claims == 1 && second_counts.releases == 0
	state := world.resource[MetadataState]()
	assert state.adds == 1 && state.inserts == 2 && state.discards == 1
	world.flush_component_references()
	assert second_counts.claims == 1 && second_counts.releases == 0
	world.despawn(entity)
	assert second_counts.releases == 1
}

fn test_typed_replacement_keeps_metadata_stable_during_reentrant_registration() {
	exercise_reentrant_metadata_registration(false)
}

fn test_id_replacement_keeps_metadata_stable_during_reentrant_registration() {
	exercise_reentrant_metadata_registration(true)
}
