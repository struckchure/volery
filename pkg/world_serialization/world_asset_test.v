module world_serialization

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.transform

struct RetainedAsset {
	value int
}

struct AssetComponent {
	handle asset.Handle[RetainedAsset]
}

struct TestBlueprint {
	handle asset.Handle[RetainedAsset]
}

fn (blueprint TestBlueprint) instantiate(mut world ecs.World, root ecs.Entity) !WorldInstance {
	child := world.spawn(AssetComponent{blueprint.handle})
	world.insert(child, ecs.ChildOf{root})!
	return WorldInstance{ entities: [child] }
}

fn test_typed_world_asset_interface_dependencies_and_root_lifecycle() ! {
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	application.add_plugins(WorldSerializationPlugin{})
	asset.init_asset[RetainedAsset](mut application)
	mut world := application.world_mut()
	mut retained := asset.Assets[RetainedAsset]{ store: world.resource[asset.Assets[RetainedAsset]]().store }
	mut scenes := asset.Assets[WorldAsset]{ store: world.resource[asset.Assets[WorldAsset]]().store }
	value := retained.add(RetainedAsset{42})
	scene := scenes.add(WorldAsset{
		blueprint:    TestBlueprint{value}
		dependencies: [asset.ExplicitDependency{value.id.untyped()}]
	})
	assert retained.reference_count(value.id) == 1
	root := world.spawn(WorldAssetRoot{scene})
	application.update()
	first := world.get[WorldInstance](root)?.entities[0]
	assert world.parent(first)? == root
	assert world.get[AssetComponent](first)?.handle == value
	assert retained.reference_count(value.id) == 2
	assert scenes.reference_count(scene.id) == 1
	scenes.insert(scene.id, WorldAsset{
		blueprint:    TestBlueprint{value}
		dependencies: [asset.ExplicitDependency{value.id.untyped()}]
	})
	application.update()
	assert !world.entities().contains(first)
	second := world.get[WorldInstance](root)?.entities[0]
	assert second != first
	replacement := scenes.add(WorldAsset{
		blueprint:    TestBlueprint{value}
		dependencies: [asset.ExplicitDependency{value.id.untyped()}]
	})
	world.insert(root, WorldAssetRoot{replacement})!
	application.update()
	assert !world.entities().contains(second)
	third := world.get[WorldInstance](root)?.entities[0]
	assert third != second
	world.remove[WorldAssetRoot](root)!
	application.update()
	assert !world.entities().contains(third)
	assert world.entities().contains(root)
	if _ := world.get[WorldInstance](root) {
		assert false, 'removed root must remove its instance marker'
	}
	for _ in 0 .. 3 {
		application.update()
	}
	assert !scenes.contains(scene.id)
	assert !scenes.contains(replacement.id)
	assert !retained.contains(value.id)
}

@[volery.reflect.TypePath('world_asset::Position')]
struct Position {
	x int
}

fn test_dynamic_world_is_a_real_typed_blueprint_with_entity_mapping() ! {
	mut source := ecs.World.new()
	source.register_reflect[Position]()
	entity := source.spawn(Position{7})
	// Avoid including App resources; the source only contains this entity.
	mut builder := DynamicWorldBuilder.from_world(source)
	builder.extract_entities([entity])
	scene := WorldAsset{ blueprint: builder.build() }
	mut target := ecs.World.new()
	target.register_reflect[Position]()
	root := target.spawn_empty()
	instance := scene.instantiate(mut target, root)!
	assert instance.entities.len == 1
	child := instance.entities[0]
	assert child != entity
	assert target.parent(child)? == root
	assert target.get[Position](child)?.x == 7
	target.despawn(root)
	assert !target.entities().contains(child)
	if _ := scene.instantiate(mut target, root) {
		assert false, 'explicit instantiation requires a live root'
	}
}

fn test_dynamic_blueprint_failure_cleans_created_entities() ! {
	scene := WorldAsset{
		blueprint: DynamicWorld.parse('(resources: {}, entities: {
			4294967297: (components: {"unregistered::Missing": ()})})')!
	}
	mut world := ecs.World.new()
	root := world.spawn_empty()
	before := world.all_entities().len
	if _ := scene.instantiate(mut world, root) {
		assert false
	}
	assert world.all_entities().len == before
}

struct FailingBlueprint {}

fn (_ FailingBlueprint) instantiate(mut world ecs.World, root ecs.Entity) !WorldInstance {
	child := world.spawn_empty()
	world.insert(child, ecs.ChildOf{root})!
	return error('deliberate replacement failure')
}

fn test_failed_reload_preserves_old_instance_and_other_roots_keep_spawning() ! {
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	application.add_plugins(WorldSerializationPlugin{})
	mut world := application.world_mut()
	mut scenes := asset.Assets[WorldAsset]{ store: world.resource[asset.Assets[WorldAsset]]().store }
	value := WorldAsset{
		blueprint: DynamicWorld{
			entities: [DynamicEntity{ entity: ecs.Entity.from_bits(4294967297) }]
		}
	}
	handle := scenes.add(value)
	root := world.spawn(WorldAssetRoot{handle})
	application.update()
	first := world.get[WorldInstance](root)?.entities[0]
	scenes.insert(handle.id, WorldAsset{ blueprint: FailingBlueprint{} })
	other := scenes.add(value)
	other_root := world.spawn(WorldAssetRoot{other})
	application.update()
	assert world.get[WorldInstance](root)?.entities == [first]
	assert world.children(root) == [first] // failed staging children were removed
	assert world.get[WorldInstance](other_root)?.entities.len == 1
	assert world.resource[WorldAssetDiagnostics]().errors[root.to_bits()].contains('deliberate')
	// A different pending handle must also preserve the visible old instance.
	pending := asset.handle_from_uuid[WorldAsset]('pending-world-replacement')
	world.insert(root, WorldAssetRoot{pending})!
	application.update()
	assert world.children(root) == [first]
	scenes.insert(pending.id, value)
	application.update()
	assert !world.entities().contains(first)
	assert world.get[WorldInstance](root)?.entities.len == 1
	assert root.to_bits() !in world.resource[WorldAssetDiagnostics]().errors
	world.despawn(root)
	world.despawn(other_root)
}

fn test_dynamic_resources_are_rejected_before_mutation() ! {
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	application.add_plugins(WorldSerializationPlugin{})
	mut world := application.world_mut()
	scene := WorldAsset{
		blueprint: DynamicWorld.parse('(resources: {"unregistered::Global": ()}, entities: {4294967297: (components: {})})')!
	}
	root := world.spawn_empty()
	before := world.all_entities().len
	scene.instantiate(mut world, root) or {
		assert err.msg().contains('cannot contain resources')
		assert world.all_entities().len == before
		return
	}
	assert false
}

fn test_mixed_root_types_are_rejected_before_mutation() ! {
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	application.add_plugins(WorldSerializationPlugin{})
	mut world := application.world_mut()
	mut scenes := asset.Assets[WorldAsset]{ store: world.resource[asset.Assets[WorldAsset]]().store }
	root := world.spawn_empty()
	typed := scenes.add(WorldAsset{ blueprint: DynamicWorld{} })
	world.insert(root, WorldAssetRoot{typed})!
	world.insert(root, DynamicWorldRoot{})!
	application.update()
	assert world.children(root).len == 0
	if _ := world.get[WorldInstance](root) {
		assert false
	}
	assert world.resource[WorldAssetDiagnostics]().errors[root.to_bits()].contains('mutually exclusive')
	world.remove[DynamicWorldRoot](root)!
	application.update()
	assert root.to_bits() !in world.resource[WorldAssetDiagnostics]().errors
	world.insert(root, DynamicWorldRoot{})!
	application.update()
	assert world.resource[WorldAssetDiagnostics]().errors[root.to_bits()].contains('mutually exclusive')
	world.remove[DynamicWorldRoot](root)!
	application.update()
	assert root.to_bits() !in world.resource[WorldAssetDiagnostics]().errors
}

fn test_typed_spatial_roots_supply_identity_and_preserve_authored_transforms() ! {
	mut source := ecs.World.new()
	source.register_reflect[transform.Transform]()
	child := source.spawn(transform.Transform{ translation: math.Vec3{3, 4, 5} })
	mut builder := DynamicWorldBuilder.from_world(source)
	builder.extract_entities([child])
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	application.add_plugins(transform.TransformPlugin{})
	application.add_plugins(WorldSerializationPlugin{})
	mut world := application.world_mut()
	world.register_reflect[transform.Transform]()
	mut scenes := asset.Assets[WorldAsset]{ store: world.resource[asset.Assets[WorldAsset]]().store }
	scene := scenes.add(WorldAsset{ blueprint: builder.build() })
	identity_root := world.spawn(WorldAssetRoot{scene})
	application.update()
	first := world.get[WorldInstance](identity_root)?.entities[0]
	assert world.get[transform.GlobalTransform](first)?.translation() == math.Vec3{3, 4, 5}
	authored_root := world.spawn(transform.Transform{ translation: math.Vec3{10, 0, 0} })
	world.insert(authored_root, WorldAssetRoot{scene})!
	application.update()
	second := world.get[WorldInstance](authored_root)?.entities[0]
	assert world.get[transform.Transform](authored_root)?.translation == math.Vec3{10, 0, 0}
	assert world.get[transform.GlobalTransform](second)?.translation() == math.Vec3{13, 4, 5}
}
