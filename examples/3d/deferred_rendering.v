// deferred_rendering (Bevy's `examples/3d/deferred_rendering.rs`, much
// simplified): StandardMaterial objects rendered deferred (a G-buffer from
// the prepass, lit by a fullscreen pass) under a shadowed sun. Bevy's
// example adds a helmet model, parallax and fog and switches settings with
// keys; this port keeps the plain scene and checks the deferred path
// against the forward one: it captures the scene deferred, removes
// `DeferredPrepass`, captures it forward, and compares the two.
//
// The render debug overlay (Bevy's `RenderDebugOverlayPlugin`, in Bevy's
// `DefaultPlugins` with its `dev` feature) is on with its keybindings: F1
// cycles depth, normals and the G-buffer views, F2 the opacity. The
// self-check also captures the normals decoded from the G-buffer and checks
// the floor's.
import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.dev_tools.ci_testing
import volery.pkg.dev_tools.render_debug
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

const capture_dir = 'build/deferred_rendering'

struct Probe {
mut:
	camera ?ecs.Entity
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in ['deferred', 'normals', 'forward'] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'deferred_rendering'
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
		.add_plugins(render_debug.RenderDebugOverlayPlugin{})
		.insert_resource(render_debug.RenderDebugOverlayKeybindings{ enable_keybindings: true })
		.insert_resource(pbr.DefaultOpaqueRendererMethod{ method: .deferred })
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('deferred_rendering exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('deferred_rendering: ${err}')
		exit(1)
	}
	println('DEFERRED_RENDERING_PASS: deferred matches forward, G-buffer normals shown')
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
		.insert(transform.from_xyz(0.7, 0.7, 1.0).looking_at(math.Vec3{0, 0.3, 0}, math.vec3_y))
		.insert(render.Msaa.off)
		.insert(environment.DepthPrepass{})
		.insert(environment.DeferredPrepass{})
	s.probe.get_mut().camera = cam.id()
	s.commands.spawn(light.DirectionalLight{
		illuminance:         15_000
		shadow_maps_enabled: true
	})
		.insert(transform.from_rotation(math.quat_from_euler(.zyx, 0, f32(stdmath.pi) * -0.15,
			f32(stdmath.pi) * -0.15)))
	// floor
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{5, 5}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color:           color.srgb(0.1, 0.2, 0.1)
			perceptual_roughness: 0.9
		})})
	// rough red, smooth metal and emissive spheres, and a cube
	sphere := s.meshes.get_mut().add(mesh.sphere(shape.Sphere{ radius: 0.1 }, mesh.SphereMeshOptions{}))
	for i, m in [
		pbr.StandardMaterial{
			base_color:           color.srgb(0.8, 0.1, 0.1)
			perceptual_roughness: 0.8
		},
		pbr.StandardMaterial{
			base_color:           color.srgb(0.9, 0.9, 0.9)
			metallic:             1
			perceptual_roughness: 0.2
		},
		pbr.StandardMaterial{
			base_color: color.srgb(0.1, 0.1, 0.1)
			emissive:   color.LinearRgba{4, 2, 0.5, 1}
		},
	] {
		s.commands.spawn(mesh.Mesh3d{sphere})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(m)})
			.insert(transform.from_xyz(-0.25 + f32(i) * 0.25, 0.1, 0))
	}
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{0.1, 0.1, 0.1}
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.2, 0.3, 0.9)
		})})
		.insert(transform.from_xyz(0.15, 0.1, -0.35))
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	probe    ecs.Res[Probe]
	exit     ecs.MessageWriter[app.AppExit]
	overlay  ecs.MessageWriter[render_debug.RenderDebugOverlayEvent]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	match s.frames.get().count {
		10 {
			s.commands.spawn(render.Screenshot{ path: capture_path('deferred') })
		}
		11 {
			// F1 twice: depth, then normals (from the G-buffer).
			s.overlay.write(.cycle_mode)
			s.overlay.write(.cycle_mode)
		}
		14 {
			s.commands.spawn(render.Screenshot{ path: capture_path('normals') })
		}
		16 {
			cam := s.probe.get().camera or { return }
			s.commands.entity(cam).insert(render_debug.RenderDebugOverlay{})
			s.commands.entity(cam).remove[environment.DeferredPrepass]()
		}
		24 {
			s.commands.spawn(render.Screenshot{ path: capture_path('forward') })
		}
		28 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

// check compares the deferred capture with the forward one: the G-buffer
// keeps 8-bit colour and roughness and 12-bit normals, so a few levels of
// difference are expected, nothing more.
fn check() ! {
	deferred := image.decode(os.read_bytes(capture_path('deferred'))!, .png, false)!
	forward := image.decode(os.read_bytes(capture_path('forward'))!, .png, false)!
	if deferred.width != forward.width || deferred.height != forward.height {
		return error('captures differ in size')
	}
	mut sum := i64(0)
	mut large := 0
	mut lit := 0
	for y in 0 .. deferred.height {
		for x in 0 .. deferred.width {
			d := deferred.pixel_rgba8(x, y)
			f := forward.pixel_rgba8(x, y)
			mut worst := 0
			for c in 0 .. 3 {
				delta := stdmath.abs(int(d[c]) - int(f[c]))
				sum += delta
				if delta > worst {
					worst = delta
				}
			}
			if worst > 16 {
				large++
			}
			if int(d[0]) + int(d[1]) + int(d[2]) > 60 {
				lit++
			}
		}
	}
	total := int(deferred.width * deferred.height)
	mean := f64(sum) / f64(total * 3)
	if lit < total / 10 {
		return error('the deferred capture is mostly dark (${lit} of ${total} lit pixels)')
	}
	if mean > 2.0 || large > total / 1000 {
		return error('deferred differs from forward: mean ${mean:.2} levels, ${large} of ${total} pixels over 16')
	}
	check_normals(deferred)!
}

// check_normals checks the overlay's normals: the floor near the camera
// faces +Y, shown as linear (0.5, 1, 0.5) (sRGB 188, 255, 188), and the
// spheres and cube add other directions; the overlay covers the scene.
fn check_normals(scene image.Image) ! {
	normals := image.decode(os.read_bytes(capture_path('normals'))!, .png, false)!
	mut floor := 0
	mut probes := 0
	for y in normals.height - 40 .. normals.height - 10 {
		for x in normals.width / 2 - 40 .. normals.width / 2 + 40 {
			p := normals.pixel_rgba8(x, y)
			probes++
			if stdmath.abs(int(p[0]) - 188) <= 3 && p[1] >= 252 && stdmath.abs(int(p[2]) - 188) <= 3 {
				floor++
			}
		}
	}
	if floor < probes * 95 / 100 {
		return error('normals: ${floor} of ${probes} floor pixels show +Y')
	}
	mut other := 0
	mut changed := 0
	for y in 0 .. normals.height {
		for x in 0 .. normals.width {
			p := normals.pixel_rgba8(x, y)
			s := scene.pixel_rgba8(x, y)
			if p[1] < 230 {
				other++
			}
			if stdmath.abs(int(p[1]) - int(s[1])) > 32 {
				changed++
			}
		}
	}
	total := int(normals.width * normals.height)
	if other < 2000 {
		return error('normals: only ${other} pixels face away from +Y')
	}
	if changed < total / 2 {
		return error('normals: the overlay changed only ${changed} of ${total} pixels')
	}
}
