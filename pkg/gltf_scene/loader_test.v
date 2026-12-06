module gltf_scene

import time
import os
import x.json2
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.gltf
import volery.pkg.image
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.transform
import volery.pkg.world_serialization

fn wait_scene_asset(mut application app.App, server &asset.AssetServer, path string) ! {
	for _ in 0 .. 500 {
		application.update()
		if server.load_state(path) == .loaded {
			return
		}
		if server.load_state(path) == .failed {
			return error('scene asset load failed: ${path}')
		}
		time.sleep(2 * time.millisecond)
	}
	return error('scene asset load timed out: ${path}')
}

fn test_world_asset_labels_app_spawning_reload_removal_and_asset_lifetimes() ! {
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	application.add_plugins(transform.TransformPlugin{})
	application.add_plugins(GltfScenePlugin{})
	server := application.world().resource[asset.AssetServer]()
	fixture := os.read_file(os.join_path(os.dir(@FILE), '..', 'gltf', 'testdata', 'triangle.gltf'))!
	scene := fixture.replace('"primitives": [{"attributes": {"POSITION": 0}, "indices": 1}]',
		'"primitives":[{"attributes":{"POSITION":0},"indices":1,"material":0},{"attributes":{"POSITION":0},"indices":1}]')
		.replace('"nodes": [{"name": "Triangle", "mesh": 0}]', '"materials":[{}],
		"cameras":[{"type":"perspective","perspective":{"yfov":1,"znear":0.2,"zfar":25}}],
		"extensions":{"KHR_lights_punctual":{"lights":[{"type":"point","range":8},
			{"type":"spot","range":9,"spot":{"outerConeAngle":0.4}}]}},
		"nodes":[{"children":[1,2,3,4,5],"translation":[1,2,3]},
			{"mesh":0,"translation":[0,1,0],"extras":null},
			{"mesh":0,"extras":{"items":[{"label":"authored"},7]}},{"camera":0},
			{"extensions":{"KHR_lights_punctual":{"light":0}}},
			{"extensions":{"KHR_lights_punctual":{"light":1}}}]')
	text := scene.replace('"materials":[{}]', '"images":[{"uri":"pixel.png"}],
		"textures":[{"source":0}],
		"materials":[{"pbrMetallicRoughness":{"baseColorTexture":{"index":0}},
		"extensions":{"KHR_materials_clearcoat":{"clearcoatFactor":0.6}}}]')
	server.embed('models/scene.gltf', text.bytes())
	server.embed('models/pixel.png', image.encode_png(image.Image.new_fill(1, 1,
		[u8(100), 150, 200, 255], .rgba8_unorm))!)
	path := 'embedded://models/scene.gltf'
	handle := server.load[GltfSceneAsset](path)
	mut world := application.world_mut()
	mut models := asset.Assets[GltfSceneAsset]{ store: world.resource[asset.Assets[GltfSceneAsset]]().store }
	owner := models.retain(handle)!
	wait_scene_asset(mut application, server, path)!
	for _ in 0 .. 3 {
		application.update()
	}
	model := models.get_handle(handle)?
	scene_handle := server.get_handle[world_serialization.WorldAsset]('${path}#Scene0')?
	assert scene_handle == model.scenes[0]
	raw_scene := server.get_handle[gltf.GltfScene]('${path}#SceneData0')?
	assert world.resource[asset.Assets[gltf.GltfScene]]().contains(raw_scene.id)
	raw_mesh := server.get_handle[gltf.GltfMesh]('${path}#Mesh0')?
	raw_material := server.get_handle[gltf.GltfMaterial]('${path}#Material0')?
	raw_image := server.get_handle[image.Image]('${path}#Image0')?
	assert world.resource[asset.Assets[gltf.GltfMesh]]().contains(raw_mesh.id)
	assert world.resource[asset.Assets[gltf.GltfMaterial]]().contains(raw_material.id)
	assert world.resource[asset.Assets[image.Image]]().contains(raw_image.id)
	material_handle := server.get_handle[pbr.StandardMaterial]('${path}#PbrMaterial0')?
	mesh_handle := server.get_handle[mesh.Mesh]('${path}#Mesh0/Primitive0')?
	image_handle := server.get_handle[image.Image]('${path}#Texture0/sRGB')?
	materials := world.resource[asset.Assets[pbr.StandardMaterial]]()
	meshes := world.resource[asset.Assets[mesh.Mesh]]()
	images := world.resource[asset.Assets[image.Image]]()
	assert materials.get_handle(material_handle)?.base_color_texture?.handle == image_handle
	assert materials.get_handle(material_handle)?.clearcoat == 0.6
	root := world.spawn(world_serialization.WorldAssetRoot{scene_handle})
	application.update()
	instance := world.get[world_serialization.WorldInstance](root)?
	assert instance.entities.len == 1
	scene_root := instance.entities[0]
	assert world.parent(scene_root)? == root
	node_id := world.register_component[NodeSource]()
	mut nodes := map[int]ecs.Entity{}
	for entity in world.entities_with_id(node_id) {
		nodes[world.get[NodeSource](entity)?.index] = entity
	}
	assert nodes.len == 6
	assert world.get[gltf.GltfExtras](nodes[0]) == none
	assert world.get[NodeSource](nodes[0])?.node.extras == none
	null_value := json2.decode[json2.Any]('null')!
	assert world.get[gltf.GltfExtras](nodes[1])?.value == null_value
	assert world.get[NodeSource](nodes[1])?.node.extras? == null_value
	for value in [
		world.get[gltf.GltfExtras](nodes[2])?.value,
		world.get[NodeSource](nodes[2])?.node.extras?,
		model.source.nodes[2].extras?,
	] {
		items := value.as_map()['items']! as []json2.Any
		assert items.len == 2
		assert items[0].as_map()['label']!.str() == 'authored'
		assert items[1].f64() == 7
	}
	assert world.parent(nodes[1])? == nodes[0]
	assert world.get[transform.GlobalTransform](nodes[1])?.translation() == math.Vec3{1, 3, 3}
	assert world.get[camera.Projection](nodes[3])?.far() == 25
	assert !world.get[camera.Camera](nodes[3])?.is_active
	assert world.get[light.PointLight](nodes[4])?.range == 8
	assert world.get[light.SpotLight](nodes[5])?.outer_angle == 0.4
	for child in world.children(nodes[1]) {
		assert world.get[mesh.Mesh3d](child)?.handle == mesh_handle
			|| world.get[mesh.Mesh3d](child)?.handle == model.meshes['Mesh0/Primitive1']
	}
	first_drawable := world.children(nodes[1])[0]
	assert world.get[pbr.MeshMaterial3d[pbr.StandardMaterial]](first_drawable)?.handle == material_handle
	// A second instance shares the actual published handles, not mesh copies.
	second_root := world.spawn(world_serialization.WorldAssetRoot{scene_handle})
	application.update()
	assert meshes.len() == 2
	assert materials.len() == 2 // authored + implicit glTF default
	// Extras are per-instance values even though published render assets are shared.
	object := world.get[gltf.GltfExtras](nodes[2])?.value.as_map()
	mut edited_items := object['items']! as []json2.Any
	mut edited_nested := edited_items[0].as_map()
	edited_nested['label'] = json2.Any('edited')
	edited_items[1] = json2.Any(99)
	assert edited_items[0].as_map()['label']!.str() == 'edited'
	for value in [
		world.get[NodeSource](nodes[2])?.node.extras?,
		model.source.nodes[2].extras?,
	] {
		items := value.as_map()['items']! as []json2.Any
		assert items[0].as_map()['label']!.str() == 'authored'
		assert items[1].f64() == 7
	}
	mut other_nodes := 0
	for entity in world.entities_with_id(node_id) {
		if entity == nodes[2] || world.get[NodeSource](entity)?.index != 2 {
			continue
		}
		other_nodes++
		for value in [
			world.get[gltf.GltfExtras](entity)?.value,
			world.get[NodeSource](entity)?.node.extras?,
		] {
			items := value.as_map()['items']! as []json2.Any
			assert items[0].as_map()['label']!.str() == 'authored'
			assert items[1].f64() == 7
		}
	}
	assert other_nodes == 1
	owner.release()!
	application.update()
	assert meshes.contains(mesh_handle.id) && materials.contains(material_handle.id)
	assert images.contains(image_handle.id) // scene -> material -> image
	// Removing the component cleans descendants, even while root remains alive.
	world.remove[world_serialization.WorldAssetRoot](root)!
	application.update()
	assert world.entities().contains(root)
	assert !world.entities().contains(scene_root)
	if _ := world.get[world_serialization.WorldInstance](root) {
		assert false, 'removed WorldAssetRoot must remove its instance marker'
	}
	// Replacing scene contents at the same id rebuilds remaining roots.
	mut scenes := asset.Assets[world_serialization.WorldAsset]{ store: world.resource[asset.Assets[world_serialization.WorldAsset]]().store }
	previous := world.get[world_serialization.WorldInstance](second_root)?.entities[0]
	value := *scenes.get_handle(scene_handle)?
	scenes.insert(scene_handle.id, value)
	application.update()
	assert !world.entities().contains(previous)
	assert world.get[world_serialization.WorldInstance](second_root)?.entities[0] != previous
	world.despawn(second_root)
	for _ in 0 .. 4 {
		application.update()
	}
	assert !meshes.contains(mesh_handle.id)
	assert !materials.contains(material_handle.id)
	assert !images.contains(image_handle.id)
}

fn test_unsupported_required_material_and_static_runtime_abort_scene_publication() ! {
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	application.add_plugins(GltfScenePlugin{})
	server := application.world().resource[asset.AssetServer]()
	mut models := asset.Assets[GltfSceneAsset]{ store: application.world().resource[asset.Assets[GltfSceneAsset]]().store }
	for index, document in [
		'{"asset":{"version":"2.0"},"extensionsUsed":["KHR_materials_transmission"],"extensionsRequired":["KHR_materials_transmission"],
			"materials":[{"extensions":{"KHR_materials_transmission":{"transmissionFactor":1}}}],
			"scenes":[{"nodes":[]}]}',
		'{"asset":{"version":"2.0"},"materials":[{"extensions":{"KHR_materials_transmission":{"transmissionFactor":1}}}],
			"scenes":[{"nodes":[]}]}',
		'{"asset":{"version":"2.0"},"nodes":[{"weights":[1]}],"scenes":[{"nodes":[0]}]}',
	] {
		path := 'embedded://unsupported-${index}.gltf'
		server.embed(path.all_after('embedded://'), document.bytes())
		handle := server.load[GltfSceneAsset](path)
		owner := models.retain(handle)!
		if _ := wait_scene_asset(mut application, server, path) {
			assert false, document
		}
		assert server.load_state(path) == .failed
		assert server.get_handle[world_serialization.WorldAsset]('${path}#Scene0') == none
		assert server.get_handle[pbr.StandardMaterial]('${path}#PbrMaterial0') == none
		owner.release()!
	}
}

fn test_scene_label_retains_only_reachable_assets_and_can_spawn_after_parent_unloads() ! {
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	application.add_plugins(GltfScenePlugin{})
	server := application.world().resource[asset.AssetServer]()
	fixture := os.read_file(os.join_path(os.dir(@FILE), '..', 'gltf', 'testdata', 'triangle.gltf'))!
	text := fixture.replace('"meshes": [{"name": "Triangle", "primitives": [{"attributes": {"POSITION": 0}, "indices": 1}]}]',
		'"materials":[{},{}],"meshes":[
			{"primitives":[{"attributes":{"POSITION":0},"indices":1,"material":0}]},
			{"primitives":[{"attributes":{"POSITION":0},"indices":1,"material":1}]}]')
		.replace('"nodes": [{"name": "Triangle", "mesh": 0}]', '"nodes":[{"mesh":0},{"mesh":1}]')
		.replace('"scenes": [{"name": "Tiny", "nodes": [0]}]', '"scenes":[{"nodes":[0]},{"nodes":[1]}]')
	path := 'embedded://two-scenes.gltf'
	server.embed('two-scenes.gltf', text.bytes())
	mut world := application.world_mut()
	mut models := asset.Assets[GltfSceneAsset]{ store: world.resource[asset.Assets[GltfSceneAsset]]().store }
	model := server.load[GltfSceneAsset](path)
	model_owner := models.retain(model)!
	wait_scene_asset(mut application, server, path)!
	scene := server.get_handle[world_serialization.WorldAsset]('${path}#Scene0')?
	mut scenes := asset.Assets[world_serialization.WorldAsset]{ store: world.resource[asset.Assets[world_serialization.WorldAsset]]().store }
	scene_owner := scenes.retain(scene)!
	mesh0 := server.get_handle[mesh.Mesh]('${path}#Mesh0/Primitive0')?
	mesh1 := server.get_handle[mesh.Mesh]('${path}#Mesh1/Primitive0')?
	material0 := server.get_handle[pbr.StandardMaterial]('${path}#PbrMaterial0')?
	material1 := server.get_handle[pbr.StandardMaterial]('${path}#PbrMaterial1')?
	model_owner.release()!
	for _ in 0 .. 4 {
		application.update()
	}
	meshes := world.resource[asset.Assets[mesh.Mesh]]()
	materials := world.resource[asset.Assets[pbr.StandardMaterial]]()
	assert meshes.contains(mesh0.id) && materials.contains(material0.id)
	assert !meshes.contains(mesh1.id) && !materials.contains(material1.id)
	root := world.spawn(world_serialization.WorldAssetRoot{scene})
	application.update()
	assert world.get[world_serialization.WorldInstance](root)?.entities.len == 1
	assert meshes.len() == 1
	scene_owner.release()!
	world.despawn(root)
	for _ in 0 .. 4 {
		application.update()
	}
	assert !meshes.contains(mesh0.id) && !materials.contains(material0.id)
}

fn test_pending_world_asset_root_owns_scene_without_a_parent_lease() ! {
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	application.add_plugins(GltfScenePlugin{})
	server := application.world().resource[asset.AssetServer]()
	server.embed('pending-scene.gltf', os.read_bytes(os.join_path(os.dir(@FILE), '..',
		'gltf', 'testdata', 'triangle.gltf'))!)
	path := 'embedded://pending-scene.gltf'
	parent := server.load[GltfSceneAsset](path) // deliberately no strong parent owner
	scene := server.load[world_serialization.WorldAsset]('${path}#Scene0')
	mut world := application.world_mut()
	root := world.spawn(world_serialization.WorldAssetRoot{scene})
	for _ in 0 .. 500 {
		application.update()
		if _ := world.get[world_serialization.WorldInstance](root) {
			break
		}
		time.sleep(2 * time.millisecond)
	}
	assert world.get[world_serialization.WorldInstance](root)?.entities.len == 1
	for _ in 0 .. 4 {
		application.update()
	}
	assert !world.resource[asset.Assets[GltfSceneAsset]]().contains(parent.id)
	scene_assets := world.resource[asset.Assets[world_serialization.WorldAsset]]()
	assert scene_assets.contains(scene.id)
	mesh_handle := server.get_handle[mesh.Mesh]('${path}#Mesh0/Primitive0')?
	material := server.get_handle[pbr.StandardMaterial]('${path}#PbrDefaultMaterial')?
	assert world.resource[asset.Assets[mesh.Mesh]]().contains(mesh_handle.id)
	assert world.resource[asset.Assets[pbr.StandardMaterial]]().contains(material.id)
	assert world.resource[asset.Assets[mesh.Mesh]]().get_handle(mesh_handle)?.contains_attribute(mesh.attribute_normal.id)
	assert !world.resource[asset.Assets[pbr.StandardMaterial]]().get_handle(material)?.unlit
	world.despawn(root)
	for _ in 0 .. 4 {
		application.update()
	}
	assert !scene_assets.contains(scene.id)
	assert !world.resource[asset.Assets[mesh.Mesh]]().contains(mesh_handle.id)
	assert !world.resource[asset.Assets[pbr.StandardMaterial]]().contains(material.id)
}

fn test_scene_loader_prepares_lit_normals_and_uv1_tangents_without_mutating_source() ! {
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	application.add_plugins(GltfScenePlugin{})
	server := application.world().resource[asset.AssetServer]()
	fixture := os.read_file(os.join_path(os.dir(@FILE), '..', 'gltf', 'testdata', 'triangle.gltf'))!
	text := fixture.replace('{"uri": "data:application/octet-stream,%00%01%02", "byteLength": 3}',
		'{"uri": "data:application/octet-stream,%00%01%02", "byteLength": 3},
		{"uri":"uv.bin","byteLength":24}')
		.replace('{"buffer": 1, "byteLength": 3}]',
			'{"buffer": 1, "byteLength": 3},{"buffer":2,"byteLength":24}]')
		.replace('{"bufferView": 1, "componentType": 5121, "count": 3, "type": "SCALAR"}',
			'{"bufferView": 1, "componentType": 5121, "count": 3, "type": "SCALAR"},
			{"bufferView":2,"componentType":5126,"count":3,"type":"VEC2"}')
		.replace('"attributes": {"POSITION": 0}, "indices": 1',
			'"attributes":{"POSITION":0,"TEXCOORD_1":2},"indices":1,"material":0')
		.replace('"scene": 0,',
			'"scene":0,"images":[{"uri":"normal.png"}],"textures":[{"source":0}],
			"materials":[{"normalTexture":{"index":0,"texCoord":1}}],')
	server.embed('prepared/triangle.gltf', text.bytes())
	uv := mesh.float32x2([[f32(0), 0]!, [f32(1), 0]!, [f32(0), 1]!])
	server.embed('prepared/uv.bin', uv.data)
	server.embed('prepared/normal.png', image.encode_png(image.Image.new_fill(1, 1,
		[u8(128), 128, 255, 255], .rgba8_unorm))!)
	path := 'embedded://prepared/triangle.gltf'
	parent := server.load[GltfSceneAsset](path)
	mut world := application.world_mut()
	mut models := asset.Assets[GltfSceneAsset]{ store: world.resource[asset.Assets[GltfSceneAsset]]().store }
	owner := models.retain(parent)!
	wait_scene_asset(mut application, server, path)!
	model := models.get_handle(parent)?
	raw := model.source.meshes[0].primitives[0].mesh
	assert !raw.contains_attribute(mesh.attribute_normal.id)
	assert !raw.contains_attribute(mesh.attribute_tangent.id)
	assert raw.indices()?.to_u32() == [u32(0), 1, 2]
	handle := server.get_handle[mesh.Mesh]('${path}#Mesh0/Primitive0')?
	prepared := world.resource[asset.Assets[mesh.Mesh]]().get_handle(handle)?
	assert prepared.contains_attribute(mesh.attribute_normal.id)
	assert prepared.contains_attribute(mesh.attribute_tangent.id)
	assert !prepared.contains_attribute(mesh.attribute_uv_0.id)
	assert prepared.attribute(mesh.attribute_uv_1)?.data == uv.data
	for normal in prepared.attribute(mesh.attribute_normal)?.as_float3()? {
		assert normal[0] == 0 && normal[1] == 0 && normal[2] == 1
	}
	for tangent in prepared.attribute(mesh.attribute_tangent)?.as_float4()? {
		assert tangent[0] == 1 && tangent[1] == 0 && tangent[2] == 0
	}
	material := world.resource[asset.Assets[pbr.StandardMaterial]]().get_handle(model.materials[0])?
	assert !material.unlit
	assert material.normal_map_texture?.channel == .uv1
	root := world.spawn(world_serialization.WorldAssetRoot{model.scenes[0]})
	application.update()
	assert world.get[world_serialization.WorldInstance](root)?.entities.len == 1
	owner.release()!
	world.despawn(root)
}

struct ForeignTextureHandler {}

fn (_ ForeignTextureHandler) name() string {
	return 'TEST_foreign_texture'
}

fn (_ ForeignTextureHandler) convert(source &gltf.GltfMaterial, payload map[string]json2.Any, mut material pbr.StandardMaterial) ! {
	_ = source
	_ = payload
	// Index one could otherwise alias the first image in a temporary store.
	material.depth_map = pbr.MaterialTexture{
		handle: asset.Handle[image.Image]{
			id: asset.AssetId[image.Image]{
				index: asset.AssetIndex{ index: 1 }
			}
		}
	}
}

fn test_scene_material_handlers_cannot_alias_temporary_texture_ids() {
	handler := SceneMaterialHandler{ForeignTextureHandler{}}
	mut material := pbr.StandardMaterial{}
	handler.convert(&gltf.GltfMaterial{}, {}, mut material) or {
		assert err.msg().contains('external texture handles')
		return
	}
	assert false
}

// Bevy's `GltfConvertCoordinates`, from a `.meta` file: the converted
// mesh has x and z negated, the scene root and the mesh entity turn half
// about Y; a load without settings is unchanged.
fn test_convert_coordinates_from_meta_settings() ! {
	dir := os.join_path(os.vtmp_dir(), 'volery_gltf_convert_${os.getpid()}')
	os.mkdir_all(dir)!
	defer {
		os.rmdir_all(dir) or {}
	}
	fixture := os.read_file(os.join_path(os.dir(@FILE), '..', 'gltf', 'testdata', 'triangle.gltf'))!
	os.write_file(os.join_path(dir, 'converted.gltf'), fixture)!
	os.write_file(os.join_path(dir, 'converted.gltf.meta'), '(meta_format_version: "1.0", asset: Load(loader: "volery::gltf_scene::GltfSceneLoader", settings: (convert_coordinates: (rotate_scene_entity: true, rotate_meshes: true))))')!
	os.write_file(os.join_path(dir, 'plain.gltf'), fixture)!
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{ file_path: dir })
	application.add_plugins(GltfScenePlugin{})
	server := application.world().resource[asset.AssetServer]()
	mut world := application.world_mut()
	mut models := asset.Assets[GltfSceneAsset]{ store: world.resource[asset.Assets[GltfSceneAsset]]().store }
	mut positions := map[string][][3]f32{}
	mut roots := map[string]ecs.Entity{}
	mut owners := []asset.StrongHandle[GltfSceneAsset]{}
	for name in ['converted.gltf', 'plain.gltf'] {
		parent := server.load[GltfSceneAsset](name)
		owners << models.retain(parent)!
		wait_scene_asset(mut application, server, name)!
		handle := server.get_handle[mesh.Mesh]('${name}#Mesh0/Primitive0')?
		prepared := world.resource[asset.Assets[mesh.Mesh]]().get_handle(handle)?
		positions[name] = prepared.attribute(mesh.attribute_position)?.as_float3()?
		if name == 'converted.gltf' {
			for n in prepared.attribute(mesh.attribute_normal)?.as_float3()? {
				assert n[2] == -1
			}
		}
		roots[name] = world.spawn(world_serialization.WorldAssetRoot{models.get_handle(parent)?.scenes[0]})
	}
	application.update()
	for i, p in positions['plain.gltf'] {
		assert positions['converted.gltf'][i] == [-p[0], p[1], -p[2]]!
	}
	half_turn := math.quat_from_xyzw(0, 1, 0, 0)
	for name, root in roots {
		converted := name == 'converted.gltf'
		scene_root := world.get[world_serialization.WorldInstance](root)?.entities[0]
		assert world.get[transform.Transform](scene_root)?.rotation == if converted {
			half_turn
		} else {
			math.quat_identity
		}
		node := world.children(scene_root)[0]
		if converted {
			// The mesh moves to a child that turns it back.
			assert world.get[mesh.Mesh3d](node) == none
			child := world.children(node)[0]
			assert world.get[mesh.Mesh3d](child) != none
			assert world.get[transform.Transform](child)?.rotation == half_turn
		} else {
			assert world.get[mesh.Mesh3d](node) != none
		}
	}
	for owner in owners {
		owner.release()!
	}
}

// Two glTF files using the same image file share one image asset when an
// image loader is registered (Bevy's loader loads it by path), with the glTF
// sampler; no `Image0` label is published for it.
fn test_external_images_are_shared_between_gltf_files() ! {
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	application.add_plugins(image.ImagePlugin{})
	application.add_plugins(transform.TransformPlugin{})
	application.add_plugins(GltfScenePlugin{})
	server := application.world().resource[asset.AssetServer]()
	fixture := os.read_file(os.join_path(os.dir(@FILE), '..', 'gltf', 'testdata', 'triangle.gltf'))!
	text := fixture.replace('"primitives": [{"attributes": {"POSITION": 0}, "indices": 1}]',
		'"primitives":[{"attributes":{"POSITION":0},"indices":1,"material":0}]').replace('"nodes": [{"name": "Triangle", "mesh": 0}]',
		'"images":[{"uri":"pixel.png"}],"samplers":[{"magFilter":9728,"wrapS":33071}],
		"textures":[{"source":0,"sampler":0}],
		"materials":[{"pbrMetallicRoughness":{"baseColorTexture":{"index":0}}}],
		"nodes":[{"name":"Triangle","mesh":0}]')
	server.embed('models/a.gltf', text.bytes())
	server.embed('models/b.gltf', text.bytes())
	server.embed('models/pixel.png', image.encode_png(image.Image.new_fill(1, 1,
		[u8(100), 150, 200, 255], .rgba8_unorm))!)
	a := server.load[GltfSceneAsset]('embedded://models/a.gltf')
	b := server.load[GltfSceneAsset]('embedded://models/b.gltf')
	mut store := asset.Assets[GltfSceneAsset]{
		store: application.world().resource[asset.Assets[GltfSceneAsset]]().store
	}
	owner_a := store.retain(a)!
	owner_b := store.retain(b)!
	defer {
		owner_a.release() or {}
		owner_b.release() or {}
	}
	wait_scene_asset(mut application, server, 'embedded://models/a.gltf')!
	wait_scene_asset(mut application, server, 'embedded://models/b.gltf')!
	world := application.world()
	models := world.resource[asset.Assets[GltfSceneAsset]]()
	materials := world.resource[asset.Assets[pbr.StandardMaterial]]()
	ma := materials.get_handle(models.get_handle(a)?.materials[0])?
	mb := materials.get_handle(models.get_handle(b)?.materials[0])?
	ta := ma.base_color_texture?.handle
	assert ta == mb.base_color_texture?.handle
	assert ta == server.get_handle[image.Image]('embedded://models/pixel.png')?
	if _ := server.get_handle[image.Image]('embedded://models/a.gltf#Image0') {
		assert false, 'an external image needs no labelled copy'
	}
	for _ in 0 .. 200 {
		application.update()
		if server.is_loaded('embedded://models/pixel.png') {
			break
		}
		time.sleep(2 * time.millisecond)
	}
	img := application.world().resource[asset.Assets[image.Image]]().get_handle(ta)?
	assert img.format == .rgba8_unorm_srgb
	assert img.sampler.descriptor.mag_filter == .nearest
	assert img.sampler.descriptor.address_mode_u == .clamp_to_edge
}
