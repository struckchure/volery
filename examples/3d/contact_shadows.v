// contact_shadows (Bevy's `examples/3d/contact_shadows.rs`): contact shadows,
// also known as screen-space shadows, under a point, spot or directional
// light. The camera has `pbr.ContactShadows`, which requires the depth
// prepass; each light has `contact_shadows_enabled`.
//
// Keys in place of Bevy's radio buttons: C contact shadows, M shadow maps,
// R light rotation, 1/2/3 directional/point/spot light, G the ground
// receiving shadows.
//
// Simplified from Bevy: a few small shapes on the ground stand in for the
// FlightHelmet glTF; there is no skybox, environment map, SSAO, TAA, bloom
// or motion blur (Volery does not have them yet, or the assets), no
// dragging, and no on-screen help. Bevy's blue noise is a build feature
// with NVIDIA's non-commercial STBN texture; Volery uses Bevy's default,
// interleaved gradient noise.
//
// Self-check (non-interactive runs): with the shadow maps off and the light
// still, the frame with contact shadows has pixels darkened near the
// shapes' contacts that the frame without them has not; then the default
// state (contact shadows and shadow maps on) is captured for the reference.
import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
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

const capture_dir = 'build/contact_shadows'

// Bevy's LIGHT_ROTATION_SPEED, radians per frame.
const light_rotation_speed = f32(0.002)

// Bevy's `light_consts::lumens::VERY_LARGE_CINEMA_LIGHT`.
const very_large_cinema_light = f32(1_000_000)

struct AppStatus {
mut:
	contact_shadows bool = true
	shadow_maps     bool = true
	rotating        bool = true
	light_type      int  = 1 // 0 directional, 1 point, 2 spot
	receive_shadows bool = true
	ground          ecs.Entity
}

struct LightContainer {}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in ['contact_on', 'contact_off'] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'Volery Contact Shadows Example'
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
		.insert_resource(light.GlobalAmbientLight{ brightness: 0 })
		.insert_resource(AppStatus{
			rotating: sdl.interactive()
		})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(RotateLight{}))
		.add_systems(app.update, ecs.system(HandleKeys{}))
		.add_systems(app.update, ecs.system(ApplySettings{}))
		.add_systems(app.update, ecs.system(SelfCheck{}))
	if a.run().is_error() {
		eprintln('contact_shadows exited with an application error')
		exit(1)
	}
	if sdl.interactive() || ci_recipe() {
		return
	}
	check() or {
		eprintln('contact_shadows: ${err}')
		exit(1)
	}
	println('CONTACT_SHADOWS_PASS: contact shadows darken the contacts')
}

// ci_recipe reports a screenshot-recipe run (examples/ci), which captures
// the default state itself.
fn ci_recipe() bool {
	return os.getenv('CI_TESTING_CONFIG') != ''
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	status    ecs.ResMut[AppStatus]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-0.8, 0.6, -0.8).looking_at(math.Vec3{0, 0.35, 0},
			math.vec3_y))
		.insert(pbr.ContactShadows{})
		.insert(render.Hdr{})
		.insert(render.Msaa.off)
		.insert(render.Tonemapping.aces_fitted)
	container := s.commands.spawn(transform.from_xyz(-0.8, 1.5, 1.2).looking_at(math.Vec3{},
		math.vec3_y))
		.insert(camera.Visibility.inherited)
		.insert(LightContainer{})
		.id()
	directional := s.commands.spawn(light.DirectionalLight{
		shadow_maps_enabled:     true
		contact_shadows_enabled: true
	})
		.insert(transform.Transform{})
		.insert(camera.Visibility.hidden)
		.id()
	point := s.commands.spawn(light.PointLight{
		intensity:               very_large_cinema_light * 0.4
		shadow_maps_enabled:     true
		contact_shadows_enabled: true
	})
		.insert(transform.Transform{})
		.insert(camera.Visibility.visible)
		.id()
	spot := s.commands.spawn(light.SpotLight{
		intensity:               very_large_cinema_light * 0.4
		shadow_maps_enabled:     true
		contact_shadows_enabled: true
	})
		.insert(transform.Transform{})
		.insert(camera.Visibility.hidden)
		.id()
	for child in [directional, point, spot] {
		s.commands.entity(container).add_child(child)
	}
	// Stand-ins for the FlightHelmet: small shapes touching the ground.
	grey := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color:           color.srgb(0.7, 0.7, 0.7)
		perceptual_roughness: 0.6
	})
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.sphere(shape.Sphere{
		radius: 0.12
	}, mesh.SphereMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{grey})
		.insert(transform.from_xyz(0.05, 0.12, 0.05))
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{0.06, 0.2, 0.06}
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{grey})
		.insert(transform.Transform{
			translation: math.Vec3{-0.2, 0.2, 0.15}
			rotation:    math.quat_from_rotation_y(0.6)
			scale:       math.vec3_one
		})
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{0.15, 0.02, 0.08}
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{grey})
		.insert(transform.Transform{
			translation: math.Vec3{0.2, 0.02, -0.15}
			rotation:    math.quat_from_rotation_y(-0.4)
			scale:       math.vec3_one
		})
	ground := s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.circle(shape.Circle{},
		mesh.CircleMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.06, 0.06, 0.06)
		})})
		.insert(transform.Transform{
			rotation: math.quat_from_axis_angle(math.vec3_x, -f32(stdmath.pi) / 2)
			scale:    math.vec3_one
		})
		.id()
	s.status.get_mut().ground = ground
}

struct ContainerItem {
	_ ecs.With[LightContainer]
mut:
	tf &transform.Transform
}

// RotateLight turns the lights about the origin (Bevy's `rotate_light`).
struct RotateLight {
	status ecs.Res[AppStatus]
mut:
	q ecs.Query[ContainerItem]
}

fn (mut s RotateLight) run() ! {
	if !s.status.get().rotating {
		return
	}
	for mut item in s.q.iter_mut() {
		item.tf.rotate_around(math.Vec3{}, math.quat_from_rotation_y(light_rotation_speed))
	}
}

// HandleKeys switches the settings (in place of Bevy's radio buttons).
struct HandleKeys {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	commands ecs.Commands
	status   ecs.ResMut[AppStatus]
}

fn (mut s HandleKeys) run() ! {
	k := s.keys.get()
	mut st := s.status.get_mut()
	if k.just_pressed(.key_c) {
		st.contact_shadows = !st.contact_shadows
	}
	if k.just_pressed(.key_m) {
		st.shadow_maps = !st.shadow_maps
	}
	if k.just_pressed(.key_r) {
		st.rotating = !st.rotating
	}
	if k.just_pressed(.key_g) {
		st.receive_shadows = !st.receive_shadows
		if st.receive_shadows {
			s.commands.entity(st.ground).remove[light.NotShadowReceiver]()
		} else {
			s.commands.entity(st.ground).insert(light.NotShadowReceiver{})
		}
	}
	for i, code in [input.KeyCode.digit1, .digit2, .digit3] {
		if k.just_pressed(code) {
			st.light_type = i
		}
	}
}

struct DirectionalItem {
mut:
	l   &light.DirectionalLight
	vis &camera.Visibility
}

struct PointItem {
	no_directional ecs.Without[light.DirectionalLight]
mut:
	l   &light.PointLight
	vis &camera.Visibility
}

struct SpotItem {
	no_directional ecs.Without[light.DirectionalLight]
	no_point       ecs.Without[light.PointLight]
mut:
	l   &light.SpotLight
	vis &camera.Visibility
}

// ApplySettings writes the settings into the lights and the ground (Bevy's
// `handle_setting_change`).
struct ApplySettings {
	status ecs.Res[AppStatus]
mut:
	directional ecs.Query[DirectionalItem]
	point       ecs.Query[PointItem]
	spot        ecs.Query[SpotItem]
}

// set_visibility shows or hides a light, writing only on a change.
fn set_visibility(vis &camera.Visibility, on bool) {
	want := if on { camera.Visibility.visible } else { camera.Visibility.hidden }
	if *vis != want {
		unsafe {
			*vis = want
		}
	}
}

fn (mut s ApplySettings) run() ! {
	st := s.status.get()
	for mut item in s.directional.iter_mut() {
		if item.l.contact_shadows_enabled != st.contact_shadows
			|| item.l.shadow_maps_enabled != st.shadow_maps {
			item.l.contact_shadows_enabled = st.contact_shadows
			item.l.shadow_maps_enabled = st.shadow_maps
		}
		set_visibility(item.vis, st.light_type == 0)
	}
	for mut item in s.point.iter_mut() {
		if item.l.contact_shadows_enabled != st.contact_shadows
			|| item.l.shadow_maps_enabled != st.shadow_maps {
			item.l.contact_shadows_enabled = st.contact_shadows
			item.l.shadow_maps_enabled = st.shadow_maps
		}
		set_visibility(item.vis, st.light_type == 1)
	}
	for mut item in s.spot.iter_mut() {
		if item.l.contact_shadows_enabled != st.contact_shadows
			|| item.l.shadow_maps_enabled != st.shadow_maps {
			item.l.contact_shadows_enabled = st.contact_shadows
			item.l.shadow_maps_enabled = st.shadow_maps
		}
		set_visibility(item.vis, st.light_type == 2)
	}
}

// SelfCheck captures contact shadows on and off with the shadow maps off,
// then restores Bevy's default state for the reference screenshot (the CI
// recipe captures that one).
struct SelfCheck {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	status   ecs.ResMut[AppStatus]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s SelfCheck) run() ! {
	if sdl.interactive() || ci_recipe() {
		return
	}
	mut st := s.status.get_mut()
	match s.frames.get().count {
		4 {
			st.shadow_maps = false
		}
		10 {
			s.commands.spawn(render.Screenshot{ path: capture_path('contact_on') })
		}
		12 {
			st.contact_shadows = false
		}
		18 {
			s.commands.spawn(render.Screenshot{ path: capture_path('contact_off') })
		}
		20 {
			st.contact_shadows = true
			st.shadow_maps = true
		}
		26 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

fn luma(p [4]u8) int {
	return (int(p[0]) * 2 + int(p[1]) * 5 + int(p[2])) / 8
}

fn check() ! {
	on := image.decode(os.read_bytes(capture_path('contact_on'))!, .png, false)!
	off := image.decode(os.read_bytes(capture_path('contact_off'))!, .png, false)!
	if on.width != off.width || on.height != off.height {
		return error('the captures differ in size')
	}
	mut darker := 0
	mut brighter := 0
	mut lit := 0
	for y in 0 .. on.height {
		for x in 0 .. on.width {
			l := luma(off.pixel_rgba8(x, y))
			if l > 100 {
				lit++
			}
			d := l - luma(on.pixel_rgba8(x, y))
			if d > 6 {
				darker++
			} else if d < -6 {
				brighter++
			}
		}
	}
	total := int(on.width * on.height)
	// The light reaches the shapes (a light inside the ground would leave
	// the frame black and any difference meaningless).
	if lit < total / 50 {
		return error('only ${lit} of ${total} pixels are lit')
	}
	// Contact shadows only darken, and only near the contacts.
	if darker < total / 1000 || darker > total / 4 {
		return error('${darker} of ${total} pixels darkened, want the contacts only')
	}
	if brighter > darker / 20 {
		return error('${brighter} pixels brightened with contact shadows')
	}
	println('contact_shadows: ${darker} of ${total} pixels darkened, ${lit} lit')
}
