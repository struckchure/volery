// animation_graph: three clips of one model blended by an animation graph
// shaped like Bevy's Fox graph (a root blend node with one clip and a
// half-weight blend node of two clips), with the node weights changed from
// the keyboard; the graph is built in code, or loaded from an
// `.animgraph.ron` file, and can be saved to one (Bevy's
// animation/animation_graph). Bevy drags weights in a UI and plays
// Fox.glb; this port has no UI (keys 1-3 select a clip node, up and down
// change its weight) and plays the three clips of the generated
// assets/fixtures/animation/skinned_strip.gltf.
//
//   --no-load   build the graph in code (default: load
//               animation_graphs/strip.animgraph.ron if it exists)
//   --save      write the built graph to build/strip.animgraph.ron
import os
import volery
import volery.pkg.animation
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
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

const gltf_path = 'skinned_strip.gltf'
const graph_path = 'animation_graphs/strip.animgraph.ron'

fn main() {
	dir := os.real_path(os.join_path(os.dir(@FILE), '..', '..', 'assets', 'fixtures', 'animation'))
	mut a := app.App.new()
	a.insert_resource(light.GlobalAmbientLight{
		color:      color.color_white
		brightness: 2000
	})
	add_plugins(mut a, 'animation_graph', dir)
	a.insert_resource(Settings{
		load: '--no-load' !in os.args && os.is_file(os.join_path(dir, graph_path))
		save: '--save' in os.args
	})
	a.add_systems(app.startup, ecs.system(SetupAssets{}))
	a.add_systems(app.startup, ecs.system(SetupScene{}))
	a.add_systems(app.update, ecs.system(InitAnimations{}))
	a.add_systems(app.update, ecs.system(HandleWeightKeys{}))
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

struct Settings {
	load bool
	save bool
}

// ExampleAnimationGraph holds the graph and its clip nodes (Bevy's
// resource of the same name).
struct ExampleAnimationGraph {
mut:
	graph    asset.Handle[animation.AnimationGraph]
	nodes    []animation.AnimationNodeIndex
	selected int
}

struct SetupAssets {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
	graphs   ecs.ResMut[asset.Assets[animation.AnimationGraph]]
	settings ecs.Res[Settings]
}

fn (mut s SetupAssets) run() ! {
	server := s.server.get()
	server.load[gltf_scene.GltfSceneAsset](gltf_path)
	clip_paths := ['${gltf_path}#Animation0', '${gltf_path}#Animation1', '${gltf_path}#Animation2']
	if s.settings.get().load {
		// Bevy's `.animgraph.ron` format; node 0 is the root blend node
		// and the clips are nodes 2 to 4, as in Bevy's Fox graph.
		handle := server.load[animation.AnimationGraph](graph_path)
		s.commands.insert_resource(ExampleAnimationGraph{
			graph: handle
			nodes: [animation.AnimationNodeIndex(2), 3, 4]
		})
		return
	}
	mut graph := animation.AnimationGraph.new()
	blend := graph.add_blend(0.5, graph.root)
	clips := clip_paths.map(server.load[animation.AnimationClip](it))
	n0 := graph.add_clip(clips[0], 1.0, graph.root)
	n1 := graph.add_clip(clips[1], 1.0, blend)
	n2 := graph.add_clip(clips[2], 1.0, blend)
	if s.settings.get().save {
		ron := graph.to_ron(fn [clips, clip_paths] (h asset.Handle[animation.AnimationClip]) ?string {
			for i, c in clips {
				if c == h {
					return clip_paths[i]
				}
			}
			return none
		}, [])!
		os.mkdir_all('build')!
		os.write_file('build/strip.animgraph.ron', ron)!
		println('saved build/strip.animgraph.ron')
	}
	s.commands.insert_resource(ExampleAnimationGraph{
		graph: s.graphs.get_mut().add(graph)
		nodes: [n0, n1, n2]
	})
}

struct SetupScene {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
}

fn (mut s SetupScene) run() ! {
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(1.5, 1.5, 3.5).looking_at(math.vec3(0, 0.9, 0), math.vec3_y))
	s.commands.spawn(light.PointLight{
		intensity: 2_000_000
	})
		.insert(transform.from_xyz(-2, 3, 3))
	s.commands.spawn(world_serialization.WorldAssetRoot{s.server.get().load[world_serialization.WorldAsset]('${gltf_path}#Scene0')})
}

// InitAnimations starts every clip node on the scene's player once it
// exists (Bevy's `init_animations`).
struct InitAnimations {
mut:
	world ecs.WorldAccess
	done  bool
}

fn (mut s InitAnimations) run() ! {
	if s.done {
		return
	}
	mut w := s.world.get_mut()
	graph := w.get_resource[ExampleAnimationGraph]() or { return }
	player_id := w.register_component[animation.AnimationPlayer]()
	for e in w.entities_with_id(player_id) {
		pp := w.get_mut_by_id(e, player_id) or { continue }
		mut player := unsafe { &animation.AnimationPlayer(pp) }
		for n in graph.nodes {
			player.play(n).repeat()
		}
		w.insert(e, animation.AnimationGraphHandle{graph.graph})!
		s.done = true
	}
}

// HandleWeightKeys selects a clip node with 1-3 and changes its weight
// with the arrows (Bevy changes weights by dragging its UI nodes).
struct HandleWeightKeys {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	example ecs.ResMut[ExampleAnimationGraph] @[optional]
	graphs  ecs.ResMut[asset.Assets[animation.AnimationGraph]]
}

fn (mut s HandleWeightKeys) run() ! {
	keys := s.keys.get()
	mut example := s.example.opt() or { return }
	for i, k in [input.KeyCode.digit1, .digit2, .digit3] {
		if keys.just_pressed(k) {
			example.selected = i
		}
	}
	delta := if keys.just_pressed(.arrow_up) {
		f32(0.1)
	} else if keys.just_pressed(.arrow_down) {
		f32(-0.1)
	} else {
		return
	}
	mut graph := s.graphs.get_mut().get_mut(example.graph.id) or { return }
	mut node := graph.get_mut(example.nodes[example.selected]) or { return }
	w := node.weight + delta
	node.weight = if w < 0 {
		f32(0)
	} else if w > 1 {
		f32(1)
	} else {
		w
	}
	println('clip ${example.selected + 1}: weight ${node.weight:.1f}')
}
