// morph_targets: a glTF mesh with morph targets playing its weights
// animation, logging the targets' names (Bevy's animation/morph_targets).
// Bevy loads MorphStressTest.gltf, which is not in the repository; this
// loads the generated assets/fixtures/animation/morph_grid.gltf (a grid
// with "Bulge" and "Stretch" targets) and plays `#Animation0`.
// Screenshot test: examples/ci/morph_targets.ron (fixed frame time).
import os
import volery
import volery.pkg.animation
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.environment_render
import volery.pkg.gltf_scene
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.transform
import volery.pkg.window
import volery.pkg.world_serialization

const gltf_path = 'morph_grid.gltf'

fn main() {
	dir := os.real_path(os.join_path(os.dir(@FILE), '..', '..', 'assets', 'fixtures', 'animation'))
	mut a := app.App.new()
	add_plugins(mut a, 'morph_targets', dir)
	a.insert_resource(light.GlobalAmbientLight{
		brightness: 150
	})
	a.add_systems(app.startup, ecs.system(Setup{}))
	a.add_systems(app.update, ecs.system(PlayAnimationWhenReady{}))
	a.add_systems(app.update, ecs.system(NameMorphs{}))
	a.run()
}

// add_plugins adds Bevy's `DefaultPlugins` as far as Volery has them:
// the headless group, then the window, rendering and animation plugins.
fn add_plugins(mut a app.App, title string, assets_dir string) {
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      title
				resolution: window.WindowResolution.new(1280, 720)
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{ file_path: assets_dir })
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.add_plugins(animation.AnimationPlugin{})
		.add_plugins(gltf_scene.GltfScenePlugin{})
}

// AnimationToPlay is the clip to start once the scene is spawned.
struct AnimationToPlay {
	graph_handle asset.Handle[animation.AnimationGraph]
	index        animation.AnimationNodeIndex
}

// PlayAnimationWhenReady starts the clip on the scene's animation player
// once the scene is spawned (Bevy's `play_animation_when_ready` observer
// of `WorldInstanceReady`, here a system: it looks for players below a
// root with `AnimationToPlay` that have no graph yet).
struct PlayAnimationWhenReady {
mut:
	world ecs.WorldAccess
}

fn (mut s PlayAnimationWhenReady) run() ! {
	mut w := s.world.get_mut()
	player_id := w.register_component[animation.AnimationPlayer]()
	graph_id := w.register_component[animation.AnimationGraphHandle]()
	for e in w.entities_with_id(player_id) {
		if _ := w.get_by_id(e, graph_id) {
			continue
		}
		mut up := e
		for {
			if to_play := w.get[AnimationToPlay](up) {
				pp := w.get_mut_by_id(e, player_id) or { break }
				mut player := unsafe { &animation.AnimationPlayer(pp) }
				player.play(to_play.index).repeat()
				w.insert(e, animation.AnimationGraphHandle{to_play.graph_handle})!
				break
			}
			up = w.parent(up) or { break }
		}
	}
}

struct Setup {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
	graphs   ecs.ResMut[asset.Assets[animation.AnimationGraph]]
}

fn (mut s Setup) run() ! {
	server := s.server.get()
	server.load[gltf_scene.GltfSceneAsset](gltf_path)
	graph, index := animation.animation_graph_from_clip(server.load[animation.AnimationClip]('${gltf_path}#Animation0'))
	s.commands.spawn(AnimationToPlay{s.graphs.get_mut().add(graph), index})
		.insert(world_serialization.WorldAssetRoot{server.load[world_serialization.WorldAsset]('${gltf_path}#Scene0')})
	s.commands.spawn(light.DirectionalLight{})
		.insert(transform.from_rotation(math.quat_from_rotation_z(f32(3.14159265) / 2.0)))
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(1.5, 1.0, 5.0).looking_at(math.vec3(0, 0.4, 0), math.vec3_y))
}

// NameMorphs logs the morph target names of each added mesh (Bevy's
// `name_morphs`, which reads `AssetEvent<Mesh>`).
struct NameMorphs {
mut:
	events ecs.MessageReader[asset.AssetEvent[mesh.Mesh]]
	meshes ecs.Res[asset.Assets[mesh.Mesh]]
}

fn (mut s NameMorphs) run() ! {
	for ev in s.events.read() {
		if ev.kind != .added {
			continue
		}
		m := s.meshes.get().get(ev.id) or { continue }
		if m.morph_target_names.len > 0 {
			println('Morph target names:')
			for name in m.morph_target_names {
				println('  ${name}')
			}
		}
	}
}
