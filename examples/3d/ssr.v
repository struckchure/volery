// ssr (Bevy's `examples/3d/ssr.rs`): screen-space reflections in deferred
// rendering. A cube stands on a metallic floor that reflects it.
//
// Keys: Space toggles SSR; B switches the floor between Bevy's metallic
// base and its red non-metallic one; W/S zoom, A/D orbit (Bevy's).
//
// Simplified from Bevy: no water (Bevy's water is an `ExtendedMaterial`,
// which Volery draws forward, and SSR is deferred-only), no flight helmet,
// no environment map or skybox (Volery does not ship Bevy's Pisa maps; a
// sun and ambient light instead), no TAA, no on-screen buttons. Bevy's
// example roughness ranges (all roughnesses reflect) are kept.
//
// Self-check (non-interactive runs): with the cube still, the frame with
// SSR differs from the frame without it on the floor, below the cube.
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
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const capture_dir = 'build/ssr'

const camera_keyboard_zoom_speed = f32(0.1)
const camera_keyboard_orbit_speed = f32(0.02)

struct CubeModel {}

struct MetallicBase {}

struct RedBase {}

struct Probe {
mut:
	camera ecs.Entity
	ssr_on bool = true
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in ['ssr_on', 'ssr_off'] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'ssr'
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
		.insert_resource(
		// Deferred rendering is necessary for screen-space reflections.
		pbr.DefaultOpaqueRendererMethod{ method: .deferred })
		.insert_resource(light.GlobalAmbientLight{ brightness: 300 })
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(RotateModel{}))
		.add_systems(app.update, ecs.system(MoveCamera{}))
		.add_systems(app.update, ecs.system(Toggles{}))
		.add_systems(app.update, ecs.system(SelfCheck{}))
	if a.run().is_error() {
		eprintln('ssr exited with an application error')
		exit(1)
	}
	if sdl.interactive() || ci_recipe() {
		return
	}
	check() or {
		eprintln('ssr: ${err}')
		exit(1)
	}
	println('SSR_PASS: the floor reflects the cube')
}

// ci_recipe reports a screenshot-recipe run (examples/ci), which captures
// the default state itself.
fn ci_recipe() bool {
	return os.getenv('CI_TESTING_CONFIG') != ''
}

fn capture_path(name string) string {
	return os.join_path(capture_dir, '${name}.png')
}

// ssr_settings are the example's (Bevy's `AppSettings` defaults).
fn ssr_settings() pbr.ScreenSpaceReflections {
	return pbr.ScreenSpaceReflections{
		min_perceptual_roughness: pbr.SsrRange{0.0, 0.01}
		max_perceptual_roughness: pbr.SsrRange{0.99, 1.0}
		edge_fadeout:             pbr.SsrRange{0.0, 0.0}
	}
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	probe     ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	// The rotating cube (Bevy's has the Bevy icon as its texture).
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.95, 0.55, 0.15)
		})})
		.insert(transform.from_xyz(0, 0.5, 0))
		.insert(CubeModel{})
	plane := s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{1, 1}
	}, mesh.PlaneMeshOptions{}))
	// The metallic base.
	s.commands.spawn(mesh.Mesh3d{plane})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color:           color.srgb_u8(169, 169, 169) // css DARK_GRAY
			metallic:             1
			perceptual_roughness: 0.3
		})})
		.insert(transform.Transform{
			scale: math.Vec3{100, 100, 100}
		})
		.insert(MetallicBase{})
	// The red non-metallic base, hidden.
	s.commands.spawn(mesh.Mesh3d{plane})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color:           color.srgb(1, 0, 0)
			perceptual_roughness: 0.2
		})})
		.insert(transform.Transform{
			scale: math.Vec3{100, 100, 100}
		})
		.insert(camera.Visibility.hidden)
		.insert(RedBase{})
	s.commands.spawn(light.DirectionalLight{
		illuminance:         8_000
		shadow_maps_enabled: true
	})
		.insert(transform.from_rotation(math.quat_from_euler(.zyx, 0, f32(stdmath.pi) * 0.2,
			f32(stdmath.pi) * -0.3)))
	cam := s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-1.25, 2.25, 4.5).looking_at(math.Vec3{}, math.vec3_y))
		.insert(render.Hdr{})
		.insert(render.Msaa.off)
		.insert(ssr_settings())
		.id()
	s.probe.get_mut().camera = cam
}

struct CubeItem {
	_ ecs.With[CubeModel]
mut:
	tf &transform.Transform
}

// RotateModel turns the cube about Y (Bevy's `rotate_model`); still in
// non-interactive runs, so the captures compare.
struct RotateModel {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	cubes ecs.Query[CubeItem]
}

fn (mut s RotateModel) run() ! {
	if !sdl.interactive() {
		return
	}
	t := s.clock.get().elapsed_secs()
	for mut item in s.cubes.iter_mut() {
		item.tf.rotation = math.quat_from_rotation_y(f32(t))
	}
}

struct CameraItem {
	_ ecs.With[camera.Camera3d]
mut:
	tf &transform.Transform
}

// MoveCamera zooms with W/S and orbits with A/D (Bevy's `move_camera`,
// without the mouse wheel).
struct MoveCamera {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	cameras ecs.Query[CameraItem]
}

fn (mut s MoveCamera) run() ! {
	k := s.keys.get()
	mut distance_delta := f32(0)
	mut theta_delta := f32(0)
	if k.pressed(.key_w) {
		distance_delta -= camera_keyboard_zoom_speed
	}
	if k.pressed(.key_s) {
		distance_delta += camera_keyboard_zoom_speed
	}
	if k.pressed(.key_a) {
		theta_delta += camera_keyboard_orbit_speed
	}
	if k.pressed(.key_d) {
		theta_delta -= camera_keyboard_orbit_speed
	}
	if distance_delta == 0 && theta_delta == 0 {
		return
	}
	for mut item in s.cameras.iter_mut() {
		if distance_delta != 0 {
			local_z := item.tf.local_z().normalize_or_zero()
			d := f32(stdmath.clamp(item.tf.translation.length() + distance_delta, 2.0,
				12.0))
			item.tf.translation = local_z.mul_scalar(d)
		}
		if theta_delta != 0 {
			r := math.quat_from_axis_angle(math.vec3_y, theta_delta)
			item.tf.translation = r.mul_vec3(item.tf.translation)
			item.tf.rotation = item.tf.looking_at(math.Vec3{}, math.vec3_y).rotation
		}
	}
}

struct AnyBase {
	metallic ecs.With[MetallicBase]
	red      ecs.With[RedBase]
}

struct BaseItem {
	_ ecs.Or[AnyBase]
mut:
	visibility &camera.Visibility
}

// Toggles switches SSR (Space) and the floor (B), Bevy's buttons.
struct Toggles {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	probe    ecs.ResMut[Probe]
	commands ecs.Commands
	bases    ecs.Query[BaseItem]
}

fn (mut s Toggles) run() ! {
	k := s.keys.get()
	if k.just_pressed(.space) {
		mut probe := s.probe.get_mut()
		cam := probe.camera
		probe.ssr_on = !probe.ssr_on
		if !probe.ssr_on {
			s.commands.entity(cam).remove[pbr.ScreenSpaceReflections]()
		} else {
			s.commands.entity(cam).insert(ssr_settings())
		}
	}
	if k.just_pressed(.key_b) {
		for mut item in s.bases.iter_mut() {
			next := if *item.visibility == .hidden {
				camera.Visibility.inherited
			} else {
				camera.Visibility.hidden
			}
			unsafe {
				*item.visibility = next
			}
		}
	}
}

// SelfCheck captures SSR on, then off.
struct SelfCheck {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s SelfCheck) run() ! {
	if sdl.interactive() || ci_recipe() {
		return
	}
	cam := s.probe.get().camera
	match s.frames.get().count {
		12 {
			s.commands.spawn(render.Screenshot{ path: capture_path('ssr_on') })
		}
		14 {
			s.commands.entity(cam).remove[pbr.ScreenSpaceReflections]()
		}
		22 {
			s.commands.spawn(render.Screenshot{ path: capture_path('ssr_off') })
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
	on := image.decode(os.read_bytes(capture_path('ssr_on'))!, .png, false)!
	off := image.decode(os.read_bytes(capture_path('ssr_off'))!, .png, false)!
	if on.width != off.width || on.height != off.height {
		return error('the captures differ in size')
	}
	mut changed := 0
	mut below := 0
	for y in 0 .. on.height {
		for x in 0 .. on.width {
			d := luma(on.pixel_rgba8(x, y)) - luma(off.pixel_rgba8(x, y))
			if d > 6 || d < -6 {
				changed++
				if y > on.height / 2 {
					below++
				}
			}
		}
	}
	total := int(on.width * on.height)
	if changed < total / 200 || changed > total / 2 {
		return error('${changed} of ${total} pixels changed with SSR, want the reflection')
	}
	if below < changed * 3 / 4 {
		return error('${below} of ${changed} changed pixels are on the floor, want most')
	}
	println('ssr: ${changed} of ${total} pixels changed, ${below} below the middle')
}
