module gltf_scene

import os
import time
import math as stdmath
import volery.pkg.animation
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.gltf
import volery.pkg.image
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.world_serialization

fn fixture(name string) !gltf.Gltf {
	return gltf.load(os.join_path(os.dir(@FILE), '..', '..', 'assets', 'fixtures', 'animation',
		name))
}

// Clips from glTF channels: target ids from the node name paths, LINEAR /
// STEP / CUBICSPLINE curves (Bevy's glTF loader).
fn test_animation_clips_from_channels() {
	g := fixture('skinned_strip.gltf')!
	clips, names := animation_clips(&g)!
	assert names == ['Wave', 'Bounce', 'Pulse']
	upper := animation.target_id_from_names(['Root', 'Upper'])
	root := animation.target_id_from_names(['Root'])
	rot := animation.animated_field[transform.Transform, math.Quat]('rotation')
	tr := animation.animated_field[transform.Transform, math.Vec3]('translation')
	sc := animation.animated_field[transform.Transform, math.Vec3]('scale')
	assert clips[0].duration() == 2
	mid := animation.value_of[math.Quat](clips[0].sample_clamped(rot, upper, 1.0) or { panic('none') })
	assert stdmath.abs(mid.z - f32(stdmath.sin(stdmath.pi / 8))) < 1e-5
	// STEP holds the value until the next key
	assert animation.value_of[math.Vec3](clips[1].sample_clamped(tr, root, 0.75) or { panic('none') }).y == 0.25
	// CUBICSPLINE with zero tangents eases: halfway is halfway
	s := animation.value_of[math.Vec3](clips[2].sample_clamped(sc, upper, 0.5) or { panic('none') })
	assert stdmath.abs(s.x - 1.125) < 1e-5
	assert roots_of(&g) == [1]
}

fn roots_of(g &gltf.Gltf) []int {
	mut r := animation_roots(g).keys()
	r.sort()
	return r
}

fn scene_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(vtime.TimePlugin{})
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(mesh.MeshPlugin{})
	asset.init_asset[pbr.StandardMaterial](mut a)
	asset.init_asset[image.Image](mut a)
	a.add_plugins(animation.AnimationPlugin{})
	return a
}

// Spawning adds the player on the animation root, target ids and
// `AnimatedBy` below it, and the skin with its joints; playing a clip
// moves the joint.
fn test_spawned_skinned_scene_is_animated() {
	g := fixture('skinned_strip.gltf')!
	mut a := scene_app()
	a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{vtime.duration_from_secs_f32(0.5)}))
	mut w := a.world_mut()
	mut materials := asset.Assets[pbr.StandardMaterial]{
		store: w.resource[asset.Assets[pbr.StandardMaterial]]().store
	}
	mut images := asset.Assets[image.Image]{
		store: w.resource[asset.Assets[image.Image]]().store
	}
	converted := pbr.insert_gltf_materials(&g, mut materials, mut images, [])!
	inst := spawn_scene(&g, 0, &converted, mut w, SpawnOptions{})!
	strip := inst.nodes[0]
	root := inst.nodes[1]
	upper := inst.nodes[2]
	skin := w.get[mesh.SkinnedMesh](strip) or { panic('no skin') }
	assert skin.joints == [root, upper]
	assert w.get[animation.AnimationPlayer](root) != none
	assert w.get[animation.AnimationPlayer](strip) == none
	assert (w.get[animation.AnimatedBy](upper) or { panic('x') }).entity == root
	assert *(w.get[animation.AnimationTargetId](upper) or { panic('x') }) == animation.target_id_from_names([
		'Root',
		'Upper',
	])
	poses := unsafe { &asset.Assets[mesh.SkinnedMeshInverseBindposes](w.resource_ptr[asset.Assets[mesh.SkinnedMeshInverseBindposes]]()) }
	ib := poses.get(skin.inverse_bindposes.id) or { panic('x') }
	assert ib.bindposes[1].transform_point3(math.vec3(0, 1, 0)) == math.Vec3{}
	// play "Wave"
	clips, _ := animation_clips(&g)!
	mut clip_store := unsafe { &asset.Assets[animation.AnimationClip](w.resource_ptr[asset.Assets[animation.AnimationClip]]()) }
	mut graphs := unsafe { &asset.Assets[animation.AnimationGraph](w.resource_ptr[asset.Assets[animation.AnimationGraph]]()) }
	graph, node := animation.animation_graph_from_clip(clip_store.add(clips[0]))
	mut player := animation.AnimationPlayer{}
	player.play(node).repeat()
	w.insert(root, player)!
	w.insert(root, animation.AnimationGraphHandle{graphs.add(graph)})!
	for _ in 0 .. 3 {
		a.update()
	}
	w = a.world_mut()
	r := (w.get[transform.Transform](upper) or { panic('x') }).rotation
	assert r.z > 0.05
}

// Morph targets reach the mesh; `MorphWeights` sit on the node with the
// mesh weights and the primitive refers to them.
fn test_spawned_morph_scene_has_weights() {
	g := fixture('morph_grid.gltf')!
	assert g.meshes[0].primitives[0].mesh.morph_target_count() == 2
	mut a := scene_app()
	mut w := a.world_mut()
	mut materials := asset.Assets[pbr.StandardMaterial]{
		store: w.resource[asset.Assets[pbr.StandardMaterial]]().store
	}
	mut images := asset.Assets[image.Image]{
		store: w.resource[asset.Assets[image.Image]]().store
	}
	converted := pbr.insert_gltf_materials(&g, mut materials, mut images, [])!
	inst := spawn_scene(&g, 0, &converted, mut w, SpawnOptions{})!
	grid := inst.nodes[0]
	assert (w.get[mesh.MorphWeights](grid) or { panic('x') }).weights == [f32(0), 0]
	assert (w.get[mesh.MeshMorphWeights](grid) or { panic('x') }).reference or { panic('x') } == grid
	meshes := unsafe { &asset.Assets[mesh.Mesh](w.resource_ptr[asset.Assets[mesh.Mesh]]()) }
	m := meshes.get(inst.meshes['Mesh0/Primitive0'].id) or { panic('x') }
	assert m.morph_target_count() == 2
	assert m.morph_targets[14].position.z > 0.3 // an inner vertex of "Bulge"
	clips, names := animation_clips(&g)!
	assert names == ['Morph']
	assert clips[0].duration() == 3
}

// The asset loader publishes `#AnimationN` clips (also by name) and
// `#InverseBindMatricesN`, and its scenes spawn skinned and animated.
fn test_loader_publishes_clips_and_skinned_scenes() ! {
	mut a := app.App.new()
	a.add_plugins(asset.AssetPlugin{})
	a.add_plugins(transform.TransformPlugin{})
	a.add_plugins(GltfScenePlugin{})
	server := a.world().resource[asset.AssetServer]()
	server.embed('models/strip.gltf', os.read_bytes(os.join_path(os.dir(@FILE), '..', '..',
		'assets', 'fixtures', 'animation', 'skinned_strip.gltf'))!)
	path := 'embedded://models/strip.gltf'
	handle := server.load[GltfSceneAsset](path)
	mut w := a.world_mut()
	mut models := asset.Assets[GltfSceneAsset]{
		store: w.resource[asset.Assets[GltfSceneAsset]]().store
	}
	owner := models.retain(handle)!
	wait_loaded(mut a, server, path)!
	model := models.get_handle(handle)?
	assert model.animations.len == 3 && model.skins.len == 1
	wave := server.get_handle[animation.AnimationClip]('${path}#Animation0')?
	assert model.named_animations['Wave'] == wave
	assert server.get_handle[mesh.SkinnedMeshInverseBindposes]('${path}#InverseBindMatrices0')? == model.skins[0]
	root := w.spawn(world_serialization.WorldAssetRoot{model.scenes[0]})
	for _ in 0 .. 3 {
		a.update()
	}
	w = a.world_mut()
	skinned := w.entities_with_id(w.register_component[mesh.SkinnedMesh]())
	assert skinned.len == 1
	players := w.entities_with_id(w.register_component[animation.AnimationPlayer]())
	assert players.len == 1
	owner.release()!
	_ = root
}

fn wait_loaded(mut a app.App, server &asset.AssetServer, path string) ! {
	for _ in 0 .. 500 {
		a.update()
		match server.load_state(path) {
			.loaded { return }
			.failed { return error('load failed: ${path}') }
			else {}
		}
		time.sleep(2 * time.millisecond)
	}
	return error('load timed out: ${path}')
}
