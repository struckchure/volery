// shadow_caster_receiver: how to keep meshes from casting or receiving
// shadows (Bevy's 3d/shadow_caster_receiver). A red sphere casts a shadow,
// a blue one has `NotShadowCaster`, a floating green plane has both
// `NotShadowCaster` and `NotShadowReceiver`, and the white ground receives.
//
// Keys: C toggles the shadow casters (casters stop casting, the others
// start), R toggles the receivers, L switches between the directional and
// the point light.
//
// Bounded run: it presses L, L, C and R in turn and captures a frame after
// each change. It checks where each sphere's shadow falls on the ground
// under each light, that the shadow moves from the red sphere to the blue
// one after C, and that the ground shows none after R.
import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.basic
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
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

const spawn_height = f32(2)
const red_at = math.Vec3{-1, spawn_height, 0}
const blue_at = math.Vec3{1, spawn_height, 0}
const point_light_at = math.Vec3{5, 5, 0}

// The bounded run: the frames to capture, and the key pressed before each
// capture but the first.
const capture_frames = [10, 20, 32, 42]
const presses = {
	12: input.KeyCode.key_l // point light, captured at 20
	22: input.KeyCode.key_l // back to the directional light
	24: input.KeyCode.key_c // casters toggled, captured at 32
	34: input.KeyCode.key_r // receivers toggled, captured at 42
}

fn capture_path(i int) string {
	return 'build/shadow_caster_receiver_${i}.png'
}

struct Probe {
mut:
	clip_from_world math.Mat4
	// the directional light's direction of travel
	sun_dir math.Vec3
	// how many meshes are not casters and not receivers at each capture
	not_casters   []int
	not_receivers []int
}

fn main() {
	println('Controls:
    C      - toggle shadow casters (i.e. casters become not, and not casters become casters)
    R      - toggle shadow receivers (i.e. receivers become not, and not receivers become receivers)
    L      - switch between directional and point lights')
	os.mkdir_all('build') or { panic(err) }
	for i in 0 .. capture_frames.len {
		os.rm(capture_path(i)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'shadow_caster_receiver'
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
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.chain([
			ecs.system(PressKeys{}),
			ecs.system(ToggleLight{}),
			ecs.system(ToggleShadows{}),
			ecs.system(Capture{}),
		]))
	if a.run().is_error() {
		eprintln('shadow_caster_receiver exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('shadow_caster_receiver: ${err}')
		exit(1)
	}
	println('SHADOW_CASTER_RECEIVER_PASS: shadows follow the casters, the receivers and the light')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	probe     ecs.ResMut[Probe]
}

// run sets up a 3D scene to test shadow casters and receivers.
fn (mut s Setup) run() ! {
	spawn_plane_depth := f32(500)
	sphere_radius := f32(0.25)
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	white_handle := materials.add(pbr.StandardMaterial{
		base_color:           color.color_white
		perceptual_roughness: 1
	})
	sphere_handle := meshes.add(mesh.sphere(shape.Sphere{ radius: sphere_radius },
		mesh.SphereMeshOptions{}))
	// sphere - initially a caster
	s.commands.spawn(mesh.Mesh3d{sphere_handle})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.Color(basic.red)
		})})
		.insert(transform.from_translation(red_at))
	// sphere - initially not a caster
	s.commands.spawn(mesh.Mesh3d{sphere_handle})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.Color(basic.blue)
		})})
		.insert(transform.from_translation(blue_at))
		.insert(light.NotShadowCaster{})
	// floating plane - initially not a shadow receiver and not a caster
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{10, 10}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.Color(basic.lime)
		})})
		.insert(transform.from_xyz(0, 1, -10))
		.insert(light.NotShadowCaster{})
		.insert(light.NotShadowReceiver{})
	// lower ground plane - initially a shadow receiver
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{10, 10}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{white_handle})

	println('Using DirectionalLight')
	s.commands.spawn(light.PointLight{
		intensity:           0
		range:               spawn_plane_depth
		color:               color.color_white
		shadow_maps_enabled: true
	})
		.insert(transform.from_translation(point_light_at))
	sun := transform.from_rotation(math.quat_from_euler(.zyx, 0, f32(stdmath.pi) / 2, -f32(stdmath.pi) / 4))
	s.probe.get_mut().sun_dir = sun.forward()
	s.commands.spawn(light.DirectionalLight{
		illuminance:         light.lux_overcast_day
		shadow_maps_enabled: true
	})
		.insert(sun)
		.insert(light.CascadeShadowConfig{
			first_cascade_far_bound: 7
			maximum_distance:        25
		})
	// camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-5, 5, 5).looking_at(math.Vec3{-1, 1, 0}, math.vec3_y))
}

// PressKeys presses the bounded run's keys, each for one frame.
struct PressKeys {
	frames ecs.Res[app.FrameCount]
mut:
	keys ecs.ResMut[input.ButtonInput[input.KeyCode]]
}

fn (mut s PressKeys) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	if key := presses[n] {
		s.keys.get_mut().press(key)
	}
	if key := presses[n - 1] {
		s.keys.get_mut().release(key)
	}
}

struct PointLightItem {
mut:
	light &light.PointLight
}

struct DirectionalLightItem {
mut:
	light &light.DirectionalLight
}

// ToggleLight switches between the two lights on L (Bevy's `toggle_light`).
struct ToggleLight {
	input ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	point_lights       ecs.Query[PointLightItem]
	directional_lights ecs.Query[DirectionalLightItem]
}

fn (mut s ToggleLight) run() ! {
	if !s.input.get().just_pressed(.key_l) {
		return
	}
	for mut item in s.point_lights.iter_mut() {
		item.light.intensity = if item.light.intensity == 0 {
			println('Using PointLight')
			f32(1000000) // Mini-sun point light
		} else {
			0
		}
	}
	for mut item in s.directional_lights.iter_mut() {
		item.light.illuminance = if item.light.illuminance == 0 {
			println('Using DirectionalLight')
			light.lux_overcast_day
		} else {
			0
		}
	}
}

struct NotCaster {
	id     ecs.Entity
	mesh   ecs.With[mesh.Mesh3d]
	marker ecs.With[light.NotShadowCaster]
}

struct NotReceiver {
	id     ecs.Entity
	mesh   ecs.With[mesh.Mesh3d]
	marker ecs.With[light.NotShadowReceiver]
}

struct Caster {
	id     ecs.Entity
	mesh   ecs.With[mesh.Mesh3d]
	marker ecs.Without[light.NotShadowCaster]
}

struct Receiver {
	id     ecs.Entity
	mesh   ecs.With[mesh.Mesh3d]
	marker ecs.Without[light.NotShadowReceiver]
}

// ToggleShadows swaps casters with non-casters on C and receivers with
// non-receivers on R (Bevy's `toggle_shadows`).
struct ToggleShadows {
	input ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	commands      ecs.Commands
	not_casters   ecs.Query[NotCaster]
	not_receivers ecs.Query[NotReceiver]
	casters       ecs.Query[Caster]
	receivers     ecs.Query[Receiver]
}

fn (mut s ToggleShadows) run() ! {
	if s.input.get().just_pressed(.key_c) {
		println('Toggling casters')
		for item in s.not_casters.iter() {
			s.commands.entity(item.id).remove[light.NotShadowCaster]()
		}
		for item in s.casters.iter() {
			s.commands.entity(item.id).insert(light.NotShadowCaster{})
		}
	}
	if s.input.get().just_pressed(.key_r) {
		println('Toggling receivers')
		for item in s.not_receivers.iter() {
			s.commands.entity(item.id).remove[light.NotShadowReceiver]()
		}
		for item in s.receivers.iter() {
			s.commands.entity(item.id).insert(light.NotShadowReceiver{})
		}
	}
}

struct Capture {
mut:
	commands      ecs.Commands
	frames        ecs.Res[app.FrameCount]
	probe         ecs.ResMut[Probe]
	not_casters   ecs.Query[NotCaster]
	not_receivers ecs.Query[NotReceiver]
	exit          ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	i := capture_frames.index(n)
	if i >= 0 {
		ctx := render.context()
		if ctx.views.len != 1 {
			return error('expected one view, got ${ctx.views.len}')
		}
		v := ctx.views[0]
		mut p := s.probe.get_mut()
		p.clip_from_world = v.clip_from_view.mul_mat4(v.world_from_view.inverse())
		p.not_casters << s.not_casters.count()
		p.not_receivers << s.not_receivers.count()
		s.commands.spawn(render.Screenshot{ path: capture_path(i) })
	}
	if n >= capture_frames.last() + 6 {
		s.exit.write(app.AppExit.success())
	}
}

// pixel returns the capture's pixel where world point `p` projects.
fn pixel(img &image.Image, m math.Mat4, p math.Vec3) [4]u8 {
	ndc := m.project_point3(p)
	x := (ndc.x * 0.5 + 0.5) * f32(img.width)
	y := (0.5 - ndc.y * 0.5) * f32(img.height)
	return img.pixel_rgba8(u32(x), u32(y))
}

fn luma(p [4]u8) int {
	return (int(p[0]) * 3 + int(p[1]) * 6 + int(p[2])) / 10
}

// on_ground is where the line from `from` along `dir` meets the ground.
fn on_ground(from math.Vec3, dir math.Vec3) math.Vec3 {
	return from + dir.mul_scalar(-from.y / dir.y)
}

fn check(p &Probe) ! {
	if p.not_casters.len != capture_frames.len {
		return error('${p.not_casters.len} of ${capture_frames.len} frames captured')
	}
	m := p.clip_from_world
	mut imgs := []image.Image{}
	for i in 0 .. capture_frames.len {
		imgs << image.decode(os.read_bytes(capture_path(i))!, .png, false)!
	}
	// Where each sphere's shadow lands on the ground under each light.
	spots := {
		'red, sun':    on_ground(red_at, p.sun_dir)
		'blue, sun':   on_ground(blue_at, p.sun_dir)
		'red, point':  on_ground(red_at, red_at - point_light_at)
		'blue, point': on_ground(blue_at, blue_at - point_light_at)
		'open':        math.Vec3{-2, 0, 2}
	}
	// Capture 0: sun; 1: point light; 2: sun after C; 3: sun after R. A spot
	// is in shadow below 60% of the open ground's brightness in the same
	// capture and lit above 80% of it.
	expect := [
		Expect{0, 'red, sun', true},
		Expect{0, 'blue, sun', false},
		Expect{1, 'red, point', true},
		Expect{1, 'blue, point', false},
		Expect{2, 'red, sun', false},
		Expect{2, 'blue, sun', true},
		Expect{3, 'red, sun', false},
		Expect{3, 'blue, sun', false},
	]
	for e in expect {
		img := imgs[e.capture]
		open := luma(pixel(&img, m, spots['open']))
		got := luma(pixel(&img, m, spots[e.spot]))
		if e.shadow && got * 10 >= open * 6 {
			return error('capture ${e.capture}: no shadow at ${e.spot} (${got} against open ground ${open})')
		}
		if !e.shadow && got * 10 <= open * 8 {
			return error('capture ${e.capture}: shadow at ${e.spot} (${got} against open ground ${open})')
		}
	}
	if p.not_receivers.last() <= p.not_receivers[0] {
		return error('R did not add NotShadowReceiver: ${p.not_receivers}')
	}
}

struct Expect {
	capture int
	spot    string
	shadow  bool
}
