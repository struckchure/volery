// post_processing (Bevy's `examples/3d/post_processing.rs`): Bevy's built-in
// postprocessing stack, chromatic aberration, vignette and lens distortion,
// on an HDR camera with distance fog and a shadowed directional light.
// Bevy adjusts the effects with the arrow keys; this port renders the scene
// without them, then with Bevy's defaults, and checks the difference: the
// centre is untouched (every effect is the identity there), the corners are
// darkened by the vignette and the edges are displaced by the distortion.
// Simplified from Bevy: coloured spheres and cubes stand in for the
// TonemappingTest and FlightHelmet glTF scenes, there is no environment map
// (KTX2 waits for Phase 13) and no help text.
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
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.post_process
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

const capture_dir = 'build/post_processing'

struct Probe {
mut:
	camera ecs.Entity
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in ['plain', 'effects'] {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'post_processing'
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
	a.add_plugins(pbr.PbrPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('post_processing exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('post_processing: ${err}')
		exit(1)
	}
	println('POST_PROCESSING_PASS: chromatic aberration, vignette and lens distortion')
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
	// Bevy's camera, with the effects added once the plain frame is captured.
	cam := s.commands.spawn(camera.Camera3d{})
	cam.insert(render.Hdr{})
	cam.insert(transform.from_xyz(0.7, 0.7, 1.0).looking_at(math.Vec3{0, 0.3, 0}, math.vec3_y))
	cam.insert(environment.DistanceFog{
		color:   color.srgb_u8(43, 44, 47)
		falloff: .linear
		start:   1
		end:     8
	})
	s.probe.get_mut().camera = cam.id()
	// The scene: a floor and saturated colours (Bevy's tonemapping test scene).
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{3, 3}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.srgb(0.5, 0.5, 0.5)
		})})
	ball := meshes.add(mesh.sphere(shape.Sphere{ radius: 0.08 }, mesh.SphereMeshOptions{}))
	cube := meshes.add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{0.06, 0.06, 0.06}
	}))
	colors := [color.srgb(1, 0, 0), color.srgb(0, 1, 0), color.srgb(0, 0, 1), color.srgb(1, 1, 0),
		color.srgb(0, 1, 1), color.srgb(1, 0, 1), color.srgb(1, 1, 1)]
	for i, c in colors {
		x := -0.6 + f32(i) * 0.2
		m := materials.add(pbr.StandardMaterial{
			base_color:           c
			perceptual_roughness: 0.3
		})
		s.commands.spawn(mesh.Mesh3d{ball})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{m})
			.insert(transform.from_xyz(x, 0.08, 0))
		s.commands.spawn(mesh.Mesh3d{cube})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{m})
			.insert(transform.from_xyz(x, 0.06, -0.5))
	}
	// Bevy's light.
	s.commands.spawn(light.DirectionalLight{
		illuminance:         15000
		shadow_maps_enabled: true
	})
		.insert(transform.Transform{
			rotation: math.quat_from_euler(.zyx, 0, f32(stdmath.pi) * -0.15, f32(stdmath.pi) * -0.15)
		})
		.insert(light.CascadeShadowConfig{
			maximum_distance:        3
			first_cascade_far_bound: 0.9
		})
}

// Capture takes the plain frame, adds Bevy's default effects, and takes the
// processed frame.
struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	probe    ecs.Res[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	cam := s.probe.get().camera
	match s.frames.get().count {
		10 {
			s.commands.spawn(render.Screenshot{ path: capture_path('plain') })
		}
		12 {
			s.commands.entity(cam).insert(post_process.ChromaticAberration{})
			s.commands.entity(cam).insert(post_process.Vignette{})
			s.commands.entity(cam).insert(post_process.LensDistortion{})
		}
		20 {
			s.commands.spawn(render.Screenshot{ path: capture_path('effects') })
		}
		24 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

fn luma(p [4]u8) int {
	return (int(p[0]) * 2126 + int(p[1]) * 7152 + int(p[2]) * 722) / 10000
}

fn check() ! {
	plain := image.decode(os.read_bytes(capture_path('plain'))!, .png, false)!
	fx := image.decode(os.read_bytes(capture_path('effects'))!, .png, false)!
	w, h := plain.width, plain.height
	// Every effect is the identity at the centre.
	pc := plain.pixel_rgba8(w / 2, h / 2)
	fc := fx.pixel_rgba8(w / 2, h / 2)
	for i in 0 .. 3 {
		if stdmath.abs(int(pc[i]) - int(fc[i])) > 3 {
			return error('the centre changed: ${pc} -> ${fc}')
		}
	}
	// The default vignette (intensity 1, radius 0.75) blackens the corners.
	for corner in [[u32(2), 2], [w - 3, 2], [u32(2), h - 3], [w - 3, h - 3]] {
		p := plain.pixel_rgba8(corner[0], corner[1])
		f := fx.pixel_rgba8(corner[0], corner[1])
		if luma(f) > 4 || luma(p) < 20 {
			return error('corner ${corner}: ${p} -> ${f}, want a lit corner turned black')
		}
	}
	// Barrel distortion and aberration move most of the image away from the
	// centre; count the pixels in the vignette's clear disc that changed.
	mut changed := 0
	mut inside := 0
	for y in u32(0) .. h {
		for x in u32(0) .. w {
			dx := f32(x) - f32(w) / 2
			dy := f32(y) - f32(h) / 2
			if dx * dx + dy * dy > f32(h * h) / 16 {
				continue
			}
			inside++
			if stdmath.abs(luma(plain.pixel_rgba8(x, y)) - luma(fx.pixel_rgba8(x, y))) > 6 {
				changed++
			}
		}
	}
	if changed < inside / 50 {
		return error('only ${changed} of ${inside} central pixels changed')
	}
}
