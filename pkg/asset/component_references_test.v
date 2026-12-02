module asset

import volery.pkg.ecs

struct Picture {
	name string
}

struct PictureComponent {
pub mut:
	image Handle[Picture]
}

struct OptionalPicture {
	image ?Handle[Picture]
}

struct PictureHooks {
mut:
	inserts  int
	discards int
}

fn (c &PictureComponent) on_insert(mut world ecs.DeferredWorld, ctx ecs.HookContext) {
	_ = ctx
	mut hooks := world.resource_mut[PictureHooks]()
	hooks.get_mut().inserts++
}

fn (c &PictureComponent) on_discard(mut world ecs.DeferredWorld, ctx ecs.HookContext) {
	_ = ctx
	mut hooks := world.resource_mut[PictureHooks]()
	hooks.get_mut().discards++
}

fn test_component_handles_follow_structural_lifecycle() {
	mut world := ecs.World.new()
	mut assets := Assets.new[Picture]()
	first := assets.add(Picture{ name: 'first' })
	second := assets.add(Picture{ name: 'second' })
	world.insert_resource(assets)
	world.insert_resource(PictureHooks{})
	entity := world.spawn(PictureComponent{ image: first })
	assert assets.reference_count(first.id) == 1
	world.insert(entity, PictureComponent{ image: second })!
	assert assets.reference_count(first.id) == 0
	assert assets.reference_count(second.id) == 1
	world.modify_component[PictureComponent](entity, fn [first] (mut c PictureComponent) {
		c.image = first
	})!
	assert assets.reference_count(first.id) == 1
	assert assets.reference_count(second.id) == 0
	world.remove[PictureComponent](entity)!
	assert assets.reference_count(first.id) == 0
	world.insert(entity, PictureComponent{ image: second })!
	world.despawn(entity)
	assert assets.reference_count(second.id) == 0
	hooks := world.resource[PictureHooks]()
	assert hooks.inserts == 4
	assert hooks.discards == 4
}

fn test_optional_component_handle_and_registered_hooks() {
	mut world := ecs.World.new()
	mut assets := Assets.new[Picture]()
	handle := assets.add(Picture{})
	world.insert_resource(assets)
	world.insert_resource(PictureHooks{})
	mut hooks := world.register_component_hooks[OptionalPicture]()
	hooks.on_insert = fn (mut dw ecs.DeferredWorld, ctx ecs.HookContext) {
		_ = ctx
		mut log := dw.resource_mut[PictureHooks]()
		log.get_mut().inserts++
	}
	entity := world.spawn(OptionalPicture{ image: handle })
	assert assets.reference_count(handle.id) == 1
	world.insert(entity, OptionalPicture{})!
	assert assets.reference_count(handle.id) == 0
	world.insert(entity, OptionalPicture{ image: handle })!
	world.despawn(entity)
	assert assets.reference_count(handle.id) == 0
	assert world.resource[PictureHooks]().inserts == 3
}

fn test_multiple_components_and_explicit_owner_share_counts() {
	mut world := ecs.World.new()
	mut assets := Assets.new[Picture]()
	handle := assets.add(Picture{})
	owner := assets.retain(handle)!
	world.insert_resource(assets)
	first := world.spawn(OptionalPicture{ image: handle })
	second := world.spawn(OptionalPicture{ image: handle })
	assert assets.reference_count(handle.id) == 3
	world.despawn(first)
	assert assets.reference_count(handle.id) == 2
	owner.release()!
	assert assets.reference_count(handle.id) == 1
	world.despawn(second)
	assert assets.reference_count(handle.id) == 0
}

struct TwoPictures {
	first  Handle[Picture]
	second Handle[Picture]
}

@[volery.ecs.SparseSet]
struct SparsePicture {
	image Handle[Picture]
}

fn (picture &SparsePicture) on_discard(mut world ecs.DeferredWorld, ctx ecs.HookContext) {
	_ = ctx
	if world.contains_resource[PictureHooks]() {
		mut hooks := world.resource_mut[PictureHooks]()
		hooks.get_mut().discards++
	}
}

@[volery.ecs.Bundle]
struct PictureBundle {
	pair   TwoPictures
	sparse SparsePicture
}

fn test_bundle_duplicate_fields_sparse_storage_and_deferred_removal() {
	mut world := ecs.World.new()
	mut assets := Assets.new[Picture]()
	handle := assets.add(Picture{})
	world.insert_resource(assets)
	mut queue := ecs.CommandQueue{}
	mut commands := ecs.Commands.new(mut queue, world)
	entity := commands.spawn(PictureBundle{
		pair:   TwoPictures{ first: handle, second: handle }
		sparse: SparsePicture{ image: handle }
	}).id()
	assert assets.reference_count(handle.id) == 0
	queue.apply(mut world)
	assert assets.reference_count(handle.id) == 3
	commands = ecs.Commands.new(mut queue, world)
	commands.entity(entity).remove[TwoPictures]()
	queue.apply(mut world)
	assert assets.reference_count(handle.id) == 1
	world.despawn(entity)
	assert assets.reference_count(handle.id) == 0
}

fn test_component_removal_does_not_release_reinserted_uuid() {
	mut world := ecs.World.new()
	mut assets := Assets.new[Picture]()
	handle := handle_from_uuid[Picture]('picture')
	assets.insert(handle.id, Picture{})
	world.insert_resource(assets)
	entity := world.spawn(OptionalPicture{ image: handle })
	assert assets.reference_count(handle.id) == 1
	assets.remove(handle.id)?
	assets.insert(handle.id, Picture{})
	new_owner := assets.retain(handle)!
	world.despawn(entity)
	assert assets.reference_count(handle.id) == 1
	new_owner.release()!
}

fn test_bulk_clear_releases_component_claims() {
	mut world := ecs.World.new()
	mut assets := Assets.new[Picture]()
	handle := assets.add(Picture{})
	owner := assets.retain(handle)!
	world.insert_resource(assets)
	world.spawn(OptionalPicture{ image: handle })
	assert assets.reference_count(handle.id) == 2
	world.clear_entities()
	assert assets.reference_count(handle.id) == 1
	owner.release()!
}

struct ReplacePictureOnAdd {
	replacement Handle[Picture]
mut:
	event ecs.On[ecs.Add[OptionalPicture]]
	world ecs.WorldAccess
}

fn (mut observer ReplacePictureOnAdd) run() ! {
	mut world := observer.world.get_mut()
	world.insert(observer.event.entity(), OptionalPicture{ image: observer.replacement })!
}

fn test_add_observer_replacement_does_not_orphan_claims() {
	mut world := ecs.World.new()
	mut assets := Assets.new[Picture]()
	first := assets.add(Picture{})
	second := assets.add(Picture{})
	world.insert_resource(assets)
	world.add_observer(ecs.observer(ReplacePictureOnAdd{ replacement: second }))
	entity := world.spawn(OptionalPicture{ image: first })
	assert assets.reference_count(first.id) == 0
	assert assets.reference_count(second.id) == 1
	world.despawn(entity)
	assert assets.reference_count(second.id) == 0
}

struct InsertPictureOnDespawn {
	handle Handle[Picture]
mut:
	event ecs.On[ecs.Despawn[OptionalPicture]]
	world ecs.WorldAccess
}

fn (mut observer InsertPictureOnDespawn) run() ! {
	mut world := observer.world.get_mut()
	world.insert(observer.event.entity(), SparsePicture{ image: observer.handle })!
}

fn test_despawn_releases_components_added_by_observer() {
	mut world := ecs.World.new()
	mut assets := Assets.new[Picture]()
	handle := assets.add(Picture{})
	world.insert_resource(assets)
	world.insert_resource(PictureHooks{})
	world.add_observer(ecs.observer(InsertPictureOnDespawn{ handle: handle }))
	entity := world.spawn(OptionalPicture{})
	world.despawn(entity)
	assert assets.reference_count(handle.id) == 0
	assert world.resource[PictureHooks]().discards == 1
}

struct InsertPictureOnRemove {
	handle Handle[Picture]
mut:
	event ecs.On[ecs.Remove[OptionalPicture]]
	world ecs.WorldAccess
}

fn (mut observer InsertPictureOnRemove) run() ! {
	mut world := observer.world.get_mut()
	world.insert(observer.event.entity(), OptionalPicture{ image: observer.handle })!
	world.insert(observer.event.entity(), SparsePicture{ image: observer.handle })!
}

fn test_remove_uses_post_observer_archetype_and_releases_removed_claims() {
	mut world := ecs.World.new()
	mut assets := Assets.new[Picture]()
	handle := assets.add(Picture{})
	world.insert_resource(assets)
	world.add_observer(ecs.observer(InsertPictureOnRemove{ handle: handle }))
	entity := world.spawn(OptionalPicture{})
	world.remove[OptionalPicture](entity)!
	assert world.get[OptionalPicture](entity) == none
	assert world.get[SparsePicture](entity) != none
	assert assets.reference_count(handle.id) == 1
	world.despawn(entity)
	assert assets.reference_count(handle.id) == 0
}

@[volery.ecs.Bundle]
struct OptionalSparseBundle {
	optional OptionalPicture
	sparse   SparsePicture
}

fn test_bundle_removal_runs_hooks_for_newly_inserted_target() {
	mut world := ecs.World.new()
	mut assets := Assets.new[Picture]()
	handle := assets.add(Picture{})
	world.insert_resource(assets)
	world.insert_resource(PictureHooks{})
	world.add_observer(ecs.observer(InsertPictureOnRemove{ handle: handle }))
	entity := world.spawn(OptionalPicture{})
	world.remove[OptionalSparseBundle](entity)!
	assert world.get[OptionalPicture](entity) == none
	assert world.get[SparsePicture](entity) == none
	assert assets.reference_count(handle.id) == 0
	assert world.resource[PictureHooks]().discards == 1
}

fn test_asset_resource_replacement_rebinds_component_claims() {
	mut world := ecs.World.new()
	mut old_assets := Assets.new[Picture]()
	handle := handle_from_uuid[Picture]('picture')
	old_assets.insert(handle.id, Picture{ name: 'old store' })
	world.insert_resource(old_assets)
	entity := world.spawn(OptionalPicture{ image: handle })
	assert old_assets.reference_count(handle.id) == 1
	mut new_assets := Assets.new[Picture]()
	new_assets.insert(handle.id, Picture{ name: 'new store' })
	world.insert_resource(new_assets)
	assert old_assets.reference_count(handle.id) == 0
	assert new_assets.reference_count(handle.id) == 1
	world.despawn(entity)
	assert new_assets.reference_count(handle.id) == 0
}

fn is_component_reference[T]() bool {
	$if T is ecs.ComponentReference {
		return true
	}
	return false
}

fn is_component_reference_audit[T]() bool {
	$if T is ecs.ComponentReferenceAudit {
		return true
	}
	return false
}

fn is_reference_source[T]() bool {
	$if T is ecs.ComponentReferenceSource {
		return true
	}
	return false
}

fn is_reference_source_removal[T]() bool {
	$if T is ecs.ComponentReferenceSourceRemoval {
		return true
	}
	return false
}

fn is_asset_dependency[T]() bool {
	$if T is AssetDependency {
		return true
	}
	return false
}

// The interfaces are markers (see ecs.QueryTerm): a missing marker method
// would not fail to compile, ownership tracking would just stop.
fn test_marker_interfaces_are_implemented() {
	assert is_component_reference[Handle[Picture]]()
	assert is_component_reference_audit[Handle[Picture]]()
	assert is_reference_source[Assets[Picture]]()
	assert is_reference_source_removal[Assets[Picture]]()
	assert is_asset_dependency[Handle[Picture]]()
	assert is_asset_dependency[ExplicitDependency]()
	assert !is_component_reference[Picture]()
	assert !is_asset_dependency[Picture]()
}
