// Native compile/run regression: importing the explicit scene API must not
// require installing WorldSerializationPlugin or initializing its asset stores.
module main

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.gltf
import volery.pkg.gltf_scene
import volery.pkg.image
import volery.pkg.mesh
import volery.pkg.pbr

fn main() {
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	asset.init_asset[mesh.Mesh](mut application)
	asset.init_asset[pbr.StandardMaterial](mut application)
	asset.init_asset[image.Image](mut application)
	source := gltf.parse($embed_file('../../gltf/testdata/triangle.gltf').to_string().bytes(),
		{})!
	mut world := application.world_mut()
	mut materials := asset.Assets[pbr.StandardMaterial]{ store: world.resource[asset.Assets[pbr.StandardMaterial]]().store }
	mut images := asset.Assets[image.Image]{ store: world.resource[asset.Assets[image.Image]]().store }
	converted := pbr.insert_gltf_materials(&source, mut materials, mut images, [])!
	instance := gltf_scene.spawn_scene(&source, 0, &converted, mut world, gltf_scene.SpawnOptions{})!
	assert instance.primitives.len == 1
	assert world.entities().contains(instance.root)
	instance.despawn(mut world)!
	converted.release()!
}
