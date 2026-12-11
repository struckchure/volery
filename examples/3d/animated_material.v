// animated_material: animating material properties (Bevy's
// 3d/animated_material). Nine cubes, each with its own `StandardMaterial`
// whose base colour is an HSL colour, hues a golden angle apart; a system
// turns every hue by 100 degrees a second. Bevy lights them with the Pisa
// environment maps, which are not in this repository: a generated neutral
// environment (white above, grey around and below) stands in.
// Bounded run (time steps of 1/60 s): it captures at two frames 30 steps
// apart and checks that every material's hue turned by 50 degrees and
// that each cube's top shows its material's hue in both captures.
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
const capture_frames = [20, 50]
const golden_angle = f32(137.50777)

fn capture_path(i int) string {
	return 'build/animated_material_${i}.png'
}

// Cube is one cube at a capture: its material's hue and where its top's
// centre projects.
struct Cube {
	hue f32
	top math.Vec2
}

struct Probe {
mut:
	shots [][]Cube
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	for i in 0 .. capture_frames.len {
		os.rm(capture_path(i)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'animated_material'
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
	}
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(AnimateMaterials{}))
		.add_systems(app.update, ecs.system(Capture{}).after(ecs.system_set[AnimateMaterials]()))
	if a.run().is_error() {
		eprintln('animated_material exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('animated_material: ${err}')
		exit(1)
	}
	println('ANIMATED_MATERIAL_PASS: every cube hue turned 100 degrees a second, on screen too')
}

// environment_map is a small generated cube map standing in for Bevy's
// Pisa maps, neutral so it keeps the cubes' hues: faces +X, -X, +Y, -Y,
// +Z, -Z.
fn environment_map() environment.EnvironmentMap {
	faces := [f32(0.4), 0.4, 1, 0.15, 0.4, 0.4]
	mut data := []f32{cap: 4 * 4 * 24}
	for c in faces {
		for _ in 0 .. 16 {
			data << [c, c, c, f32(1)]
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

struct Setup {
mut:
	commands     ecs.Commands
	meshes       ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials    ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	environments ecs.ResMut[asset.Assets[environment.EnvironmentMap]]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(3, 1, 3).looking_at(math.Vec3{0, -0.5, 0}, math.vec3_y))
		.insert(environment.EnvironmentMapLight{
			environment_map: s.environments.get_mut().add(environment_map())
			intensity:       2000
		})

	cube := s.meshes.get_mut().add(mesh.cuboid(shape.cuboid(0.5, 0.5, 0.5)))

	mut hsla := color.Hsla{0, 1, 0.5, 1}
	for x in -1 .. 2 {
		for z in -1 .. 2 {
			s.commands.spawn(mesh.Mesh3d{cube})
				.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial.from_color(color.Color(hsla)))})
				.insert(transform.from_translation(math.Vec3{x, 0, z}))
			hsla = hsla.rotate_hue(golden_angle)
		}
	}
}

struct MaterialItem {
	material &pbr.MeshMaterial3d[pbr.StandardMaterial]
}

struct AnimateMaterials {
	time ecs.Res[vtime.Time[vtime.Virtual]]
mut:
	material_handles ecs.Query[MaterialItem]
	materials        ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s AnimateMaterials) run() ! {
	dt := s.time.get().delta_secs()
	mut materials := s.materials.get_mut()
	for item in s.material_handles.iter() {
		mut material := materials.get_mut(item.material.handle.id) or { continue }
		if material.base_color is color.Hsla {
			material.base_color = color.Color(material.base_color.rotate_hue(dt * 100))
		}
	}
}

struct CameraItem {
	cam &camera.Camera
	gt  &transform.GlobalTransform
}

struct CubeItem {
	material &pbr.MeshMaterial3d[pbr.StandardMaterial]
	gt       &transform.GlobalTransform
}

struct Capture {
	frames ecs.Res[app.FrameCount]
mut:
	commands  ecs.Commands
	cameras   ecs.Query[CameraItem]
	cubes     ecs.Query[CubeItem]
	materials ecs.Res[asset.Assets[pbr.StandardMaterial]]
	probe     ecs.ResMut[Probe]
	exit      ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	i := capture_frames.index(n)
	if i >= 0 {
		c := s.cameras.single()!
		materials := s.materials.get()
		mut cubes := []Cube{}
		for item in s.cubes.iter() {
			material := materials.get(item.material.handle.id) or { continue }
			cubes << Cube{
				hue: material.base_color.to_hsla().hue
				top: c.cam.world_to_viewport(c.gt, item.gt.translation() + math.Vec3{0, 0.25, 0})!
			}
		}
		s.probe.get_mut().shots << cubes
		s.commands.spawn(render.Screenshot{ path: capture_path(i) })
	}
	if n >= capture_frames.last() + 6 {
		s.exit.write(app.AppExit.success())
	}
}

// hue_distance is the angle between two hues, in [0, 180].
fn hue_distance(a f32, b f32) f32 {
	d := stdmath.fmod(stdmath.abs(a - b), 360)
	return if d > 180 { 360 - d } else { d }
}

fn check(p &Probe) ! {
	if p.shots.len != 2 || p.shots[0].len != 9 || p.shots[1].len != 9 {
		return error('captures ${p.shots.map(it.len)}, want two of nine cubes')
	}
	for i in 0 .. 2 {
		img := image.decode(os.read_bytes(capture_path(i))!, .png, false)!
		sf := f32(img.width) / win_w
		for k, cube in p.shots[i] {
			if i == 1 {
				// 30 steps of 1/60 s at 100 degrees a second.
				turned := stdmath.fmod(cube.hue - p.shots[0][k].hue + 360, 360)
				if stdmath.abs(turned - 50) > 0.5 {
					return error('cube ${k}: the hue turned ${turned} degrees, want 50')
				}
			}
			px := img.pixel_rgba8(u32(cube.top.x * sf), u32(cube.top.y * sf))
			got := color.Color(color.Srgba{f32(px[0]) / 255, f32(px[1]) / 255, f32(px[2]) / 255, 1}).to_hsla()
			if hue_distance(got.hue, cube.hue) > 20 || got.saturation < 0.3 {
				return error('capture ${i}, cube ${k}: the top is ${px} (hue ${got.hue}), want hue ${cube.hue}')
			}
		}
	}
}
