module ecs

struct IdInsertRequired {
	value int = 7
}

@[Immutable]
struct IdInsertValue {
	value int
}

fn (value IdInsertValue) required() []Required {
	return [require(IdInsertRequired{})]
}

struct IdInsertLog {
mut:
	items []string
}

fn (value &IdInsertValue) on_add(mut world DeferredWorld, context HookContext) {
	world.resource_mut[IdInsertLog]().value.items << 'add ${value.value}'
}

fn (value &IdInsertValue) on_insert(mut world DeferredWorld, context HookContext) {
	world.resource_mut[IdInsertLog]().value.items << 'insert ${value.value}'
}

fn (value &IdInsertValue) on_discard(mut world DeferredWorld, context HookContext) {
	world.resource_mut[IdInsertLog]().value.items << 'discard ${value.value}'
}

fn test_insert_by_id_uses_normal_requirements_hooks_ticks_and_immutable_replacement() {
	mut world := World.new()
	world.insert_resource(IdInsertLog{})
	id := world.register_component[IdInsertValue]()
	entity := world.spawn_empty()
	first := IdInsertValue{1}
	world.change_tick = 3
	world.insert_by_id(entity, id, &first)!
	assert world.get[IdInsertValue](entity)?.value == 1
	assert world.get[IdInsertRequired](entity)?.value == 7
	assert world.get_mut_by_id(entity, id) == none
	added, changed := world.tick_ptrs(entity, id)?
	assert *added == 3 && *changed == 3
	info := world.component_bundle_info(id)
	bundle_id := info.id
	archetype := world.location(entity)!.archetype_id
	second := IdInsertValue{2}
	world.change_tick = 5
	world.insert_by_id(entity, id, &second)!
	assert world.component_bundle_info(id).id == bundle_id
	assert world.location(entity)!.archetype_id == archetype
	assert world.get[IdInsertValue](entity)?.value == 2
	replaced_added, replaced_changed := world.tick_ptrs(entity, id)?
	assert *replaced_added == 3 && *replaced_changed == 5
	assert world.resource[IdInsertLog]().items == ['add 1', 'insert 1', 'discard 1', 'insert 2']
}

@[Bundle]
struct IdInsertBundle {
	item IdInsertRequired
}

fn test_insert_by_id_singleton_cache_does_not_replace_typed_bundle_cache() {
	mut world := World.new()
	component := world.register_component[IdInsertBundle]()
	value := IdInsertBundle{IdInsertRequired{11}}
	typed := world.bundle_info(&value)!
	typed_id := typed.id
	entity := world.spawn_empty()
	world.insert_by_id(entity, component, &value)!
	assert world.get[IdInsertBundle](entity)?.item.value == 11
	assert world.get[IdInsertRequired](entity) == none
	singleton := world.component_bundle_info(component)
	assert singleton.id != typed_id
	assert singleton.parts.len == 1 && singleton.parts[0].id == component
	assert world.bundle_info(&value)!.id == typed_id
	flattened := world.spawn(value)
	assert world.get[IdInsertRequired](flattened)?.value == 11
	assert world.get[IdInsertBundle](flattened) == none
	// Reverse cache creation order must also preserve the two interpretations.
	mut reverse := World.new()
	reverse_id := reverse.register_component[IdInsertBundle]()
	whole := reverse.spawn_empty()
	reverse.insert_by_id(whole, reverse_id, &value)!
	parts := reverse.spawn(value)
	assert reverse.get[IdInsertBundle](whole)?.item.value == 11
	assert reverse.get[IdInsertRequired](parts)?.value == 11
	assert reverse.get[IdInsertBundle](parts) == none
}

@[heap]
struct IdInsertClaimCounts {
mut:
	claims   int
	releases int
}

struct IdInsertReference {
	counts &IdInsertClaimCounts
}

// component_reference marks `IdInsertReference` as ComponentReference; it is never called.
fn (_ IdInsertReference) component_reference() {}

fn (reference IdInsertReference) component_claim(mut world DeferredWorld) ?ComponentClaim {
	mut counts := reference.counts
	counts.claims++
	return ComponentClaim{
		release_fn: fn (data voidptr) {
			mut c := unsafe { &IdInsertClaimCounts(data) }
			c.releases++
		}
		data:       counts
	}
}

struct IdInsertReferences {
	reference IdInsertReference
}

fn test_insert_by_id_reconciles_reference_claims_through_normal_lifecycle() {
	mut world := World.new()
	id := world.register_component[IdInsertReferences]()
	first_counts := &IdInsertClaimCounts{}
	second_counts := &IdInsertClaimCounts{}
	first := IdInsertReferences{IdInsertReference{first_counts}}
	second := IdInsertReferences{IdInsertReference{second_counts}}
	entity := world.spawn_empty()
	world.insert_by_id(entity, id, &first)!
	assert first_counts.claims == 1 && first_counts.releases == 0
	world.insert_by_id(entity, id, &second)!
	assert first_counts.claims == 1 && first_counts.releases == 1
	assert second_counts.claims == 1 && second_counts.releases == 0
	world.flush_component_references()
	assert first_counts.releases == 1 && second_counts.claims == 1
	world.despawn(entity)
	assert second_counts.releases == 1
}

fn test_insert_by_id_rejects_invalid_id_null_value_and_nonspawned_entity() {
	mut world := World.new()
	id := world.register_component[IdInsertRequired]()
	value := IdInsertRequired{}
	entity := world.spawn_empty()
	cached := world.bundles.len()
	if _ := world.insert_by_id(entity, ComponentId(0xffffffff), &value) {
		assert false, 'unregistered component id must fail'
	}
	if _ := world.insert_by_id(entity, id, unsafe { nil }) {
		assert false, 'null component value must fail'
	}
	if _ := world.insert_by_id(entity_placeholder, id, &value) {
		assert false, 'unspawned entity must fail'
	}
	assert world.bundles.len() == cached
	assert world.get[IdInsertRequired](entity) == none
	world.despawn(entity)
	if _ := world.insert_by_id(entity, id, &value) {
		assert false, 'despawned entity must fail'
	}
}
