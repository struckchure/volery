module asset

import volery.pkg.app
import volery.pkg.ecs

struct MutationAsset {
	value int
}

struct MutationComponent {
pub mut:
	handle Handle[MutationAsset]
}

struct MutationQuery {
mut:
	value &MutationComponent
}

struct MutationWrapperQuery {
mut:
	value ecs.Mut[MutationComponent]
}

struct NestedMutationHandles {
	handle ?Handle[MutationAsset]
}

struct NestedMutationOwner {
	atlas  ?NestedMutationHandles
	layers []Handle[MutationAsset]
	named  map[string]Handle[MutationAsset]
}

fn test_nested_optional_and_container_component_handles() {
	mut world := ecs.World.new()
	mut assets := Assets.new[MutationAsset]()
	handle := assets.add(MutationAsset{})
	world.insert_resource(assets)
	entity := world.spawn(NestedMutationOwner{
		atlas:  NestedMutationHandles{ handle: handle }
		layers: [handle]
		named:  {
			'image': handle
		}
	})
	assert assets.reference_count(handle.id) == 3
	world.despawn(entity)
	assert assets.reference_count(handle.id) == 0
}

fn test_default_component_handle_does_not_retain_first_asset() {
	mut world := ecs.World.new()
	mut assets := Assets.new[MutationAsset]()
	first := assets.add(MutationAsset{})
	assert first != Handle[MutationAsset]{}
	world.insert_resource(assets)
	entity := world.spawn(MutationComponent{})
	assert assets.reference_count(first.id) == 0
	world.despawn(entity)
}

fn test_get_mut_and_bypass_reconcile_at_boundary() {
	mut world := ecs.World.new()
	mut assets := Assets.new[MutationAsset]()
	first := assets.add(MutationAsset{})
	second := assets.add(MutationAsset{})
	world.insert_resource(assets)
	entity := world.spawn(MutationComponent{ handle: first })
	mut value := world.get_mut[MutationComponent](entity)?
	mut component := value.get_mut()
	component.handle = second
	assert assets.reference_count(first.id) == 1
	world.flush_component_references()
	assert assets.reference_count(first.id) == 0
	assert assets.reference_count(second.id) == 1
	// Reusing a wrapper must journal writes even without tick changes.
	component = value.bypass()
	component.handle = first
	world.flush_component_references()
	assert assets.reference_count(first.id) == 1
	assert assets.reference_count(second.id) == 0
	world.despawn(entity)
	assert assets.reference_count(first.id) == 0
}

fn test_dense_cursor_and_mut_wrappers_track_correct_rows() {
	mut world := ecs.World.new()
	mut assets := Assets.new[MutationAsset]()
	first := assets.add(MutationAsset{})
	second := assets.add(MutationAsset{})
	world.insert_resource(assets)
	for _ in 0 .. 3 {
		world.spawn(MutationComponent{ handle: first })
	}
	query := world.query[MutationQuery]()
	for mut row in query.iter_mut(mut world) {
		row.value.handle = second
	}
	world.flush_component_references()
	assert assets.reference_count(first.id) == 0
	assert assets.reference_count(second.id) == 3
	wrappers := world.query[MutationWrapperQuery]()
	for mut row in wrappers.iter_mut(mut world) {
		mut component := row.value.get_mut()
		component.handle = first
	}
	world.flush_component_references()
	assert assets.reference_count(first.id) == 3
	assert assets.reference_count(second.id) == 0
}

fn test_chunks_and_parallel_mutation_are_journaled() {
	mut world := ecs.World.new()
	mut assets := Assets.new[MutationAsset]()
	first := assets.add(MutationAsset{})
	second := assets.add(MutationAsset{})
	world.insert_resource(assets)
	for _ in 0 .. 4 {
		world.spawn(MutationComponent{ handle: first })
	}
	query := world.query[MutationQuery]()
	for chunk in query.chunks_mut(mut world)! {
		mut values := chunk.column[MutationComponent]()
		for mut value in values {
			value.handle = second
		}
	}
	world.flush_component_references()
	assert assets.reference_count(second.id) == 4
	mut q := world.query[MutationWrapperQuery]().query(world)
	q.par_iter_mut().for_each(fn [first] (mut row MutationWrapperQuery, worker int) {
		_ = worker
		mut component := row.value.get_mut()
		component.handle = first
	})
	world.flush_component_references()
	assert assets.reference_count(first.id) == 4
	assert assets.reference_count(second.id) == 0
}

fn test_mutated_then_removed_component_does_not_resurrect_claim() {
	mut world := ecs.World.new()
	mut assets := Assets.new[MutationAsset]()
	first := assets.add(MutationAsset{})
	second := assets.add(MutationAsset{})
	world.insert_resource(assets)
	entity := world.spawn(MutationComponent{ handle: first })
	id := world.register_component[MutationComponent]()
	pointer := world.get_mut_by_id(entity, id)?
	mut value := unsafe { &MutationComponent(pointer) }
	value.handle = second
	world.despawn(entity)
	world.flush_component_references()
	assert assets.reference_count(first.id) == 0
	assert assets.reference_count(second.id) == 0
}

fn test_asset_plugin_flushes_component_mutations_in_pre_update() {
	mut application := app.App.new()
	application.add_plugins(AssetPlugin{})
	init_asset[MutationAsset](mut application)
	mut world := application.world_mut()
	mut assets := Assets[MutationAsset]{ store: world.resource[Assets[MutationAsset]]().store }
	first := assets.add(MutationAsset{})
	second := assets.add(MutationAsset{})
	entity := world.spawn(MutationComponent{ handle: first })
	mut value := world.get_mut[MutationComponent](entity)?
	mut component := value.get_mut()
	component.handle = second
	application.update()
	assert assets.reference_count(first.id) == 0
	assert assets.reference_count(second.id) == 1
}
