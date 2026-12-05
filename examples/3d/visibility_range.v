// visibility_range (Bevy's `examples/3d/visibility_range.rs`): visibility
// ranges, also known as HLODs. A high-poly model is shown near the camera, a
// low-poly one farther away, with a dithered crossfade between them, and both
// vanish past 9 units. Keys as in Bevy: 1 switches by distance, 2 shows only
// the high-poly model, 3 only the low-poly one; W/S or the mouse wheel zoom,
// A/D pan; Space toggles the depth and normal prepass (the menu is on
// stdout).
//
// Bounded run: it captures the models at 2, 3.5 (crossfade), 6 and 10 units,
// the high-poly model alone at 6 units and with the prepass at 2 units, and
// checks which model each capture shows. Simplified from Bevy: generated
// spheres (64 x 32 and 8 x 4 faces) instead of the FlightHelmet glTF models,
// coloured by level (orange high, blue low) so the check can tell them apart;
// no environment map or on-screen text.
import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.environment_render
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

const capture_dir = 'build/visibility_range'

// Where the camera is focused (the models' origin).
const camera_focal_point = math.Vec3{0, 0.3, 0}
// Speed in units per frame.
const camera_keyboard_zoom_speed = f32(0.05)
// Speed in radians per frame.
const camera_keyboard_pan_speed = f32(0.01)
// Speed in units per wheel step.
const camera_mouse_movement_speed = f32(0.25)
// The minimum distance that the camera is allowed to be from the model.
const min_zoom_distance = f32(0.5)

// The visibility ranges for the high-poly and low-poly models when both are
// shown.
const normal_visibility_range_high_poly = camera.VisibilityRange{
	start_margin: camera.DistanceRange{0, 0}
	end_margin:   camera.DistanceRange{3, 4}
}
const normal_visibility_range_low_poly = camera.VisibilityRange{
	start_margin: camera.DistanceRange{3, 4}
	end_margin:   camera.DistanceRange{8, 9}
}
// A range that always shows a model (until the camera is so far away that
// it is culled entirely).
const single_model_visibility_range = camera.VisibilityRange{
	start_margin: camera.DistanceRange{0, 0}
	end_margin:   camera.DistanceRange{8, 9}
}
// A range that hides a model completely.
const invisible_visibility_range = camera.VisibilityRange{}

const shots = ['near', 'crossfade', 'far', 'culled', 'high_only', 'prepass']

// MainModel identifies the two levels (Bevy's `MainModel`).
enum MainModel {
	high_poly
	low_poly
}

// Mode is which models show (Bevy's `AppStatus::show_one_model_only`, an
// `Option<MainModel>`; the pinned V drops the `ResMut` methods of a resource
// holding an option of a local enum, so it is an enum here).
enum Mode {
	by_distance
	high_poly_only
	low_poly_only
}

// AppStatus is the current mode (Bevy's `AppStatus`).
struct AppStatus {
mut:
	mode    Mode
	prepass bool
	camera  ecs.Entity
	high    ecs.Entity
	low     ecs.Entity
	// position is the camera's position (Bevy moves the camera's
	// `Transform`; here the systems own it).
	position math.Vec3
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in shots {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'visibility_range'
				resolution: window.WindowResolution.new(640, 480)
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
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(AppStatus{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Controls{}))
		.add_systems(app.update, ecs.system(Script{}))
	if a.run().is_error() {
		eprintln('visibility_range exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('visibility_range: ${err}')
		exit(1)
	}
	println('VISIBILITY_RANGE_PASS: the levels switch and crossfade by distance and vanish past the range')
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// camera_at is the camera position `distance` units from the models along
// Bevy's starting direction.
fn camera_at(distance f32) math.Vec3 {
	return camera_focal_point + math.Vec3{0.7, 0.4, 1.0}.normalize().mul_scalar(distance)
}

fn print_menu(s &AppStatus) {
	selected := int(s.mode)
	marks := [0, 1, 2].map(if it == selected { '>' } else { ' ' })
	println('${marks[0]} (1) Switch from high-poly to low-poly based on camera distance')
	println('${marks[1]} (2) Show only the high-poly model')
	println('${marks[2]} (3) Show only the low-poly model')
	println('Press 1, 2, or 3 to switch which model is shown')
	println('Press WASD or use the mouse wheel to move the camera')
	println('Press Space to ${if s.prepass { 'disable' } else { 'enable' }} the prepass')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	status    ecs.ResMut[AppStatus]
}

fn (mut s Setup) run() ! {
	// A plane.
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{25, 25}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.1, 0.2, 0.1)
		})})
	// The two HLODs.
	sphere := shape.Sphere{
		radius: 0.3
	}
	high := s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.sphere(sphere, mesh.SphereMeshOptions{
		sectors: 64
		stacks:  32
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color:           color.srgb(0.9, 0.45, 0.1)
			perceptual_roughness: 0.6
		})})
		.insert(transform.from_xyz(camera_focal_point.x, camera_focal_point.y, camera_focal_point.z))
		.insert(normal_visibility_range_high_poly)
	low := s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.sphere(sphere, mesh.SphereMeshOptions{
		sectors: 8
		stacks:  4
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color:           color.srgb(0.1, 0.3, 0.9)
			perceptual_roughness: 0.6
		})})
		.insert(transform.from_xyz(camera_focal_point.x, camera_focal_point.y, camera_focal_point.z))
		.insert(normal_visibility_range_low_poly)
	// A light.
	s.commands.spawn(light.DirectionalLight{
		illuminance:         20_000 // Bevy's light_consts::lux::FULL_DAYLIGHT
		shadow_maps_enabled: true
	})
		.insert(transform.from_rotation(math.quat_from_euler(.zyx, 0, f32(stdmath.pi) * -0.15,
			f32(stdmath.pi) * -0.15)))
		.insert(light.CascadeShadowConfig{
			maximum_distance:        30
			first_cascade_far_bound: 0.9
		})
	// A camera.
	position := math.Vec3{0.7, 0.7, 1.0}
	cam := s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(position.x, position.y, position.z).looking_at(camera_focal_point,
			math.vec3_y))
	mut st := s.status.get_mut()
	st.camera = cam.id()
	st.high = high.id()
	st.low = low.id()
	st.position = position
	print_menu(st)
}

// Controls processes the movement controls and toggles the modes and the
// prepass on request (Bevy's `move_camera`, `update_mode` and
// `toggle_prepass`).
struct Controls {
mut:
	keys     ecs.Res[input.ButtonInput[input.KeyCode]]
	commands ecs.Commands
	wheel    ecs.MessageReader[input.MouseWheel]
	status   ecs.ResMut[AppStatus]
}

fn (mut s Controls) run() ! {
	k := s.keys.get()
	mut st := s.status.get_mut()
	mut changed := true
	if k.just_pressed(.space) {
		set_prepass(mut s.commands, mut st, !st.prepass)
		print_menu(st)
	}
	if k.just_pressed(.digit1) || k.just_pressed(.numpad1) {
		set_mode(mut s.commands, mut st, .by_distance)
	} else if k.just_pressed(.digit2) || k.just_pressed(.numpad2) {
		set_mode(mut s.commands, mut st, .high_poly_only)
	} else if k.just_pressed(.digit3) || k.just_pressed(.numpad3) {
		set_mode(mut s.commands, mut st, .low_poly_only)
	} else {
		changed = false
	}
	if changed {
		print_menu(st)
	}
	mut zoom_delta := f32(0)
	mut theta_delta := f32(0)
	// Zoom in and out with the keyboard.
	if k.pressed(.key_w) || k.pressed(.arrow_up) {
		zoom_delta -= camera_keyboard_zoom_speed
	} else if k.pressed(.key_s) || k.pressed(.arrow_down) {
		zoom_delta += camera_keyboard_zoom_speed
	}
	// Pan left and right with the keyboard.
	if k.pressed(.key_a) || k.pressed(.arrow_left) {
		theta_delta -= camera_keyboard_pan_speed
	} else if k.pressed(.key_d) || k.pressed(.arrow_right) {
		theta_delta += camera_keyboard_pan_speed
	}
	// Zoom in and out with the mouse wheel.
	for wheel in s.wheel.read() {
		zoom_delta -= wheel.y * camera_mouse_movement_speed
	}
	if zoom_delta == 0 && theta_delta == 0 {
		return
	}
	p := st.position
	direction := p.normalize_or_zero()
	magnitude := p.length()
	new_direction := math.mat3_from_rotation_y(theta_delta).mul_vec3(direction)
	new_magnitude := f32(stdmath.max(magnitude + zoom_delta, min_zoom_distance))
	st.position = new_direction.mul_scalar(new_magnitude)
	s.commands.entity(st.camera).insert(transform.from_xyz(st.position.x, st.position.y,
		st.position.z).looking_at(camera_focal_point, math.vec3_y))
}

fn set_prepass(mut commands ecs.Commands, mut st AppStatus, on bool) {
	st.prepass = on
	if on {
		commands.entity(st.camera).insert(environment.DepthPrepass{}).insert(environment.NormalPrepass{})
	} else {
		commands.entity(st.camera).remove[environment.DepthPrepass]().remove[environment.NormalPrepass]()
	}
}

// set_mode updates the models' visibility ranges for a mode.
fn set_mode(mut commands ecs.Commands, mut st AppStatus, mode Mode) {
	st.mode = mode
	for model in [MainModel.high_poly, .low_poly] {
		r := match mode {
			.by_distance {
				if model == .high_poly {
					normal_visibility_range_high_poly
				} else {
					normal_visibility_range_low_poly
				}
			}
			.high_poly_only {
				if model == .high_poly {
					single_model_visibility_range
				} else {
					invisible_visibility_range
				}
			}
			.low_poly_only {
				if model == .low_poly {
					single_model_visibility_range
				} else {
					invisible_visibility_range
				}
			}
		}
		e := if model == .high_poly { st.high } else { st.low }
		commands.entity(e).insert(r)
	}
}

// Script drives the bounded run: camera distances, modes and captures.
struct Script {
mut:
	frames   ecs.Res[app.FrameCount]
	commands ecs.Commands
	status   ecs.ResMut[AppStatus]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Script) run() ! {
	if sdl.interactive() {
		return
	}
	frame := s.frames.get().count
	mut st := s.status.get_mut()
	distance := match frame {
		5, 55 { f32(2) }
		15 { f32(3.5) }
		25, 45 { f32(6) }
		35 { f32(10) }
		else { f32(0) }
	}
	if distance > 0 {
		st.position = camera_at(distance)
		s.commands.entity(st.camera).insert(transform.from_xyz(st.position.x, st.position.y,
			st.position.z).looking_at(camera_focal_point, math.vec3_y))
	}
	if frame == 45 {
		set_mode(mut s.commands, mut st, .high_poly_only)
	}
	if frame == 55 {
		set_mode(mut s.commands, mut st, .by_distance)
		set_prepass(mut s.commands, mut st, true)
	}
	if frame >= 12 && (frame - 12) % 10 == 0 && (frame - 12) / 10 < u32(shots.len) {
		s.commands.spawn(render.Screenshot{ path: capture_path(shots[(frame - 12) / 10]) })
	}
	if frame == 12 + 10 * u32(shots.len) {
		s.exit.write(app.AppExit.success())
	}
}

// Level counts the pixels of each model in a capture.
struct Level {
	high int // orange
	low  int // blue
}

fn count_levels(name string) !Level {
	img := image.decode(os.read_bytes(capture_path(name))!, .png, false)!
	mut high, mut low := 0, 0
	for y in 0 .. int(img.height) {
		for x in 0 .. int(img.width) {
			p := img.pixel_rgba8(u32(x), u32(y))
			r, g, b := int(p[0]), int(p[1]), int(p[2])
			if r > 40 && r > 2 * b && r > g {
				high++
			} else if b > 40 && b > 2 * r && b > g {
				low++
			}
		}
	}
	return Level{high, low}
}

fn check() ! {
	mut levels := map[string]Level{}
	for name in shots {
		levels[name] = count_levels(name)!
	}
	println('pixels (high, low): ${shots.map('${it} ${levels[it].high}/${levels[it].low}').join(', ')}')
	near, cross, far := levels['near'], levels['crossfade'], levels['far']
	if near.high < 1000 || near.low > 0 {
		return error('at 2 units only the high-poly model should show: ${near}')
	}
	// Halfway through both margins each model keeps about half its pixels.
	if cross.high < 200 || cross.low < 200 || cross.high > 3 * cross.low || cross.low > 3 * cross.high {
		return error('at 3.5 units the models should crossfade: ${cross}')
	}
	if far.low < 300 || far.high > 0 {
		return error('at 6 units only the low-poly model should show: ${far}')
	}
	culled := levels['culled']
	if culled.high > 0 || culled.low > 0 {
		return error('at 10 units both models should be culled: ${culled}')
	}
	only := levels['high_only']
	if only.high < 300 || only.low > 0 {
		return error('mode 2 should show only the high-poly model: ${only}')
	}
	pre := levels['prepass']
	if pre.low > 0 || pre.high * 10 < near.high * 9 {
		return error('with the prepass at 2 units only the high-poly model should show: ${pre} vs ${near}')
	}
}
