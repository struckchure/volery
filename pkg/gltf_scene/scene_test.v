module gltf_scene

import os
import math as stdmath
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.gltf
import volery.pkg.image
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.transform

fn scene_fixture() !gltf.Gltf {
	fixture := os.read_file(os.join_path(os.dir(@FILE), '..', 'gltf', 'testdata', 'triangle.gltf'))!
	text := fixture.replace('"primitives": [{"attributes": {"POSITION": 0}, "indices": 1}]',
		'"primitives":[{"attributes":{"POSITION":0},"indices":1,"material":0},{"attributes":{"POSITION":0},"indices":1}]')
		.replace('"nodes": [{"name": "Triangle", "mesh": 0}]',
			'"materials":[{}],
		"cameras":[{"type":"perspective","perspective":{"yfov":1,"znear":0.2,"zfar":25,"aspectRatio":2}},
			{"type":"orthographic","orthographic":{"xmag":2,"ymag":3,"znear":1,"zfar":11}}],
		"extensions":{"KHR_lights_punctual":{"lights":[
			{"type":"directional","intensity":100,"color":[0.5,0.25,0.125]},
			{"type":"point","intensity":10,"range":8},
			{"type":"spot","intensity":20,"range":9,"spot":{"innerConeAngle":0.1,"outerConeAngle":0.4}}]}},
		"nodes":[
			{"name":"parent","translation":[1,2,3],"children":[1,2,3,4,5]},
			{"name":"first","mesh":0,"translation":[0,1,0]},
			{"name":"second","mesh":0,"scale":[2,2,2]},
			{"camera":0,"extensions":{"KHR_lights_punctual":{"light":0}}},
			{"camera":1,"extensions":{"KHR_lights_punctual":{"light":1}}},
			{"extensions":{"KHR_lights_punctual":{"light":2}}}
		]')
	return gltf.parse(text.bytes(), {})
}

fn test_parsed_scene_spawns_hierarchy_shared_assets_cameras_and_physical_lights() ! {
	g := scene_fixture()!
	assert !g.meshes[0].primitives[0].mesh.contains_attribute(mesh.attribute_normal.id)
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	application.add_plugins(transform.TransformPlugin{})
	asset.init_asset[mesh.Mesh](mut application)
	asset.init_asset[pbr.StandardMaterial](mut application)
	asset.init_asset[image.Image](mut application)
	mut world := application.world_mut()
	mut materials := asset.Assets[pbr.StandardMaterial]{ store: world.resource[asset.Assets[pbr.StandardMaterial]]().store }
	mut images := asset.Assets[image.Image]{ store: world.resource[asset.Assets[image.Image]]().store }
	converted := pbr.insert_gltf_materials(&g, mut materials, mut images, [])!
	instance := spawn_scene(&g, 0, &converted, mut world, SpawnOptions{})!
	assert instance.nodes.len == 6 && instance.primitives.len == 4
	assert instance.meshes.len == 2
	prepared_meshes := asset.Assets[mesh.Mesh]{ store: world.resource[asset.Assets[mesh.Mesh]]().store }
	for _, handle in instance.meshes {
		prepared_mesh := prepared_meshes.get(handle.id)?
		assert prepared_mesh.contains_attribute(mesh.attribute_normal.id)
	}
	assert !g.meshes[0].primitives[0].mesh.contains_attribute(mesh.attribute_normal.id)
	assert world.get[transform.GlobalTransform](instance.root)?.affine == math.affine3a_identity
	assert world.children(instance.root) == [instance.nodes[0]]
	assert world.parent(instance.nodes[1])? == instance.nodes[0]
	assert world.get[NodeSource](instance.nodes[1])?.node.name == 'first'
	assert world.get[transform.Transform](instance.nodes[1])?.translation == math.Vec3{0, 1, 0}
	assert world.children(instance.nodes[1]).len == 2
	for primitive in instance.primitives {
		assert world.parent(primitive.entity)? == instance.nodes[primitive.node_index]
		assert world.get[transform.Transform](primitive.entity)?.to_matrix() == math.mat4_identity
		mh := world.get[mesh.Mesh3d](primitive.entity)?.handle
		assert mh == instance.meshes['Mesh0/Primitive${primitive.primitive_index}']
		material := world.get[pbr.MeshMaterial3d[pbr.StandardMaterial]](primitive.entity)?.handle
		if primitive.primitive_index == 0 {
			assert material == converted.materials[0]
		} else {
			assert material == instance.default_material?
			assert materials.get(material.id)?.metallic == 1
			assert materials.get(material.id)?.perceptual_roughness == 1
		}
	}
	perspective := world.get[camera.Projection](instance.nodes[3])?
	assert perspective.kind == .custom && perspective.far() == 25
	assert !world.get[camera.Camera](instance.nodes[3])?.is_active
	assert world.get[camera.Projection](instance.nodes[4])?.orthographic.area == math.rect(-2, -3, 2, 3)
	directional := world.get[light.DirectionalLight](instance.nodes[3])?
	assert directional.illuminance == 100
	assert directional.color.to_linear().red == 0.5
	point := world.get[light.PointLight](instance.nodes[4])?
	assert stdmath.abs(point.luminous_intensity()! - 10) < 0.00001
	assert point.range == 8
	spot := world.get[light.SpotLight](instance.nodes[5])?
	assert stdmath.abs(spot.luminous_intensity()! - 20) < 0.00001
	assert spot.inner_angle == 0.1 && spot.outer_angle == 0.4
	application.update()
	assert world.get[transform.GlobalTransform](instance.nodes[1])?.translation() == math.Vec3{1, 3, 3}
	first_mesh := instance.meshes['Mesh0/Primitive0']
	meshes := world.resource[asset.Assets[mesh.Mesh]]()
	assert meshes.reference_count(first_mesh.id) == 3 // Explicit lease + two instances.
	assert materials.reference_count(converted.materials[0].id) == 4 // Two leases + two instances.
	instance.release()!
	assert meshes.reference_count(first_mesh.id) == 2
	converted.release()!
	assert materials.reference_count(converted.materials[0].id) == 2
	instance.despawn(mut world)!
	assert !world.entities().contains(instance.root)
	assert meshes.reference_count(first_mesh.id) == 0
	assert materials.reference_count(converted.materials[0].id) == 0
}

fn test_scene_validation_does_not_insert_partial_entities_or_assets() ! {
	for failure in ['skin', 'morph', 'shear', 'missing_material', 'unbounded_light'] {
		mut g := scene_fixture()!
		match failure {
			// Skins and morph weights spawn since Phase 10; a missing skin
			// and a non-finite weight still fail before any insertion.
			'skin' { g.nodes[5].skin = 0 }
			'morph' { g.nodes[5].weights = [f32(stdmath.nan())] }
			'shear' { g.nodes[5].matrix = [f32(1), 0, 0, 0, 1, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1] }
			'missing_material' {}
			'unbounded_light' { g.lights[1].range = none }
			else {}
		}
		mut application := app.App.new()
		application.add_plugins(asset.AssetPlugin{})
		asset.init_asset[mesh.Mesh](mut application)
		asset.init_asset[pbr.StandardMaterial](mut application)
		mut world := application.world_mut()
		// Missing converted handles are validated before the first insertion.
		mut materials := asset.Assets[pbr.StandardMaterial]{ store: world.resource[asset.Assets[pbr.StandardMaterial]]().store }
		handle := materials.add(pbr.StandardMaterial{})
		converted := pbr.GltfPbrAssets{
			materials: if failure == 'missing_material' {
				[]asset.Handle[pbr.StandardMaterial]{}
			} else {
				[handle]
			}
		}
		before := world.entities().len()
		if _ := spawn_scene(&g, 0, &converted, mut world, SpawnOptions{}) {
			assert false
		}
		assert world.entities().len() == before
		assert world.resource[asset.Assets[mesh.Mesh]]().len() == 0
		assert materials.len() == 1
		assert materials.reference_count(handle.id) == 0
	}
}

fn test_single_primitive_uses_node_and_unbounded_light_policy_is_explicit() ! {
	mut g := scene_fixture()!
	g.meshes[0] = gltf.GltfMesh{ primitives: [g.meshes[0].primitives[1]] }
	g.lights[1].range = none
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	asset.init_asset[mesh.Mesh](mut application)
	asset.init_asset[pbr.StandardMaterial](mut application)
	mut world := application.world_mut()
	instance := spawn_scene(&g, 0, &pbr.GltfPbrAssets{}, mut world, SpawnOptions{ unbounded_light_range: f32(50) })!
	assert instance.primitives[0].entity == instance.nodes[1]
	assert instance.primitives[1].entity == instance.nodes[2]
	assert world.get[light.PointLight](instance.nodes[4])?.range == 50
	assert instance.meshes.len == 1
	instance.despawn(mut world)!
}

fn test_zero_node_weights_override_nonzero_mesh_defaults() ! {
	mut g := scene_fixture()!
	source := g.meshes[0]
	g.meshes[0] = gltf.GltfMesh{ ...source, weights: [f32(1)] }
	g.nodes[1].weights = [f32(0)]
	g.nodes[2].weights = [f32(0)]
	mut application := app.App.new()
	application.add_plugins(asset.AssetPlugin{})
	asset.init_asset[mesh.Mesh](mut application)
	asset.init_asset[pbr.StandardMaterial](mut application)
	mut world := application.world_mut()
	mut materials := asset.Assets[pbr.StandardMaterial]{ store: world.resource[asset.Assets[pbr.StandardMaterial]]().store }
	handle := materials.add(pbr.StandardMaterial{})
	converted := pbr.GltfPbrAssets{ materials: [handle] }
	instance := spawn_scene(&g, 0, &converted, mut world, SpawnOptions{})!
	assert instance.primitives.len == 4
	instance.despawn(mut world)!
}
