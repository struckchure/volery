// ssao (Bevy's `examples/3d/ssao.rs`): a scene showcasing screen space
// ambient occlusion: three cubes meeting at a corner and a sphere moving
// between them, under a bright ambient light and a shadowed directional
// light.
//
// Keys as Bevy's: 1 SSAO off, 2-5 low / medium / high / ultra quality,
// Left/Right radius, Up/Down constant object thickness.
//
// Simplified from Bevy: no TAA (Volery does not have it yet), so no Space
// for temporal jitter; no on-screen help text. SSAO needs compute: on macOS
// GL 4.1 the example runs without it (one warning), as Bevy's on WebGL2.
//
// Self-check (non-interactive runs, compute devices): with the sphere
// still, the frame with SSAO has pixels darkened in the creases that the
// frame without it has not, and nothing brighter.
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

const capture_dir = 'build/ssao'

struct SphereMarker {}

struct CameraMarker {}

struct Probe {
mut:
	camera  ecs.Entity
	compute bool
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in ['ssao_on', 'ssao_off'] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'ssao'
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
		.insert_resource(light.GlobalAmbientLight{ brightness: 1000 })
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Update{}))
		.add_systems(app.update, ecs.system(SelfCheck{}))
	if a.run().is_error() {
		eprintln('ssao exited with an application error')
		exit(1)
	}
	if sdl.interactive() || ci_recipe() {
		return
	}
	if !a.world().resource[Probe]().compute {
		println('SSAO_PASS: no compute on this device; SSAO is off, as Bevy on WebGL2')
		return
	}
	check() or {
		eprintln('ssao: ${err}')
		exit(1)
	}
	println('SSAO_PASS: SSAO darkens the creases')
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
	probe     ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	cam := s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-2, 2, -2).looking_at(math.Vec3{}, math.vec3_y))
		.insert(render.Hdr{})
		.insert(render.Msaa.off)
		.insert(pbr.ScreenSpaceAmbientOcclusion{})
		.insert(CameraMarker{})
		.id()
	s.probe.get_mut().camera = cam
	material := s.materials.get_mut().add(pbr.StandardMaterial{
		base_color:           color.srgb(0.5, 0.5, 0.5)
		perceptual_roughness: 1
		reflectance:          0
	})
	cube := s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))
	for p in [math.Vec3{0, 0, 1}, math.Vec3{0, -1, 0}, math.Vec3{1, 0, 0}] {
		s.commands.spawn(mesh.Mesh3d{cube})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{material})
			.insert(transform.from_xyz(p.x, p.y, p.z))
	}
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.sphere(shape.Sphere{
		radius: 0.4
	}, mesh.SphereMeshOptions{
		sectors: 72
		stacks:  36
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color:           color.srgb(0.4, 0.4, 0.4)
			perceptual_roughness: 1
			reflectance:          0
		})})
		.insert(transform.Transform{})
		.insert(SphereMarker{})
	s.commands.spawn(light.DirectionalLight{ shadow_maps_enabled: true })
		.insert(transform.Transform{
			rotation: math.quat_from_euler(.zyx, 0, f32(stdmath.pi) * -0.15, f32(stdmath.pi) * -0.15)
			scale:    math.vec3_one
		})
}

struct SphereItem {
	_ ecs.With[SphereMarker]
mut:
	tf &transform.Transform
}

// Update moves the sphere and applies the keys (Bevy's `update`).
struct Update {
	clock ecs.Res[vtime.Time[vtime.Empty]]
	keys  ecs.Res[input.ButtonInput[input.KeyCode]]
	probe ecs.Res[Probe]
mut:
	commands ecs.Commands
	spheres  ecs.Query[SphereItem]
	ssao     ecs.Query[&pbr.ScreenSpaceAmbientOcclusion]
}

fn (mut s Update) run() ! {
	if sdl.interactive() {
		t := s.clock.get().elapsed_secs()
		for mut item in s.spheres.iter_mut() {
			item.tf.translation.y = f32(stdmath.sin(t / 1.7)) * 0.7
		}
	}
	k := s.keys.get()
	cam := s.probe.get().camera
	mut current := pbr.ScreenSpaceAmbientOcclusion{}
	mut has := false
	for c in s.ssao.iter() {
		current = *c
		has = true
	}
	mut next := ?pbr.ScreenSpaceAmbientOcclusion(none)
	levels := [pbr.ScreenSpaceAmbientOcclusionQualityLevel.low, .medium, .high, .ultra]
	for i, code in [input.KeyCode.digit2, .digit3, .digit4, .digit5] {
		if k.just_pressed(code) {
			next = pbr.ScreenSpaceAmbientOcclusion{
				...current
				quality_level: levels[i]
			}
		}
	}
	if k.just_pressed(.arrow_up) {
		next = pbr.ScreenSpaceAmbientOcclusion{
			...current
			constant_object_thickness: f32(stdmath.min(current.constant_object_thickness * 2, 4))
		}
	}
	if k.just_pressed(.arrow_down) {
		next = pbr.ScreenSpaceAmbientOcclusion{
			...current
			constant_object_thickness: f32(stdmath.max(current.constant_object_thickness * 0.5,
				0.0625))
		}
	}
	if k.just_pressed(.arrow_right) {
		next = pbr.ScreenSpaceAmbientOcclusion{
			...current
			radius: f32(stdmath.min(current.radius * 1.25, 8))
		}
	}
	if k.just_pressed(.arrow_left) {
		next = pbr.ScreenSpaceAmbientOcclusion{
			...current
			radius: f32(stdmath.max(current.radius * 0.8, 0.1))
		}
	}
	if n := next {
		s.commands.entity(cam).insert(n)
	}
	if k.just_pressed(.digit1) && has {
		s.commands.entity(cam).remove[pbr.ScreenSpaceAmbientOcclusion]()
	}
}

// SelfCheck captures SSAO on, then off.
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
		2 {
			s.probe.get_mut().compute = render.context().capabilities.has(.compute)
		}
		12 {
			s.commands.spawn(render.Screenshot{ path: capture_path('ssao_on') })
		}
		14 {
			s.commands.entity(cam).remove[pbr.ScreenSpaceAmbientOcclusion]()
		}
		22 {
			s.commands.spawn(render.Screenshot{ path: capture_path('ssao_off') })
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
	on := image.decode(os.read_bytes(capture_path('ssao_on'))!, .png, false)!
	off := image.decode(os.read_bytes(capture_path('ssao_off'))!, .png, false)!
	if on.width != off.width || on.height != off.height {
		return error('the captures differ in size')
	}
	mut darker := 0
	mut brighter := 0
	for y in 0 .. on.height {
		for x in 0 .. on.width {
			d := luma(off.pixel_rgba8(x, y)) - luma(on.pixel_rgba8(x, y))
			if d > 6 {
				darker++
			} else if d < -6 {
				brighter++
			}
		}
	}
	total := int(on.width * on.height)
	if darker < total / 200 || darker > total / 2 {
		return error('${darker} of ${total} pixels darkened, want the creases')
	}
	if brighter > darker / 20 {
		return error('${brighter} pixels brightened with SSAO')
	}
	println('ssao: ${darker} of ${total} pixels darkened')
}
