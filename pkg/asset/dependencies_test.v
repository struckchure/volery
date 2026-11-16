module asset

import volery.pkg.app

struct DependencyImage {
	value int
}

struct DependencyMaterial {
mut:
	image    Handle[DependencyImage]
	optional ?Handle[DependencyImage]
	layers   []Handle[DependencyImage]
}

struct DependencyScene {
	materials []Handle[DependencyMaterial]
}

struct NestedDependency {
	image ?Handle[DependencyImage]
}

struct NestedDependencyAsset {
	texture ?NestedDependency
	named   map[string]Handle[DependencyImage]
}

fn test_nested_asset_dependency_fields() {
	mut application := app.App.new()
	application.add_plugins(AssetPlugin{})
	init_asset[DependencyImage](mut application)
	init_asset[NestedDependencyAsset](mut application)
	world := application.world()
	mut images := Assets[DependencyImage]{ store: world.resource[Assets[DependencyImage]]().store }
	mut parents := Assets[NestedDependencyAsset]{ store: world.resource[Assets[NestedDependencyAsset]]().store }
	image := images.add(DependencyImage{})
	parent := parents.add(NestedDependencyAsset{
		texture: NestedDependency{ image: image }
		named:   {
			'image': image
		}
	})
	assert images.reference_count(image.id) == 2
	parents.remove(parent.id)?
	assert images.reference_count(image.id) == 0
}

fn test_assets_retain_direct_optional_and_array_dependencies() {
	mut application := app.App.new()
	application.add_plugins(AssetPlugin{})
	init_asset[DependencyImage](mut application)
	init_asset[DependencyMaterial](mut application)
	mut world := application.world_mut()
	mut images := Assets[DependencyImage]{ store: world.resource[Assets[DependencyImage]]().store }
	mut materials := Assets[DependencyMaterial]{ store: world.resource[Assets[DependencyMaterial]]().store }
	first := images.add(DependencyImage{})
	second := images.add(DependencyImage{})
	material := materials.add(DependencyMaterial{
		image:    first
		optional: second
		layers:   [first, second]
	})
	assert images.reference_count(first.id) == 2
	assert images.reference_count(second.id) == 2
	materials.insert(material.id, DependencyMaterial{ image: second })
	assert images.reference_count(first.id) == 0
	assert images.reference_count(second.id) == 1
	materials.remove(material.id)?
	assert images.reference_count(second.id) == 0
}

fn test_dependency_chain_and_shared_owners_release_on_removal() {
	mut application := app.App.new()
	application.add_plugins(AssetPlugin{})
	init_asset[DependencyImage](mut application)
	init_asset[DependencyMaterial](mut application)
	init_asset[DependencyScene](mut application)
	mut world := application.world_mut()
	mut images := Assets[DependencyImage]{ store: world.resource[Assets[DependencyImage]]().store }
	mut materials := Assets[DependencyMaterial]{ store: world.resource[Assets[DependencyMaterial]]().store }
	mut scenes := Assets[DependencyScene]{ store: world.resource[Assets[DependencyScene]]().store }
	image := images.add(DependencyImage{})
	material := materials.add(DependencyMaterial{ image: image })
	first := scenes.add(DependencyScene{ materials: [material] })
	second := scenes.add(DependencyScene{ materials: [material] })
	assert materials.reference_count(material.id) == 2
	assert images.reference_count(image.id) == 1
	scenes.remove(first.id)?
	assert materials.reference_count(material.id) == 1
	scenes.remove(second.id)?
	assert materials.reference_count(material.id) == 0
	materials.remove(material.id)?
	assert images.reference_count(image.id) == 0
}

fn test_mutable_asset_dependencies_reconcile_in_pre_update() {
	mut application := app.App.new()
	application.add_plugins(AssetPlugin{})
	init_asset[DependencyImage](mut application)
	init_asset[DependencyMaterial](mut application)
	mut world := application.world_mut()
	mut images := Assets[DependencyImage]{ store: world.resource[Assets[DependencyImage]]().store }
	mut materials := Assets[DependencyMaterial]{ store: world.resource[Assets[DependencyMaterial]]().store }
	first := images.add(DependencyImage{})
	second := images.add(DependencyImage{})
	material := materials.add(DependencyMaterial{ image: first })
	mut value := materials.get_mut_untracked(material.id)?
	value.image = second
	application.update()
	assert images.reference_count(first.id) == 0
	assert images.reference_count(second.id) == 1
}

fn test_removed_index_reinsertion_reclaims_allocator_slot() {
	mut application := app.App.new()
	application.add_plugins(AssetPlugin{})
	init_asset[DependencyImage](mut application)
	init_asset[DependencyMaterial](mut application)
	world := application.world()
	mut images := Assets[DependencyImage]{ store: world.resource[Assets[DependencyImage]]().store }
	mut materials := Assets[DependencyMaterial]{ store: world.resource[Assets[DependencyMaterial]]().store }
	image := images.add(DependencyImage{})
	first := materials.add(DependencyMaterial{ image: image })
	materials.remove(first.id)?
	materials.insert(first.id, DependencyMaterial{ image: image })
	second := materials.add(DependencyMaterial{ image: image })
	assert second.id.index.index != first.id.index.index
	assert materials.len() == 2
	assert images.reference_count(image.id) == 2
	materials.remove(first.id)?
	materials.remove(second.id)?
	assert images.reference_count(image.id) == 0
}

fn test_replacing_asset_stores_rebinds_dependency_registry() {
	mut application := app.App.new()
	application.add_plugins(AssetPlugin{})
	init_asset[DependencyImage](mut application)
	init_asset[DependencyMaterial](mut application)
	mut world := application.world_mut()
	mut old_images := Assets[DependencyImage]{ store: world.resource[Assets[DependencyImage]]().store }
	mut materials := Assets[DependencyMaterial]{ store: world.resource[Assets[DependencyMaterial]]().store }
	image := handle_from_uuid[DependencyImage]('image')
	old_images.insert(image.id, DependencyImage{})
	first := materials.add(DependencyMaterial{ image: image })
	assert old_images.reference_count(image.id) == 1
	mut new_images := Assets.new[DependencyImage]()
	new_images.insert(image.id, DependencyImage{})
	world.insert_resource(new_images)
	assert old_images.reference_count(image.id) == 0
	assert new_images.reference_count(image.id) == 1
	mut new_materials := Assets.new[DependencyMaterial]()
	world.insert_resource(new_materials)
	assert new_images.reference_count(image.id) == 0
	second := new_materials.add(DependencyMaterial{ image: image })
	assert new_images.reference_count(image.id) == 1
	new_materials.remove(second.id)?
	materials.remove(first.id)?
	assert new_images.reference_count(image.id) == 0
}

fn test_default_asset_dependency_is_not_the_first_child() {
	mut application := app.App.new()
	application.add_plugins(AssetPlugin{})
	init_asset[DependencyImage](mut application)
	init_asset[DependencyMaterial](mut application)
	world := application.world()
	mut images := Assets[DependencyImage]{ store: world.resource[Assets[DependencyImage]]().store }
	mut materials := Assets[DependencyMaterial]{ store: world.resource[Assets[DependencyMaterial]]().store }
	first := images.add(DependencyImage{})
	materials.add(DependencyMaterial{})
	assert images.reference_count(first.id) == 0
}
