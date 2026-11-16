module gltf_scene

import x.json2
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.gltf
import volery.pkg.mesh
import volery.pkg.pbr

fn test_node_extras_preserve_absent_null_and_object_on_explicit_spawn() ! {
	g := gltf.parse('{"asset":{"version":"2.0"},
		"nodes":[{},{"extras":null},{"extras":{"items":[{"label":"authored"},7]}}],
		"scenes":[{"nodes":[0,1,2]}]}'.bytes(), {})!
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	asset.init_asset[mesh.Mesh](mut application)
	asset.init_asset[pbr.StandardMaterial](mut application)
	mut world := application.world_mut()
	first := spawn_scene(&g, 0, &pbr.GltfPbrAssets{}, mut world, SpawnOptions{})!
	second := spawn_scene(&g, 0, &pbr.GltfPbrAssets{}, mut world, SpawnOptions{})!
	assert world.get[gltf.GltfExtras](first.root) == none
	assert world.get[gltf.GltfExtras](first.nodes[0]) == none
	assert world.get[NodeSource](first.nodes[0])?.node.extras == none
	null_value := json2.decode[json2.Any]('null')!
	assert world.get[gltf.GltfExtras](first.nodes[1])?.value == null_value
	assert world.get[NodeSource](first.nodes[1])?.node.extras? == null_value
	assert_extras_items(world.get[gltf.GltfExtras](first.nodes[2])?.value)!
	// Mutate nested containers from one component, not just its top-level field.
	object := world.get[gltf.GltfExtras](first.nodes[2])?.value.as_map()
	mut items := object['items']! as []json2.Any
	mut nested := items[0].as_map()
	nested['label'] = json2.Any('edited')
	items[1] = json2.Any(99)
	assert items[0].as_map()['label']!.str() == 'edited'
	assert_extras_items(g.nodes[2].extras?)!
	assert_extras_items(world.get[NodeSource](first.nodes[2])?.node.extras?)!
	assert_extras_items(world.get[gltf.GltfExtras](second.nodes[2])?.value)!
	assert_extras_items(world.get[NodeSource](second.nodes[2])?.node.extras?)!
	first.despawn(mut world)!
	second.despawn(mut world)!
}

fn assert_extras_items(value json2.Any) ! {
	object := value.as_map()
	items := object['items']! as []json2.Any
	assert items.len == 2
	assert items[0].as_map()['label']!.str() == 'authored'
	assert items[1].f64() == 7
}
