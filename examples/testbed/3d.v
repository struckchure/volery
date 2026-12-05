// 3d testbed (Bevy's `examples/testbed/3d.rs`): scenes switched with the
// space bar, each spawned on entering its state and despawned on leaving.
// Bounded runs (and screenshot runs with `CI_TESTING_CONFIG`) visit every
// scene as Bevy's `switch_scene_in_ci` does: a named screenshot some frames
// after the switch, then the next scene, and exit once all were visited.
// Each screenshot is also checked here (numeric oracles); the references are
// Volery-reviewed Metal captures (Phase 11 plan, decision 4).
// `VOLERY_TESTBED_SCENE=<name>` starts at a scene (Bevy's positional
// argument); a bounded run then checks that scene only.
// Ported: Light, Bloom, RenderLayers, and Bevy's two white furnaces as one
// scene (Phase 7's check: both furnaces side by side in a 704x192 band, a
// solid cube and a four-mip cube-array environment, 110 patches checked
// against the exact radiance). Simplified from Bevy: UV spheres instead of
// icospheres.
import math as stdmath
import os
import volery
import volery.pkg.animation
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.css
import volery.pkg.dev_tools.ci_testing
import volery.pkg.dev_tools.furnace
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.environment_render
import volery.pkg.gizmos
import volery.pkg.gizmos_render
import volery.pkg.gltf_scene
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.log
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.post_process
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.state
import volery.pkg.transform
import volery.pkg.window
import volery.pkg.world_serialization
import time

// The window's logical size (Bevy's default) and the furnace band in it.
const window_width = 1280
const window_height = 720
const furnace_width = 704
const furnace_height = 192

enum Scene {
	light
	bloom
	gltf
	animation
	gizmos
	gltf_coordinate_conversion
	white_furnaces
	render_layers
}

const all_scenes = [Scene.light, .bloom, .gltf, .animation, .gizmos, .gltf_coordinate_conversion,
	.white_furnaces, .render_layers]

// name is the scene's name in Bevy (and its screenshot's).
fn (s Scene) name() string {
	return match s {
		.light { 'Light' }
		.bloom { 'Bloom' }
		.gltf { 'Gltf' }
		.animation { 'Animation' }
		.gizmos { 'Gizmos' }
		.gltf_coordinate_conversion { 'GltfCoordinateConversion' }
		.white_furnaces { 'WhiteFurnaces' }
		.render_layers { 'RenderLayers' }
	}
}

fn (s Scene) next() Scene {
	i := all_scenes.index(s)
	return all_scenes[(i + 1) % all_scenes.len]
}

fn scene_from_name(name string) ?Scene {
	for sc in all_scenes {
		if sc.name().to_lower() == name.to_lower().replace('_', '') {
			return sc
		}
	}
	return none
}

fn scoped(sc Scene) state.DespawnOnExit[Scene] {
	return state.DespawnOnExit[Scene]{sc}
}

fn main() {
	mut initial := Scene.light
	mut only := false
	if name := os.getenv_opt('VOLERY_TESTBED_SCENE') {
		initial = scene_from_name(name) or {
			eprintln('Invalid Scene name: ${name}')
			exit(1)
		}
		only = true
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        '3d testbed'
				resolution:   window.WindowResolution.new(window_width, window_height)
				resizable:    false
				present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
					.immediate
				} else {
					.auto_vsync
				}
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(gizmos_render.GizmoRenderPlugin{})
		.add_plugins(animation.AnimationPlugin{})
		.add_plugins(gltf_scene.GltfScenePlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.insert_resource(Testbed{
		only: only
	})
	state.insert_state(mut a, initial)
	a.add_systems(state.on_enter(Scene.light), ecs.system(LightSetup{}))
	a.add_systems(state.on_enter(Scene.bloom), ecs.system(BloomSetup{}))
	a.add_systems(state.on_enter(Scene.gltf), ecs.system(GltfSetup{}))
	a.add_systems(state.on_enter(Scene.animation), ecs.system(AnimationSetup{}))
	a.add_systems(state.on_enter(Scene.gizmos), ecs.system(GizmosSetup{}))
	a.add_systems(app.update, ecs.system(DrawGizmos{}).run_if(state.in_state(Scene.gizmos)))
	a.add_systems(state.on_enter(Scene.gltf_coordinate_conversion), ecs.system(ConversionSetup{}))
	a.add_systems(app.update, ecs.system(DrawAxes{}).run_if(state.in_state(Scene.gltf_coordinate_conversion)))
	a.add_systems(state.on_enter(Scene.white_furnaces), ecs.system(FurnaceSetup{}))
	a.add_systems(state.on_enter(Scene.render_layers), ecs.system(RenderLayersSetup{}))
	a.add_systems(app.update, ecs.system(SwitchScene{}), ecs.system(FurnaceViews{}),
		ecs.system(SwitchSceneInCi{}))
	if a.run().is_error() {
		eprintln('testbed/3d: application exited with error')
		exit(1)
	}
	tb := a.world().resource[Testbed]()
	if tb.failures.len > 0 {
		eprintln('testbed/3d:\n' + tb.failures.join('\n'))
		exit(1)
	}
	if bounded() {
		if tb.visited.len == 0 {
			eprintln('testbed/3d: no scene was captured')
			exit(1)
		}
		println('TESTBED_3D_PASS: ${tb.visited.map(it.name()).join(', ')}')
	}
}

// SwitchScene moves to the next scene on Space (Bevy's `switch_scene`).
struct SwitchScene {
	keyboard ecs.Res[input.ButtonInput[input.KeyCode]]
	scene    ecs.Res[state.State[Scene]]
mut:
	next ecs.ResMut[state.NextState[Scene]]
}

fn (mut s SwitchScene) run() ! {
	// Bounded runs switch on their own (a stray key press in the focused
	// window must not skip a scene).
	if bounded() {
		return
	}
	if s.keyboard.get().just_pressed(.space) {
		log.info('Switching scene')
		cur := unsafe { &state.State[Scene](s.scene.get()) }
		s.next.get_mut().set(cur.get().next())
	}
}

// bounded is a run without a person: no `VOLERY_INTERACTIVE`, or a
// screenshot run with its `CI_TESTING_CONFIG`.
fn bounded() bool {
	return !sdl.interactive() || os.getenv('CI_TESTING_CONFIG') != ''
}

// ---------------------------------------------------------------------------
// Bounded runs: Bevy's `helpers::switch_scene_in_ci`, with a check per shot.

// ViewProbe is an extracted view at the screenshot: its matrix and viewport.
struct ViewProbe {
	clip_from_world math.Mat4
	viewport        [4]int
}

// pixel projects a world point into the capture through the view.
fn (v &ViewProbe) pixel(img &image.Image, p math.Vec3) [4]u8 {
	ndc := v.clip_from_world.project_point3(p)
	x := f32(v.viewport[0]) + (ndc.x * 0.5 + 0.5) * f32(v.viewport[2])
	y := f32(v.viewport[1]) + (0.5 - ndc.y * 0.5) * f32(v.viewport[3])
	return img.pixel_rgba8(u32(x), u32(y))
}

struct Testbed {
	only bool
mut:
	current  ?Scene
	frames   int
	shot     string
	views    []ViewProbe
	visited  []Scene
	failures []string
}

// settle_frames is how long a scene runs before its screenshot (Bevy waits
// 100 frames; Volery's scenes are ready sooner).
const settle_frames = 30

fn shot_path(sc Scene) string {
	if os.getenv('CI_TESTING_CONFIG') != '' {
		return './screenshot-${sc.name()}.png'
	}
	return 'build/testbed_3d/${sc.name()}.png'
}

struct SwitchSceneInCi {
	scene ecs.Res[state.State[Scene]]
mut:
	commands ecs.Commands
	next     ecs.ResMut[state.NextState[Scene]]
	testbed  ecs.ResMut[Testbed]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s SwitchSceneInCi) run() ! {
	if !bounded() {
		return
	}
	scene := unsafe { &state.State[Scene](s.scene.get()) }.get()
	mut tb := s.testbed.get_mut()
	if cur := tb.current {
		if cur != scene {
			tb.current = scene
			tb.frames = 0
		}
	} else {
		tb.current = scene
	}
	tb.frames++
	if tb.shot == '' {
		if tb.frames < settle_frames {
			return
		}
		path := shot_path(scene)
		os.mkdir_all(os.dir(path))!
		os.rm(path) or {}
		ctx := render.context()
		tb.views = ctx.views.map(ViewProbe{
			clip_from_world: it.clip_from_view.mul_mat4(it.world_from_view.inverse())
			viewport:        it.viewport
		})
		if scene == .white_furnaces {
			check_furnace_views(ctx) or { tb.failures << '${scene.name()}: ${err}' }
		}
		tb.shot = path
		s.commands.spawn(render.Screenshot{ path: path })
		log.info('Taking screenshot of ${scene.name()}')
		return
	}
	if !os.exists(tb.shot) || tb.frames > settle_frames + 60 {
		if tb.frames > settle_frames + 60 {
			tb.failures << '${scene.name()}: no screenshot'
		} else {
			return
		}
	} else {
		bytes := os.read_bytes(tb.shot)!
		captured := image.decode(bytes, .png, false)!
		check_scene(scene, &captured, tb.views) or { tb.failures << '${scene.name()}: ${err}' }
	}
	tb.shot = ''
	tb.visited << scene
	if tb.only || scene.next() in tb.visited {
		s.exit.write(app.AppExit.success())
		return
	}
	s.next.get_mut().set(scene.next())
}

fn check_scene(scene Scene, img &image.Image, views []ViewProbe) ! {
	match scene {
		.light { check_light(img, views[0])! }
		.bloom { check_bloom(img, views[0])! }
		.gltf { check_gltf(img, views[0])! }
		.animation { check_animation(img, views[0])! }
		.gizmos { check_gizmos(img, views[0])! }
		.gltf_coordinate_conversion { check_conversion(img, views[0])! }
		.white_furnaces { check_furnaces(img)! }
		.render_layers { check_render_layers(img, views)! }
	}
}

fn luma(p [4]u8) int {
	return (int(p[0]) + int(p[1]) + int(p[2])) / 3
}

// ---------------------------------------------------------------------------
// Light: every light type at once, with shadows.

struct LightSetup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s LightSetup) run() ! {
	sc := Scene.light
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{5, 5}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color:           color.color_white
			perceptual_roughness: 1
		})})
		.insert(scoped(sc))
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.cuboid(shape.Cuboid{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.Color(css.deep_pink)
		})})
		.insert(transform.from_xyz(0, 1, 0))
		.insert(scoped(sc))
	s.commands.spawn(light.PointLight{
		intensity:           100000
		color:               color.Color(css.red)
		shadow_maps_enabled: true
	})
		.insert(transform.from_xyz(1, 2, 0))
		.insert(scoped(sc))
	s.commands.spawn(light.SpotLight{
		intensity:           100000
		color:               color.Color(css.lime)
		shadow_maps_enabled: true
		inner_angle:         0.6
		outer_angle:         0.8
	})
		.insert(transform.from_xyz(-1, 2, 0).looking_at(math.Vec3{-1, 0, 0}, math.vec3_z))
		.insert(scoped(sc))
	s.commands.spawn(light.DirectionalLight{
		illuminance:         light.lux_overcast_day
		shadow_maps_enabled: true
	})
		.insert(transform.Transform{
			translation: math.Vec3{0, 2, 0}
			rotation:    math.quat_from_rotation_x(-f32(stdmath.pi) / 4)
		})
		.insert(scoped(sc))
	s.commands.spawn(light.RectLight{
		color:     color.srgb(0.5, 0.7, 1)
		intensity: 100000
		width:     1.5
		height:    4
		range:     20
	})
		.insert(transform.from_xyz(1, 2, -2).looking_at(math.Vec3{-1, 0, 0}, math.vec3_y))
		.insert(scoped(sc))
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-2, 2.5, 5).looking_at(math.Vec3{}, math.vec3_y))
		.insert(scoped(sc))
}

fn check_light(img &image.Image, v ViewProbe) ! {
	// The floor beside the cube under the red point light, and inside the
	// lime spot light's cone.
	red := v.pixel(img, math.Vec3{1.8, 0, 0.8})
	if int(red[0]) < int(red[1]) + 20 {
		return error('the floor under the point light ${red} is not red')
	}
	lime := v.pixel(img, math.Vec3{-1.8, 0, 0.8})
	if int(lime[1]) < int(lime[0]) + 20 {
		return error('the floor under the spot light ${lime} is not green')
	}
	top := v.pixel(img, math.Vec3{0, 1.5, 0})
	if int(top[0]) < 60 || int(top[0]) < int(top[1]) + 20 {
		return error('the cube top ${top} is not pink')
	}
}

// ---------------------------------------------------------------------------
// Bloom: emissive spheres with Bevy's natural bloom.

struct BloomSetup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s BloomSetup) run() ! {
	sc := Scene.bloom
	s.commands.spawn(camera.Camera3d{})
		.insert(render.Tonemapping.tony_mc_mapface)
		.insert(transform.from_xyz(-2, 2.5, 5).looking_at(math.Vec3{}, math.vec3_y))
		.insert(post_process.Bloom{ enabled: true, threshold: 0 })
		.insert(scoped(sc))
	mut materials := s.materials.get_mut()
	// Volery keeps Bevy's `emissive_exposure_weight` (default 0) in the
	// emissive alpha.
	emissive1 := materials.add(pbr.StandardMaterial{
		emissive: color.LinearRgba{13.99, 5.32, 2.0, 0}
	})
	emissive2 := materials.add(pbr.StandardMaterial{
		emissive: color.LinearRgba{2.0, 13.99, 5.32, 0}
	})
	sphere := s.meshes.get_mut().add(mesh.sphere(shape.Sphere{ radius: 0.5 }, mesh.SphereMeshOptions{}))
	for z in -2 .. 3 {
		material := if stdmath.abs(z % 2) == 0 { emissive1 } else { emissive2 }
		s.commands.spawn(mesh.Mesh3d{sphere})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{material})
			.insert(transform.from_xyz(f32(z) * 2, 0, 0))
			.insert(scoped(sc))
	}
}

fn check_bloom(img &image.Image, v ViewProbe) ! {
	// The spheres' cores saturate towards white (TonyMcMapface); the bloom
	// spills their colour onto the dark background around them.
	core := v.pixel(img, math.Vec3{0, 0, 0.5})
	if luma(core) < 200 {
		return error('the centre sphere ${core} is not glowing')
	}
	corner := luma(img.pixel_rgba8(2, 2))
	orange := v.pixel(img, math.Vec3{0, 0.62, 0})
	if luma(orange) < corner + 10 || int(orange[0]) < int(orange[2]) + 15 {
		return error('no orange bloom above the centre sphere (${orange}, corner ${corner})')
	}
	green := v.pixel(img, math.Vec3{2, 0.62, 0})
	if luma(green) < corner + 10 || int(green[1]) < int(green[0]) + 15 {
		return error('no green bloom above the sphere at x=2 (${green}, corner ${corner})')
	}
}

// ---------------------------------------------------------------------------
// Gltf: a glTF scene lit by an environment map and a shadowed sun. Bevy
// loads the FlightHelmet and Pisa's KTX2 maps, which the repository does
// not have: the materials fixture (three textured quads: normal-mapped,
// checker metal-roughness, emissive blend) stands in, scaled to the
// helmet's size, with a two-tone environment.

const gltf_fixture = 'fixtures/materials/Materials.gltf'

struct GltfSetup {
mut:
	commands     ecs.Commands
	server       ecs.Res[asset.AssetServer]
	environments ecs.ResMut[asset.Assets[environment.EnvironmentMap]]
}

fn (mut s GltfSetup) run() ! {
	sc := Scene.gltf
	env := s.environments.get_mut().add(two_tone_environment())
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(0.7, 0.7, 1.0).looking_at(math.Vec3{0, 0.3, 0}, math.vec3_y))
		.insert(environment.EnvironmentMapLight{
			environment_map: env
			intensity:       250
		})
		.insert(scoped(sc))
	s.commands.spawn(light.DirectionalLight{
		shadow_maps_enabled: true
	})
		.insert(scoped(sc))
	server := s.server.get()
	// The parent loads the labels (a label-only request does not).
	server.load[gltf_scene.GltfSceneAsset](gltf_fixture)
	s.commands.spawn(world_serialization.WorldAssetRoot{server.load[world_serialization.WorldAsset]('${gltf_fixture}#Scene0')})
		.insert(transform.from_xyz(0, 0.3, 0).with_scale(math.Vec3{0.25, 0.25, 0.25}))
		.insert(scoped(sc))
}

// two_tone_environment stands in for Bevy's Pisa maps (as in
// `3d/clearcoat`): a blue sky, a brown ground and grey sides.
fn two_tone_environment() environment.EnvironmentMap {
	faces := [math.Vec3{0.25, 0.3, 0.4}, math.Vec3{0.25, 0.3, 0.4}, math.Vec3{0.5, 0.65, 0.9},
		math.Vec3{0.12, 0.09, 0.06}, math.Vec3{0.25, 0.3, 0.4}, math.Vec3{0.3, 0.3, 0.3}]
	mut data := []f32{cap: 4 * 4 * 24}
	for c in faces {
		for _ in 0 .. 16 {
			data << [c.x, c.y, c.z, f32(1)]
		}
	}
	level := environment.CubeLevel{
		size: 4
		data: data
	}
	return environment.EnvironmentMap{
		diffuse:  [level]
		specular: [level]
	}
}

fn check_gltf(img &image.Image, v ViewProbe) ! {
	// The fixture's quads at x = -1.2, 0 and 1.2 (scaled by 0.25 around
	// y = 0.3): the checker's red and white cells, and the orange emissive
	// quad.
	mut red := 0
	mut white := 0
	for dx in -4 .. 5 {
		for dy in -4 .. 5 {
			p := v.pixel(img, math.Vec3{f32(dx) * 0.025, 0.3 + f32(dy) * 0.025, 0})
			if int(p[0]) > int(p[1]) + 60 {
				red++
			} else if luma(p) > 150 {
				white++
			}
		}
	}
	if red < 10 || white < 10 {
		return error('the checker quad shows ${red} red and ${white} white samples')
	}
	orange := v.pixel(img, math.Vec3{0.3, 0.3, 0})
	if int(orange[0]) < 120 || int(orange[0]) < int(orange[2]) + 60 {
		return error('the emissive quad ${orange} is not orange')
	}
}

// ---------------------------------------------------------------------------
// Animation: a skinned glTF paused 0.5 s into a clip. Bevy pauses
// Fox.glb's run cycle, which the repository does not have: the skinned
// strip fixture's `Wave` clip (`Upper` rotating over the `Root` joint)
// stands in, the camera scaled down from the fox's size.

const animation_fixture = 'fixtures/animation/skinned_strip.gltf'

// AnimationToPause is Bevy's `Animation` resource, kept on the root.
struct AnimationToPause {
	graph asset.Handle[animation.AnimationGraph]
	index animation.AnimationNodeIndex
}

struct AnimationSetup {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
	graphs   ecs.ResMut[asset.Assets[animation.AnimationGraph]]
}

fn (mut s AnimationSetup) run() ! {
	sc := Scene.animation
	server := s.server.get()
	server.load[gltf_scene.GltfSceneAsset](animation_fixture)
	graph, index := animation.animation_graph_from_clip(server.load[animation.AnimationClip]('${animation_fixture}#Animation0'))
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(2, 2, 3).looking_at(math.Vec3{0, 0.8, 0}, math.vec3_y))
		.insert(scoped(sc))
	s.commands.spawn(light.DirectionalLight{
		shadow_maps_enabled: true
	})
		.insert(transform.from_rotation(math.quat_from_euler(.zyx, 0, 1, -f32(stdmath.pi) / 4)))
		.insert(scoped(sc))
	s.commands.spawn(world_serialization.WorldAssetRoot{server.load[world_serialization.WorldAsset]('${animation_fixture}#Scene0')})
		.insert(AnimationToPause{s.graphs.get_mut().add(graph), index})
		.insert(scoped(sc))
		.observe(ecs.observer(PauseAnimationFrame{}))
}

// PauseAnimationFrame is Bevy's `pause_animation_frame` observer: once the
// scene is spawned, every player below it plays the clip, seeks to 0.5 s
// and pauses.
struct PauseAnimationFrame {
mut:
	ready ecs.On[world_serialization.WorldInstanceReady]
	world ecs.WorldAccess
}

fn (mut o PauseAnimationFrame) run() ! {
	root := o.ready.event().entity
	mut w := o.world.get_mut()
	to_pause := *(w.get[AnimationToPause](root) or { return })
	player_id := w.register_component[animation.AnimationPlayer]()
	for child in w.descendants(root) {
		pp := w.get_mut_by_id(child, player_id) or { continue }
		mut player := unsafe { &animation.AnimationPlayer(pp) }
		mut transitions := animation.AnimationTransitions{}
		transitions.play(mut player, to_pause.index, time.Duration(0)).seek_to(0.5).pause()
		w.insert(child, animation.AnimationGraphHandle{to_pause.graph})!
		w.insert(child, transitions)!
	}
}

fn check_animation(img &image.Image, v ViewProbe) ! {
	// The strip stands on the origin, and the camera looks at a point
	// above it, so its rest pose projects to a vertical band. Paused
	// mid-wave, its top leans away: compare the centres of its top and
	// bottom rows.
	_ = v
	mut rows := []f64{}
	mut first := -1
	for y in 0 .. int(img.height) {
		mut sum := 0
		mut n := 0
		for x in 0 .. int(img.width) {
			p := img.pixel_rgba8(u32(x), u32(y))
			if int(p[0]) > int(p[2]) + 60 {
				sum += x
				n++
			}
		}
		if n > 0 {
			if first < 0 {
				first = y
			}
			rows << f64(sum) / n
		}
	}
	if rows.len < int(img.height) / 4 {
		return error('the skinned strip is not drawn (${rows.len} rows)')
	}
	band := rows.len / 20
	mut top := 0.0
	mut bottom := 0.0
	for k in 0 .. band {
		top += rows[k]
		bottom += rows[rows.len - 1 - k]
	}
	lean := stdmath.abs(top - bottom) / band
	if lean < f64(img.width) / 40 {
		return error('the strip is not bent (its top leans ${lean:.1f} px)')
	}
}

// ---------------------------------------------------------------------------
// Gizmos: a cube, a sphere, a text gizmo and 3d grids with every
// combination of outer edges.

struct GizmosSetup {
mut:
	commands ecs.Commands
}

fn (mut s GizmosSetup) run() ! {
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-1, 2.5, 6.5).looking_at(math.Vec3{}, math.vec3_y))
		.insert(scoped(.gizmos))
}

struct DrawGizmos {
mut:
	gizmos gizmos.Gizmos
}

fn (mut s DrawGizmos) run() ! {
	s.gizmos.cube(transform.from_translation(math.Vec3{-1.75, 0, 0}).with_scale(math.Vec3{1.25, 1.25, 1.25})
		.compute_affine().to_affine3(), color.Color(css.red))
	s.gizmos.sphere(math.Vec3{-3.5, 0, 0}, shape.Sphere{ radius: 0.75 }, color.Color(css.green),
		segments: 30_000 / 3
	)
	s.gizmos.text(math.Vec3{0, 1.5, 0}, 'text gizmo', 0.3, math.Vec2{}, color.color_white)
	// 3d grids with all variations of outer edges on or off
	for i in 0 .. 8 {
		x := 1.5 * f32(i % 4)
		y := 0.5 - f32(i / 4)
		s.gizmos.grid_3d(math.Vec3{x, y, 0}, math.UVec3{5, 4, 3}, math.Vec3{0.175, 0.175, 0.175},
			color.color_white,
			outer_edges_x: i & 1 > 0
			outer_edges_y: i & 2 > 0
			outer_edges_z: i & 4 > 0
		)
	}
}

fn check_gizmos(img &image.Image, v ViewProbe) ! {
	// The cube's front top edge is red, the sphere's equator green, and
	// the text and grids are white lines over the clear colour.
	clear := v.pixel(img, math.Vec3{0, 2.5, -3})
	mut red := 0
	mut green := 0
	mut white := 0
	for y in 0 .. int(img.height) {
		for x in 0 .. int(img.width) {
			p := img.pixel_rgba8(u32(x), u32(y))
			if int(p[0]) > 150 && int(p[1]) < 80 && int(p[2]) < 80 {
				red++
			} else if int(p[1]) > 100 && int(p[0]) < 60 && int(p[2]) < 60 {
				green++
			} else if luma(p) > 120 && int(p[0]) - int(p[2]) < 20 && int(p[2]) - int(p[0]) < 20 {
				white++
			}
		}
	}
	if red < 500 || green < 500 || white < 5000 {
		return error('red ${red}, green ${green}, white ${white} gizmo pixels (clear ${clear})')
	}
	// The text's strokes sit above the grids, around (0, 1.5, 0).
	mut text := 0
	centre := v.clip_from_world.project_point3(math.Vec3{0, 1.5, 0})
	cx := int((centre.x * 0.5 + 0.5) * f32(img.width))
	cy := int((0.5 - centre.y * 0.5) * f32(img.height))
	for y in cy - int(img.height) / 40 .. cy + int(img.height) / 40 {
		for x in cx - int(img.width) / 12 .. cx + int(img.width) / 12 {
			if luma(img.pixel_rgba8(u32(x), u32(y))) > 120 {
				text++
			}
		}
	}
	if text < 200 {
		return error('no text gizmo strokes around its anchor (${text} white pixels)')
	}
}

// ---------------------------------------------------------------------------
// GltfCoordinateConversion: a glTF loaded with Bevy's coordinate
// conversion (its `.meta` file sets `convert_coordinates`), lit by a blue,
// a red and a green light along +Z, +X and -Y, with black bounding boxes
// and the world axes. Bevy loads models/Faces/faces.glb, which the
// repository does not have: the faces fixture stands in, a white cube
// with a magenta nose on glTF's +Z and a yellow fin on +X; converted, both
// face the camera on the -X, -Z side.

const conversion_fixture = 'fixtures/faces/faces.gltf'

struct ConversionSetup {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
}

fn (mut s ConversionSetup) run() ! {
	sc := Scene.gltf_coordinate_conversion
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-4, 4, -5).looking_at(math.Vec3{}, math.vec3_y))
		.insert(scoped(sc))
	lights := [
		LightTo{color.srgb(0, 0, 1), math.vec3_z, math.vec3_y},
		LightTo{color.srgb(1, 0, 0), math.vec3_x, math.vec3_y},
		LightTo{color.srgb(0, 1, 0), math.vec3_neg_y, math.vec3_x},
	]
	for l in lights {
		s.commands.spawn(light.DirectionalLight{
			color: l.tint
		})
			.insert(transform.Transform{}.looking_to(l.dir, l.up))
			.insert(scoped(sc))
	}
	server := s.server.get()
	server.load[gltf_scene.GltfSceneAsset](conversion_fixture)
	s.commands.spawn(world_serialization.WorldAssetRoot{server.load[world_serialization.WorldAsset]('${conversion_fixture}#Scene0')})
		.insert(scoped(sc))
		.observe(ecs.observer(ShowAabbs{}))
}

struct LightTo {
	tint color.Color
	dir  math.Vec3
	up   math.Vec3
}

// ShowAabbs is Bevy's `show_aabbs` observer: black bounding boxes on
// every mesh of the spawned scene.
struct ShowAabbs {
mut:
	ready ecs.On[world_serialization.WorldInstanceReady]
	world ecs.WorldAccess
}

fn (mut o ShowAabbs) run() ! {
	root := o.ready.event().entity
	mut w := o.world.get_mut()
	mesh_id := w.register_component[mesh.Mesh3d]()
	for child in w.descendants(root) {
		if _ := w.get_by_id(child, mesh_id) {
			w.insert(child, gizmos.ShowAabbGizmo{ color: color.color_black })!
		}
	}
}

// DrawAxes is the scene's `draw_gizmos`: the world axes.
struct DrawAxes {
mut:
	gizmos gizmos.Gizmos
}

fn (mut s DrawAxes) run() ! {
	s.gizmos.axes(math.Vec3{}, 1)
}

fn check_conversion(img &image.Image, v ViewProbe) ! {
	// Converted, the nose (glTF +Z) points to -Z and the fin (glTF +X) to
	// -X, towards the camera; unconverted, the body would hide them.
	nose := v.pixel(img, math.Vec3{0, 0.1, -1})
	if int(nose[0]) < 150 || int(nose[2]) < 150 || int(nose[1]) > 110 {
		return error('the magenta nose is not at -Z (${nose})')
	}
	fin := v.pixel(img, math.Vec3{-0.8, 0, 0})
	if int(fin[0]) < 150 || int(fin[1]) < 150 || int(fin[2]) > 110 {
		return error('the yellow fin is not at -X (${fin})')
	}
	// The body's faces towards the camera: -Z lit blue, -X red, +Y green.
	front := v.pixel(img, math.Vec3{-0.4, 0.35, -0.5})
	if int(front[2]) < int(front[0]) + 30 || int(front[2]) < int(front[1]) + 30 {
		return error('the body -Z face ${front} is not blue')
	}
	side := v.pixel(img, math.Vec3{-0.5, 0.35, 0.35})
	if int(side[0]) < int(side[1]) + 30 || int(side[0]) < int(side[2]) + 30 {
		return error('the body -X face ${side} is not red')
	}
	top := v.pixel(img, math.Vec3{0.3, 0.5, 0.3})
	if int(top[1]) < int(top[0]) + 30 || int(top[1]) < int(top[2]) + 30 {
		return error('the body top ${top} is not green')
	}
	// Black bounding boxes around the meshes.
	mut black := 0
	for y in 0 .. int(img.height) {
		for x in 0 .. int(img.width) {
			p := img.pixel_rgba8(u32(x), u32(y))
			if p[0] < 12 && p[1] < 12 && p[2] < 12 {
				black++
			}
		}
	}
	if black < 150 {
		return error('no black bounding boxes (${black} black pixels)')
	}
}

// ---------------------------------------------------------------------------
// White furnaces (Phase 7's check of Bevy's two white-furnace scenes).

struct FurnaceSetup {
mut:
	world ecs.WorldAccess
}

fn (mut s FurnaceSetup) run() ! {
	sc := Scene.white_furnaces
	mut w := s.world.get_mut()
	// Light comes from the environment map only (Bevy's furnace scenes
	// leave the ambient light off for the scenes after them too).
	w.insert_resource(light.GlobalAmbientLight{ brightness: 0 })
	mut maps := asset.Assets[environment.EnvironmentMap]{
		store: w.resource[asset.Assets[environment.EnvironmentMap]]().store
	}
	mut meshes := asset.Assets[mesh.Mesh]{
		store: w.resource[asset.Assets[mesh.Mesh]]().store
	}
	mut materials := asset.Assets[pbr.StandardMaterial]{
		store: w.resource[asset.Assets[pbr.StandardMaterial]]().store
	}
	sphere := meshes.add(mesh.sphere(shape.Sphere{ radius: 0.4 }, sectors: 32, stacks: 18))
	for row in 0 .. 5 {
		for column in 0 .. 11 {
			e := w.spawn(mesh.Mesh3d{ handle: sphere })
			w.insert(e, transform.from_xyz(f32(column) - 5, 2 - f32(row), 0))!
			w.insert(e, pbr.MeshMaterial3d[pbr.StandardMaterial]{
				handle: materials.add(pbr.StandardMaterial{
					base_color:           color.linear_rgb(1, 1, 1)
					metallic:             f32(column) / 10
					perceptual_roughness: f32(row) / 4
				})
			})!
			w.insert(e, scoped(sc))!
		}
	}
	// A clear-only / skybox-only frame must not satisfy the numerical check.
	e := w.spawn(mesh.Mesh3d{ handle: meshes.add(mesh.sphere(shape.Sphere{ radius: 0.18 })) })
	w.insert(e, transform.from_xyz(0, -2.75, 0))!
	w.insert(e, pbr.MeshMaterial3d[pbr.StandardMaterial]{
		handle: materials.add(pbr.StandardMaterial{
			base_color: color.linear_rgb(0, 0, 0)
			unlit:      true
		})
	})!
	w.insert(e, scoped(sc))!
	for index in 0 .. 2 {
		environment_map := maps.add(furnace.environment_map(index == 1))
		cam := w.spawn(camera.Camera3d{})
		w.insert(cam, camera.Camera{
			order:    index
			viewport: furnace_viewport(index, window_width)
		})!
		w.insert(cam, transform.from_xyz(0, 0, 100))!
		w.insert(cam, camera.Projection.from_orthographic(camera.OrthographicProjection{
			near:         0.1
			far:          200
			scaling_mode: camera.ScalingMode{
				kind: .fixed_vertical
				a:    6
			}
		}))!
		w.insert(cam, camera.Exposure{})!
		w.insert(cam, render.Hdr{})!
		w.insert(cam, render.Tonemapping.none)!
		w.insert(cam, render.DebandDither.disabled)!
		w.insert(cam, render.Msaa.off)!
		w.insert(cam, environment.EnvironmentMapLight{ environment_map: environment_map })!
		w.insert(cam, environment.Skybox{ image: environment_map })!
		w.insert(cam, scoped(sc))!
	}
}

// furnace_band is the furnaces' 704x192 band, centred in the window, in
// physical pixels for a window `physical_width` wide: x, y, width, height.
fn furnace_band(physical_width u32) [4]u32 {
	scale := f32(physical_width) / window_width
	w := u32(stdmath.round(furnace_width * scale))
	h := u32(stdmath.round(furnace_height * scale))
	x := u32(stdmath.round((window_width - furnace_width) / 2 * scale))
	y := u32(stdmath.round((window_height - furnace_height) / 2 * scale))
	return [x, y, w, h]!
}

fn furnace_viewport(index int, physical_width u32) camera.Viewport {
	band := furnace_band(physical_width)
	return camera.Viewport{
		physical_position: math.UVec2{band[0] + u32(index) * band[2] / 2, band[1]}
		physical_size:     math.UVec2{band[2] / 2, band[3]}
	}
}

// FurnaceViews places the furnace viewports in backing pixels.
struct FurnaceViews {
mut:
	world ecs.WorldAccess
}

fn (mut s FurnaceViews) run() ! {
	mut w := s.world.get_mut()
	win_id := w.register_component[window.PrimaryWindow]()
	sky_id := w.register_component[environment.Skybox]()
	for entity in w.entities_with_id(win_id) {
		win := w.get[window.Window](entity) or { continue }
		for cam_entity in w.entities_with_id(sky_id) {
			mut cam := *(w.get[camera.Camera](cam_entity) or { continue })
			want := furnace_viewport(cam.order, win.physical_width())
			if vp := cam.viewport {
				if vp.physical_position == want.physical_position
					&& vp.physical_size == want.physical_size {
					continue
				}
			}
			cam.viewport = want
			w.insert(cam_entity, cam)!
		}
	}
}

fn check_furnace_views(ctx &render.RenderContext) ! {
	if ctx.views.len != 2 {
		return error('two canonical extracted views required, got ${ctx.views.len}')
	}
	for view in ctx.views {
		if !(view.format.hdr && view.tonemapping == .none && !view.deband) {
			return error('a furnace view is not HDR, untonemapped and undithered')
		}
		if view.exposure != camera.Exposure{}.exposure() {
			return error('a furnace view has a non-default exposure')
		}
		material_state := pbr.mesh_material_state()
		phase := render.render_phases().binned_phase(material_state.opaque_id)
			.get(render.ViewKey(view.entity.to_bits())) or { return error('furnace opaque phase absent') }
		if phase.entity_count() != 56 {
			return error('55 spheres plus raster sentinel required, got ${phase.entity_count()}')
		}
	}
}

// crop copies a region of an RGBA8 image.
fn crop(src &image.Image, x u32, y u32, w u32, h u32) !image.Image {
	mut data := []u8{cap: int(w * h * 4)}
	for row in y .. y + h {
		start := int((row * src.width + x) * 4)
		data << src.data[start..start + int(w * 4)]
	}
	return image.Image{
		...*src
		width:  w
		height: h
		data:   data
	}
}

fn check_furnaces(img &image.Image) ! {
	band := furnace_band(img.width)
	captured := crop(img, band[0], band[1], band[2], band[3])!
	if captured.width * 6 != captured.height * 22 {
		return error('expected a 22:6 band, got ${captured.width}x${captured.height}')
	}
	unit := captured.height / 6
	half := captured.width / 2
	exposure := camera.Exposure{}
	mut failures := []string{}
	for index in 0 .. 2 {
		name := if index == 0 { 'solid' } else { 'authored-mips' }
		pixel := captured.pixel_rgba8(u32(index) * half + half / 2, unit * 23 / 4)
		if pixel[0] > 2 || pixel[1] > 2 || pixel[2] > 2 || pixel[3] != 255 {
			failures << '${name}: black raster sentinel missing: ${pixel}'
		}
		furnace.accept(furnace.mean_radiance(&captured, u32(index) * half, 0, 4, exposure)!,
			exposure) or { failures << '${name} sky: ${err}' }
		for row in 0 .. 5 {
			for column in 0 .. 11 {
				mean := furnace.mean_radiance(&captured, u32(index) * half + u32(column) * unit +
					unit * 3 / 8, u32(row) * unit + unit * 7 / 8, unit / 4, exposure)!
				furnace.accept(mean, exposure) or {
					failures << '${name} metal=${f32(column) / 10} rough=${f32(row) / 4}: ${err}'
				}
			}
		}
	}
	if failures.len > 0 {
		return error(failures.join('\n'))
	}
}

// ---------------------------------------------------------------------------
// RenderLayers: four viewports, each camera on its own layers.

struct RenderLayersSetup {
mut:
	world ecs.WorldAccess
}

fn (mut s RenderLayersSetup) run() ! {
	sc := Scene.render_layers
	mut w := s.world.get_mut()
	mut meshes := asset.Assets[mesh.Mesh]{
		store: w.resource[asset.Assets[mesh.Mesh]]().store
	}
	mut materials := asset.Assets[pbr.StandardMaterial]{
		store: w.resource[asset.Assets[pbr.StandardMaterial]]().store
	}
	// circular base
	base := w.spawn(mesh.Mesh3d{meshes.add(mesh.circle(shape.Circle{ radius: 4 }, mesh.CircleMeshOptions{}))})
	w.insert(base, pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
		base_color: color.color_white
	})})!
	w.insert(base, transform.from_rotation(math.quat_from_rotation_x(-f32(stdmath.pi) / 2)))!
	w.insert(base, camera.RenderLayers.layer(0).with(1).with(2))!
	w.insert(base, scoped(sc))!
	// cubes; the red one has no render layer, to test the default case
	cube := meshes.add(mesh.cuboid(shape.Cuboid{}))
	for i, tint in [color.srgb(1, 0, 0), color.srgb(0, 1, 0), color.srgb(0, 0, 1)] {
		e := w.spawn(mesh.Mesh3d{cube})
		w.insert(e, pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: tint
		})})!
		w.insert(e, transform.from_xyz(-1.5 + 1.5 * f32(i), 0.5, 0))!
		if i > 0 {
			w.insert(e, camera.RenderLayers.layer(i))!
		}
		w.insert(e, scoped(sc))!
	}
	// Light
	l := w.spawn(light.PointLight{
		shadow_maps_enabled: true
	})
	w.insert(l, transform.from_xyz(4, 8, 4))!
	w.insert(l, scoped(sc))!
	mut half := math.UVec2{window_width / 2, window_height / 2}
	win_id := w.register_component[window.PrimaryWindow]()
	for entity in w.entities_with_id(win_id) {
		win := w.get[window.Window](entity) or { continue }
		size := win.physical_size()
		half = math.UVec2{size.x / 2, size.y / 2}
	}
	// Split the screen in 4 different viewports with each of them having a
	// specific render layer.
	for index in 0 .. 4 {
		position := math.UVec2{u32(index % 2) * half.x, u32(index / 2) * half.y}
		cam := w.spawn(camera.Camera3d{})
		w.insert(cam, transform.from_xyz(-2.5, 4.5, 9).looking_at(math.Vec3{}, math.vec3_y))!
		w.insert(cam, camera.Camera{
			// Renders cameras with different priorities to prevent ambiguities
			order:    index
			viewport: camera.Viewport{
				physical_position: position
				physical_size:     half
			}
		})!
		match index {
			1 { w.insert(cam, camera.RenderLayers.layer(1))! }
			2 { w.insert(cam, camera.RenderLayers.layer(2))! }
			3 { w.insert(cam, camera.RenderLayers.layer(0).with(1).with(2))! }
			else {}
		}
		w.insert(cam, scoped(sc))!
	}
}

fn check_render_layers(img &image.Image, views []ViewProbe) ! {
	if views.len != 4 {
		return error('four views required, got ${views.len}')
	}
	// Each quadrant shows the cubes on its camera's layers. The point light
	// is on layer 0, so it lights the views on layer 0 only (Bevy filters
	// clustered lights by the view's layers) and the white furnace scene
	// left the ambient light off: views 1 and 2 show their base black.
	cubes := [math.Vec3{-1.5, 1, 0}, math.Vec3{0, 1, 0}, math.Vec3{1.5, 1, 0}]
	half_w := int(img.width / 2)
	half_h := int(img.height / 2)
	for index in 0 .. 4 {
		v := ViewProbe{
			clip_from_world: views[0].clip_from_world
			viewport:        [(index % 2) * half_w, (index / 2) * half_h, half_w, half_h]!
		}
		lit := index == 0 || index == 3
		floor := luma(v.pixel(img, math.Vec3{0, 0, 3}))
		if lit && floor < 60 {
			return error('viewport ${index}: the base (${floor}) is not lit')
		}
		if !lit && floor > 6 {
			return error('viewport ${index}: the base (${floor}) is lit or missing')
		}
		for i, p in cubes {
			px := v.pixel(img, p)
			coloured := int(px[i]) > int(px[(i + 1) % 3]) + 40
				&& int(px[i]) > int(px[(i + 2) % 3]) + 40
			// A lit view shows exactly its layers' cubes in colour; an unlit
			// one shows none in colour.
			want := lit && (index == 3 || i == 0)
			if coloured != want {
				return error('viewport ${index}: cube ${i} coloured=${coloured}, want ${want} (${px})')
			}
		}
	}
	// The clear colour around the bases: a missing base would show it.
	clear := luma(img.pixel_rgba8(2, 2))
	if clear < 20 {
		return error('the clear colour (${clear}) is black')
	}
}
