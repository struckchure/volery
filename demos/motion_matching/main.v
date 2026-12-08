// motion_matching: a player-steered Mixamo X Bot whose animation is chosen by
// motion matching. Every frame of every clip has a row of features (where the
// feet are, how they move, where the root will be in a third, two thirds and
// one second); several times a second the demo looks for the row nearest to
// what the character is doing and what the player wants, and plays on from
// there. There is no state machine. The method is in `mm/`.
//
//     v run demos/motion_matching                    play
//     MM_AUTOPILOT=1 v run demos/motion_matching     a scripted run: it saves
//                                                    screenshots and prints
//                                                    what it matched
//
// The Mixamo files are not in the repository (README.md says how to get them).
module main

import os
import volery
import volery.pkg.animation
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.environment_render
import volery.pkg.gizmos
import volery.pkg.gizmos_render
import volery.pkg.gltf_scene
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.text
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window
import volery.pkg.world_serialization
import volery.demos.motion_matching.mm

const model_path = 'mixamo/xbot.glb'

// The clips' speeds in metres per second, walking and running: forwards,
// sideways and backwards. Asking for the speed a clip has lets it play
// without the character being pulled along.
// stand_turn is the fastest the wanted facing turns while standing, in
// radians a second.
const stand_turn = f32(3.0)

const forward_speeds = [f32(1.1), 4.4]
const side_speeds = [f32(1.7), 4.0]
const back_speeds = [f32(1.1), 3.15]

// Demo is the demo's state.
struct Demo {
mut:
	scene     asset.Handle[gltf_scene.GltfSceneAsset]
	character ecs.Entity
	camera    ecs.Entity
	hud       ecs.Entity
	// ready: the model is loaded and the database is built.
	ready      bool
	rig        Rig
	db         mm.Database
	matcher    mm.Matcher
	controller mm.Controller
	cfg        mm.MatcherConfig
	// The wanted trajectory and the playing clip's, for the overlay.
	pred_pos  []math.Vec3 = []math.Vec3{len: 3}
	pred_yaw  []f32       = []f32{len: 3}
	match_pos []math.Vec3 = []math.Vec3{len: 3}
	match_yaw []f32       = []f32{len: 3}
	// The orbit camera.
	cam_yaw   f32
	cam_pitch f32 = 0.3
	cam_dist  f32 = 5.0
	grabbed   bool
	// Gamepad sticks, read by ReadGamepad.
	pad_move math.Vec2
	pad_look math.Vec2
	pad_run  bool
	pad_aim  bool
	// overlay and skeleton are the F1 and F2 toggles.
	overlay  bool = true
	skeleton bool
	wanted   f32
	strafe   bool
	time     f32
	pilot    Autopilot
}

fn main() {
	source_assets := os.join_path(os.dir(@FILE), 'assets')
	assets_dir := if os.is_dir(source_assets) { os.real_path(source_assets) } else { 'assets' }
	if !os.is_file(os.join_path(assets_dir, model_path)) {
		eprintln('motion_matching: ${os.join_path(assets_dir, model_path)} is missing.')
		eprintln('The Mixamo X Bot and its clips may not be redistributed, so they are not in the')
		eprintln('repository. demos/motion_matching/README.md lists what to download from mixamo.com')
		eprintln('and how to convert it.')
		exit(1)
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'Volery: motion matching'
				resolution: window.WindowResolution.new(1280, 720)
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{ file_path: assets_dir })
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(animation.AnimationPlugin{})
		.add_plugins(gltf_scene.GltfScenePlugin{})
	a.add_plugins(gizmos_render.GizmoRenderPlugin{})
		.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	mut demo := Demo{}
	demo.pilot.on = os.getenv('MM_AUTOPILOT') != ''
	demo.pilot.script = if os.getenv('MM_AUTOPILOT') == 'turn' { turn_script } else { script }
	demo.cfg = config_from_env()
	a.insert_resource(demo)
	a.add_systems(app.startup, ecs.system(Setup{}))
	a.add_systems(app.update, ecs.system(ReadGamepad{}))
	a.add_systems(app.update, ecs.system(Loop{}))
	a.add_systems(app.update, ecs.system(DrawOverlay{}))
	if a.run().is_error() {
		eprintln('motion_matching exited with an application error')
		exit(1)
	}
}

// env_f32 reads a tunable from the environment, so tuning needs no rebuild.
fn env_f32(name string, fallback f32) f32 {
	v := os.getenv(name)
	return if v == '' { fallback } else { v.f32() }
}

fn config_from_env() mm.MatcherConfig {
	d := mm.MatcherConfig{}
	return mm.MatcherConfig{
		search_interval:      env_f32('MM_SEARCH_INTERVAL', d.search_interval)
		inertialize_halflife: env_f32('MM_INERTIALIZE', d.inertialize_halflife)
		same_clip_frames:     int(env_f32('MM_SAME_CLIP_FRAMES', d.same_clip_frames))
		keep_playing:         env_f32('MM_KEEP_PLAYING', d.keep_playing)
		adjust_pos_halflife:  env_f32('MM_ADJUST_POS', d.adjust_pos_halflife)
		adjust_yaw_halflife:  env_f32('MM_ADJUST_YAW', d.adjust_yaw_halflife)
		adjust_share:         env_f32('MM_ADJUST_SHARE', d.adjust_share)
		max_distance:         env_f32('MM_MAX_DISTANCE', d.max_distance)
		max_angle:            env_f32('MM_MAX_ANGLE', d.max_angle)
	}
}

fn weights_from_env() mm.Weights {
	d := mm.Weights{}
	return mm.Weights{
		foot_pos:   env_f32('MM_W_FOOT_POS', d.foot_pos)
		foot_vel:   env_f32('MM_W_FOOT_VEL', d.foot_vel)
		hip_vel:    env_f32('MM_W_HIP_VEL', d.hip_vel)
		traj_pos:   env_f32('MM_W_TRAJ_POS', d.traj_pos)
		traj_dir:   env_f32('MM_W_TRAJ_DIR', d.traj_dir)
		end_margin: int(env_f32('MM_END_MARGIN', d.end_margin))
	}
}

// Setup spawns the ground, the light, the camera, the character and the
// overlay's text.
struct Setup {
mut:
	world ecs.WorldAccess
}

fn (mut s Setup) run() ! {
	mut w := s.world.get_mut()
	mut d := w.resource_ptr[Demo]()
	w.insert_resource(light.GlobalAmbientLight{
		color:      color.srgb(0.8, 0.88, 1.0)
		brightness: 700
	})
	sun := w.spawn(light.DirectionalLight{
		illuminance:         9000
		shadow_maps_enabled: true
	})
	w.insert(sun, transform.from_xyz(4, 9, 3).looking_at(math.vec3_zero, math.vec3_y))!
	w.insert(sun, light.CascadeShadowConfig{
		num_cascades:            3
		maximum_distance:        40
		first_cascade_far_bound: 8
	})!
	mut meshes := asset.Assets[mesh.Mesh]{
		store: w.resource[asset.Assets[mesh.Mesh]]().store
	}
	mut materials := asset.Assets[pbr.StandardMaterial]{
		store: w.resource[asset.Assets[pbr.StandardMaterial]]().store
	}
	ground := w.spawn(mesh.Mesh3d{meshes.add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{200, 200}
	}, mesh.PlaneMeshOptions{}))})
	w.insert(ground, pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
		base_color:           color.srgb(0.33, 0.35, 0.38)
		perceptual_roughness: 0.95
	})})!
	w.insert(ground, transform.Transform{})!
	d.camera = w.spawn(camera.Camera3d{})
	w.insert(d.camera, transform.from_xyz(0, 2, -5).looking_at(math.vec3(0, 1, 0), math.vec3_y))!
	w.insert(d.camera, camera.Camera{
		clear_color: camera.clear_custom(color.srgb(0.55, 0.66, 0.8))
	})!
	w.insert(d.camera, render.Msaa.sample4)!
	// The character: the scene hangs from an entity the matcher moves.
	server := w.resource[asset.AssetServer]()
	d.scene = server.load[gltf_scene.GltfSceneAsset](model_path)
	d.character = w.spawn(world_serialization.WorldAssetRoot{server.load[world_serialization.WorldAsset]('${model_path}#Scene0')})
	w.insert(d.character, transform.Transform{})!
	mut configs := w.resource_mut[gizmos.GizmoConfigStore]()
	configs.get_mut().set(gizmos.default_group, gizmos.GizmoConfig{
		line_width: 3
	})
	setup_hud(mut w, mut d)!
}

// ReadGamepad copies the first gamepad's sticks into the demo's state.
struct PadItem {
	gamepad &input.Gamepad
}

struct ReadGamepad {
mut:
	gamepads ecs.Query[PadItem]
	demo     ecs.ResMut[Demo]
}

fn (mut s ReadGamepad) run() ! {
	mut d := s.demo.get_mut()
	d.pad_move = math.vec2_zero
	d.pad_look = math.vec2_zero
	d.pad_run = false
	d.pad_aim = false
	for p in s.gamepads.iter() {
		d.pad_move = math.Vec2{dead(p.gamepad.get(input.GamepadAxis.left_stick_x) or { 0 }), dead(p.gamepad.get(input.GamepadAxis.left_stick_y) or {
			0
		})}
		d.pad_look = math.Vec2{dead(p.gamepad.get(input.GamepadAxis.right_stick_x) or { 0 }), dead(p.gamepad.get(input.GamepadAxis.right_stick_y) or {
			0
		})}
		d.pad_run = (p.gamepad.get(input.GamepadButton.right_trigger2) or { 0 }) > 0.5
		d.pad_aim = (p.gamepad.get(input.GamepadButton.left_trigger2) or { 0 }) > 0.5
		break
	}
}

fn dead(x f32) f32 {
	return if x > -0.15 && x < 0.15 { f32(0) } else { x }
}

// Controls are one frame's input: `move` is (right, forward) relative to the
// camera, each in -1..1.
struct Controls {
mut:
	move   math.Vec2
	look   math.Vec2
	run    bool
	strafe bool
}

// Loop runs a frame: input, the simulation, the matcher, the pose, the camera.
struct Loop {
mut:
	world ecs.WorldAccess
}

fn (mut s Loop) run() ! {
	mut w := s.world.get_mut()
	mut d := w.resource_ptr[Demo]()
	if !d.ready {
		d.ready = load_character(mut w, mut d)!
		if !d.ready {
			return
		}
	}
	mut dt := w.resource[vtime.Time[vtime.Empty]]().delta_secs()
	if dt > 0.05 {
		dt = 0.05
	}
	c := if d.pilot.on {
		// A fixed step, so every run of the script matches the same frames.
		dt = 1.0 / 60
		d.pilot.controls(d.time, dt)
	} else {
		d.device_controls(mut w, dt)
	}
	d.time += dt
	d.cam_yaw -= c.look.x
	d.cam_pitch = clamp(d.cam_pitch + c.look.y, -0.2, 1.3)
	// The wanted velocity and facing, relative to the camera.
	forward := mm.yaw_dir(d.cam_yaw)
	right := mm.yaw_dir(d.cam_yaw - f32(3.14159265 / 2))
	mut dir := forward.mul_scalar(c.move.y) + right.mul_scalar(c.move.x)
	amount := if dir.length() > 1 { f32(1) } else { dir.length() }
	dir = dir.normalize_or_zero()
	// When strafing, the speed depends on which way the character moves
	// relative to its facing.
	gait := if c.run { 1 } else { 0 }
	mut speed := forward_speeds[gait]
	if c.strafe && amount > 0.01 {
		along := dir.dot(forward)
		side := 1 - along * along
		speed = side * side_speeds[gait] + (1 - side) * if along > 0 {
			forward_speeds[gait]
		} else {
			back_speeds[gait]
		}
	}
	d.wanted = amount * speed
	d.strafe = c.strafe
	mut facing := if c.strafe {
		d.cam_yaw
	} else if amount > 0.01 {
		mm.dir_yaw(dir)
	} else {
		d.controller.desired_yaw
	}
	if amount < 0.01 {
		// Standing, the wanted facing turns no faster than the turns on the
		// spot in the clips, so the character can follow it with its feet.
		step := mm.wrap_angle(facing - d.controller.desired_yaw)
		facing = d.controller.desired_yaw + clamp(step, -stand_turn * dt, stand_turn * dt)
	}
	d.controller.update(dir.mul_scalar(d.wanted), facing, dt)
	if amount < 0.01 {
		// At rest the simulation settles on the character, which will not be
		// dragged to it while its feet stand.
		d.controller.pos += (d.matcher.root_pos - d.controller.pos).mul_scalar(mm.damp(0.4,
			dt))
	}
	d.controller.predict(mut d.pred_pos, mut d.pred_yaw)
	d.matcher.update(d.db, d.cfg, dt, d.pred_pos, d.pred_yaw, d.controller.pos, d.controller.yaw,
		d.controller.changed)
	d.matcher.matched_trajectory(d.db, mut d.match_pos, mut d.match_yaw)
	d.rig.apply(mut w, d.character, d.matcher)
	// The camera orbits the character.
	target := d.matcher.root_pos + math.vec3(0, 1.1, 0)
	back := forward.mul_scalar(-d.cam_dist * cosf(d.cam_pitch)) +
		math.vec3(0, d.cam_dist * sinf(d.cam_pitch), 0)
	if mut t := w.get_mut[transform.Transform](d.camera) {
		t.get_mut().translation = target + back
		t.get_mut().look_at(target, math.vec3_y)
	}
	update_hud(mut w, d)
	if d.pilot.on {
		d.pilot.record(mut w, d, dt)
	}
}

// device_controls reads the keyboard, the mouse and the gamepad.
fn (mut d Demo) device_controls(mut w ecs.World, dt f32) Controls {
	keys := w.resource[input.ButtonInput[input.KeyCode]]()
	buttons := w.resource[input.ButtonInput[input.MouseButton]]()
	motion := w.resource[input.AccumulatedMouseMotion]()
	if !d.grabbed && buttons.just_pressed(.left) {
		d.set_grab(mut w, true)
	} else if d.grabbed && keys.just_pressed(.escape) {
		d.set_grab(mut w, false)
	}
	if keys.just_pressed(.f1) {
		d.overlay = !d.overlay
	}
	if keys.just_pressed(.f2) {
		d.skeleton = !d.skeleton
	}
	mut c := Controls{
		move:   math.Vec2{axis(keys.pressed(.key_d), keys.pressed(.key_a)), axis(keys.pressed(.key_w),
			keys.pressed(.key_s))}
		run:    keys.pressed(.shift_left) || d.pad_run
		strafe: buttons.pressed(.right) || keys.pressed(.control_left) || d.pad_aim
	}
	c.move += math.Vec2{d.pad_move.x, d.pad_move.y}
	// Q and E turn the camera without the mouse, in radians a second.
	c.look = math.Vec2{axis(keys.pressed(.key_e), keys.pressed(.key_q)) * 1.8 + d.pad_look.x * 2.4, -d.pad_look.y * 1.8}.mul_scalar(dt)
	if d.grabbed {
		c.look += math.Vec2{motion.delta.x * 0.004, motion.delta.y * 0.003}
	}
	return c
}

fn (mut d Demo) set_grab(mut w ecs.World, grab bool) {
	for item in w.entities_with[window.PrimaryWindow]() {
		w.insert(item.entity, window.CursorOptions{
			visible:   !grab
			grab_mode: if grab { window.CursorGrabMode.locked } else { window.CursorGrabMode.@none }
		}) or {}
	}
	d.grabbed = grab
}

fn axis(positive bool, negative bool) f32 {
	return if positive == negative {
		f32(0)
	} else if positive {
		f32(1)
	} else {
		f32(-1)
	}
}

fn clamp(x f32, lo f32, hi f32) f32 {
	return if x < lo {
		lo
	} else if x > hi {
		hi
	} else {
		x
	}
}
