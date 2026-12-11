// fog: distance fog on a camera (Bevy's 3d/fog). A stone pyramid with four
// pillars and a glass orb, lit by a point light, seen by a camera that
// orbits it with a `DistanceFog`. Keys change the fog (Bevy prints the
// settings in a UI text; here they are printed when they change):
//   1 / 2 / 3  linear, exponential or exponential-squared falloff
//   A / S      move the linear start, or change the density
//   Z / X      move the linear end
//   - / =      red    [ / ]  green    ; / '  blue    . / /  alpha
// Bounded run (time steps of 1/60 s): it captures linear fog, presses 2 and
// captures, presses 3 and captures, then presses 1 and holds S and = for a
// second and captures. It checks the fog settings each key gave, that the
// sky (a far unlit box) is fully fogged in the fog's colour, that the
// pillars are not, and that the falloff changes the picture.
import math as stdmath
import os
import time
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
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const win_w = 1280
const win_h = 720
// The bounded run: keys pressed on a frame (released on the next), keys
// held over frames, and the frames captured.
const presses = {
	25: input.KeyCode.digit2
	40: input.KeyCode.digit3
	55: input.KeyCode.digit1
}
const hold_from = 57
const hold_to = 117 // exclusive: S and = are down for 60 frames
const held = [input.KeyCode.key_s, .equal]
const capture_frames = [20, 35, 50, 125]

fn capture_path(i int) string {
	return 'build/fog_${i}.png'
}

// Shot is one capture: the fog and where a pillar's top projected.
struct Shot {
	fog    environment.DistanceFog
	pillar math.Vec2
}

struct Probe {
mut:
	shots []Shot
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	for i in 0 .. capture_frames.len {
		os.rm(capture_path(i)) or {}
	}
	mut a := app.App.new()
	a.insert_resource(light.GlobalAmbientLight{
		brightness: 0
	})
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'fog'
				resolution: window.WindowResolution.new(win_w, win_h)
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
	if !sdl.interactive() {
		a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
		a.add_systems(app.pre_update, ecs.system(PressKeys{}))
	}
	a.add_systems(app.startup, ecs.system(SetupCameraFog{}))
		.add_systems(app.startup, ecs.system(SetupPyramidScene{}))
		.add_systems(app.update, ecs.system(UpdateSystem{}))
		.add_systems(app.update, ecs.system(Capture{}).after(ecs.system_set[UpdateSystem]()))
	if a.run().is_error() {
		eprintln('fog exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('fog: ${err}')
		exit(1)
	}
	println('FOG_PASS: linear, exponential and exponential-squared fog, start and colour controls')
}

fn linear_fog(c color.Color) environment.DistanceFog {
	return environment.DistanceFog{
		color:   c
		falloff: .linear
		start:   5
		end:     20
	}
}

struct SetupCameraFog {
mut:
	commands ecs.Commands
}

fn (mut s SetupCameraFog) run() ! {
	s.commands.spawn(camera.Camera3d{}).insert(linear_fog(color.srgb(0.25, 0.25, 0.25)))
	print_controls()
}

struct SetupPyramidScene {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s SetupPyramidScene) run() ! {
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	stone := materials.add(pbr.StandardMaterial{
		base_color:           color.Color(color.srgba_hex('28221B')!)
		perceptual_roughness: 1
	})

	// pillars
	for xz in [[f32(-1.5), -1.5], [f32(1.5), -1.5], [f32(1.5), 1.5], [f32(-1.5), 1.5]] {
		s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.cuboid(shape.cuboid(1, 3, 1)))})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{stone})
			.insert(transform.from_xyz(xz[0], 1.5, xz[1]))
	}

	// orb
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.sphere(shape.Sphere{}, mesh.SphereMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color:           color.Color(color.srgba_hex('126212CC')!)
			reflectance:          1
			perceptual_roughness: 0
			metallic:             0.5
			alpha_mode:           .blend
		})})
		.insert(transform.from_scale(math.Vec3{1.75, 1.75, 1.75}).with_translation(math.Vec3{0, 4, 0}))
		.insert(light.NotShadowCaster{})
		.insert(light.NotShadowReceiver{})

	// steps
	for i in 0 .. 50 {
		half_size := f32(i) / 2 + 3
		y := -f32(i) / 2
		s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.cuboid(shape.cuboid(2 * half_size,
			0.5, 2 * half_size)))})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{stone})
			.insert(transform.from_xyz(0, y + 0.25, 0))
	}

	// sky
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.cuboid(shape.cuboid(2, 1, 1)))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.Color(color.srgba_hex('888888')!)
			unlit:      true
			cull_mode:  .none
		})})
		.insert(transform.from_scale(math.Vec3{1_000_000, 1_000_000, 1_000_000}))

	// light
	s.commands.spawn(light.PointLight{ shadow_maps_enabled: true })
		.insert(transform.from_xyz(0, 1, 0))
}

fn print_controls() {
	println('1 / 2 / 3 - Fog Falloff Mode')
	println('A / S - Move Start Distance (linear) or Change Density')
	println('Z / X - Move End Distance (linear)')
	println("- / = - Red\n[ / ] - Green\n; / ' - Blue\n. / / - Alpha")
}

fn describe(fog environment.DistanceFog) string {
	falloff := match fog.falloff {
		.linear { 'Linear { start: ${fog.start}, end: ${fog.end} }' }
		.exponential { 'Exponential { density: ${fog.density} }' }
		.exponential_squared { 'ExponentialSquared { density: ${fog.density} }' }
		.atmospheric { 'Atmospheric' }
	}
	c := fog.color.to_srgba()
	return 'Fog Falloff: ${falloff}\nFog Color: Srgba(${c.red:.3}, ${c.green:.3}, ${c.blue:.3}, ${c.alpha:.3})'
}

struct CameraItem {
	entity ecs.Entity
	fog    &environment.DistanceFog
mut:
	pose &transform.Transform
}

struct UpdateSystem {
	time    ecs.Res[vtime.Time[vtime.Virtual]]
	keycode ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	commands ecs.Commands
	cameras  ecs.Query[CameraItem]
}

fn (mut s UpdateSystem) run() ! {
	now := s.time.get().elapsed_secs()
	delta := s.time.get().delta_secs()
	keycode := s.keycode.get()
	mut c := s.cameras.single_mut()!

	// Orbit camera around pyramid
	orbit_scale := 8 + f32(stdmath.sin(now / 10)) * 7
	unsafe {
		*c.pose = transform.from_xyz(f32(stdmath.cos(now / 5)) * orbit_scale, 12 - orbit_scale / 2,
			f32(stdmath.sin(now / 5)) * orbit_scale).looking_at(math.Vec3{}, math.vec3_y)
	}

	// The fog's fields are read-only: build the changed fog and insert it.
	mut fog := *c.fog
	mut falloff, mut start, mut end, mut density := fog.falloff, fog.start, fog.end, fog.density

	// Fog Falloff Mode Switching
	if keycode.pressed(.digit1) && falloff != .linear {
		falloff, start, end = .linear, 5, 20
	}
	if keycode.pressed(.digit2) && falloff != .exponential {
		if falloff != .exponential_squared {
			density = 0.07
		}
		falloff = .exponential
	}
	if keycode.pressed(.digit3) && falloff != .exponential_squared {
		if falloff != .exponential {
			density = 0.07
		}
		falloff = .exponential_squared
	}

	if falloff == .linear {
		// Linear Fog Controls
		if keycode.pressed(.key_a) {
			start -= delta * 3
		}
		if keycode.pressed(.key_s) {
			start += delta * 3
		}
		if keycode.pressed(.key_z) {
			end -= delta * 3
		}
		if keycode.pressed(.key_x) {
			end += delta * 3
		}
	} else {
		// Exponential and ExponentialSquared Fog Controls
		if keycode.pressed(.key_a) {
			density -= delta * 0.5 * density
			if density < 0 {
				density = 0
			}
		}
		if keycode.pressed(.key_s) {
			density += delta * 0.5 * density
		}
	}

	// RGBA Controls, in the sRGB color space.
	mut fog_color := fog.color.to_srgba()
	if keycode.pressed(.minus) {
		fog_color.red = max(fog_color.red - 0.1 * delta, 0)
	}
	if keycode.any_pressed([input.KeyCode.equal, .numpad_equal]) {
		fog_color.red = min(fog_color.red + 0.1 * delta, 1)
	}
	if keycode.pressed(.bracket_left) {
		fog_color.green = max(fog_color.green - 0.1 * delta, 0)
	}
	if keycode.pressed(.bracket_right) {
		fog_color.green = min(fog_color.green + 0.1 * delta, 1)
	}
	if keycode.pressed(.semicolon) {
		fog_color.blue = max(fog_color.blue - 0.1 * delta, 0)
	}
	if keycode.pressed(.quote) {
		fog_color.blue = min(fog_color.blue + 0.1 * delta, 1)
	}
	if keycode.pressed(.period) {
		fog_color.alpha = max(fog_color.alpha - 0.1 * delta, 0)
	}
	if keycode.pressed(.slash) {
		fog_color.alpha = min(fog_color.alpha + 0.1 * delta, 1)
	}

	if falloff != fog.falloff || start != fog.start || end != fog.end || density != fog.density
		|| fog_color != fog.color.to_srgba() {
		mode_changed := falloff != fog.falloff
		fog = environment.DistanceFog{
			...fog
			color:   color.Color(fog_color)
			falloff: falloff
			start:   start
			end:     end
			density: density
		}
		s.commands.entity(c.entity).insert(fog)
		if mode_changed {
			println(describe(fog))
		}
	}
}

fn max(a f32, b f32) f32 {
	return if a > b { a } else { b }
}

fn min(a f32, b f32) f32 {
	return if a < b { a } else { b }
}

// PressKeys is the bounded run's keyboard.
struct PressKeys {
	frames ecs.Res[app.FrameCount]
mut:
	keys ecs.ResMut[input.ButtonInput[input.KeyCode]]
}

fn (mut s PressKeys) run() ! {
	n := int(s.frames.get().count)
	mut keys := s.keys.get_mut()
	if key := presses[n] {
		keys.press(key)
	}
	if key := presses[n - 1] {
		keys.release(key)
	}
	for key in held {
		if n == hold_from {
			keys.press(key)
		} else if n == hold_to {
			keys.release(key)
		}
	}
}

struct ViewItem {
	cam &camera.Camera
	gt  &transform.GlobalTransform
	fog &environment.DistanceFog
}

struct Capture {
	frames ecs.Res[app.FrameCount]
mut:
	commands ecs.Commands
	cameras  ecs.Query[ViewItem]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	i := capture_frames.index(n)
	if i >= 0 {
		c := s.cameras.single()!
		// The nearest pillar's top centre, as the camera sees it this frame.
		mut best := math.Vec2{}
		mut nearest := f32(1e9)
		for xz in [[f32(-1.5), -1.5], [f32(1.5), -1.5], [f32(1.5), 1.5], [f32(-1.5), 1.5]] {
			top := math.Vec3{xz[0], 2.9, xz[1]}
			d := (top - c.gt.translation()).length()
			if d < nearest {
				nearest = d
				best = c.cam.world_to_viewport(c.gt, top)!
			}
		}
		s.probe.get_mut().shots << Shot{
			fog:    *c.fog
			pillar: best
		}
		s.commands.spawn(render.Screenshot{ path: capture_path(i) })
	}
	if n >= capture_frames.last() + 6 {
		s.exit.write(app.AppExit.success())
	}
}

fn pixel(img &image.Image, at math.Vec2) [4]u8 {
	sf := f32(img.width) / win_w
	return img.pixel_rgba8(u32(at.x * sf), u32(at.y * sf))
}

fn distance(a [4]u8, b [4]u8) int {
	mut d := 0
	for k in 0 .. 3 {
		d += stdmath.abs(int(a[k]) - int(b[k]))
	}
	return d
}

fn mean_difference(a &image.Image, b &image.Image) f64 {
	mut total := u64(0)
	for i in 0 .. a.data.len {
		total += u64(stdmath.abs(int(a.data[i]) - int(b.data[i])))
	}
	return f64(total) / a.data.len
}

fn check(p &Probe) ! {
	if p.shots.len != capture_frames.len {
		return error('${p.shots.len} captures, want ${capture_frames.len}')
	}
	// The settings each key gave.
	f0, f1, f2, f3 := p.shots[0].fog, p.shots[1].fog, p.shots[2].fog, p.shots[3].fog
	if f0.falloff != .linear || f0.start != 5 || f0.end != 20 {
		return error('capture 0: ${describe(f0)}, want linear fog from 5 to 20')
	}
	if f1.falloff != .exponential || f1.density != 0.07 {
		return error('capture 1: ${describe(f1)}, want exponential fog of density 0.07')
	}
	if f2.falloff != .exponential_squared || f2.density != 0.07 {
		return error('capture 2: ${describe(f2)}, want exponential-squared fog of density 0.07')
	}
	// One second of S moves the start 3 further, of = makes it 0.1 redder.
	c3 := f3.color.to_srgba()
	if f3.falloff != .linear || stdmath.abs(f3.start - 8) > 0.01 || f3.end != 20
		|| stdmath.abs(c3.red - 0.35) > 0.002 || c3.green != 0.25 {
		return error('capture 3: ${describe(f3)}, want linear fog from 8 to 20 in (0.35, 0.25, 0.25)')
	}
	mut images := []image.Image{}
	for i in 0 .. capture_frames.len {
		images << image.decode(os.read_bytes(capture_path(i))!, .png, false)!
	}
	// The sky, a million units away, is all fog: grey, and the same grey
	// in every falloff; redder once the fog is.
	sky_at := math.Vec2{8, 4}
	sky := images.map(pixel(it, sky_at))
	for i in 0 .. 3 {
		s := sky[i]
		if stdmath.abs(int(s[0]) - int(s[1])) > 3 || stdmath.abs(int(s[1]) - int(s[2])) > 3 {
			return error('capture ${i}: the sky is ${s}, want the grey fog')
		}
		if distance(s, sky[0]) > 6 {
			return error('capture ${i}: the sky is ${s}, ${sky[0]} in capture 0: want full fog in every falloff')
		}
	}
	if int(sky[3][0]) < int(sky[3][1]) + 8 {
		return error('capture 3: the sky is ${sky[3]}, want it redder with the redder fog')
	}
	// The nearest pillar is in front of the fog's end in every falloff.
	for i, shot in p.shots {
		got := pixel(images[i], shot.pillar)
		if distance(got, sky[i]) < 20 {
			return error('capture ${i}: the pillar top at ${shot.pillar} is ${got}, as fogged as the sky ${sky[i]}')
		}
	}
	// The falloff changes the picture.
	for i in 1 .. 3 {
		if mean_difference(images[i - 1], images[i]) < 0.5 {
			return error('captures ${i - 1} and ${i} look the same: the falloff did not change the fog')
		}
	}
}
