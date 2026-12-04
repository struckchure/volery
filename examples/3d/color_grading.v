// color_grading (Bevy's `examples/3d/color_grading.rs`): an HDR camera's
// `ColorGrading`, global (exposure, temperature, tint, hue) and per section
// (shadows, midtones, highlights: saturation, contrast, gamma, gain, lift).
// Bevy edits the values with feathers number inputs; this port steps through
// a few of them on its own and checks each against the neutral frame:
// exposure +1 brightens, temperature +0.5 warms (red over blue), saturation 0
// in every section turns the colours grey, and midtone gain 2 brightens.
// Simplified from Bevy: coloured spheres and cubes stand in for the
// TonemappingTest and FlightHelmet glTF scenes, there is no environment map
// (KTX2 waits for Phase 13) and no UI.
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
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

const capture_dir = 'build/color_grading'

// steps are the gradings captured, in order, with their names.
const steps = ['neutral', 'exposure', 'temperature', 'desaturated', 'gain']

struct Probe {
mut:
	camera ecs.Entity
}

fn main() {
	os.mkdir_all(capture_dir) or { panic(err) }
	for name in steps {
		os.rm(capture_path(name)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'color_grading'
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
		eprintln('color_grading exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('color_grading: ${err}')
		exit(1)
	}
	println('COLOR_GRADING_PASS: exposure, temperature, saturation and gain')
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
	// Bevy's camera, with a default ColorGrading.
	cam := s.commands.spawn(camera.Camera3d{})
	cam.insert(render.Hdr{})
	cam.insert(render.ColorGrading{})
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

// grading returns the ColorGrading of step `i` (Bevy's UI would set these).
fn grading(i int) render.ColorGrading {
	mut g := render.ColorGrading{}
	match i {
		1 {
			g.global.exposure = 1
		}
		2 {
			g.global.temperature = 0.5
		}
		3 {
			g.shadows.saturation = 0
			g.midtones.saturation = 0
			g.highlights.saturation = 0
		}
		4 {
			g.midtones.gain = 2
		}
		else {}
	}
	return g
}

// Capture applies each step's grading and captures the frame eight frames
// later.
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
	n := int(s.frames.get().count)
	if n < 4 {
		return
	}
	i := (n - 4) / 10
	if i >= steps.len {
		s.exit.write(app.AppExit.success())
		return
	}
	tick := (n - 4) % 10
	if tick == 0 {
		s.commands.entity(s.probe.get().camera).insert(grading(i))
	} else if tick == 8 {
		s.commands.spawn(render.Screenshot{ path: capture_path(steps[i]) })
	}
}

struct Mean {
	r f64
	g f64
	b f64
	// chroma is the mean of max(r, g, b) - min(r, g, b).
	chroma f64
}

fn (m Mean) luma() f64 {
	return 0.2126 * m.r + 0.7152 * m.g + 0.0722 * m.b
}

fn mean(name string) !Mean {
	img := image.decode(os.read_bytes(capture_path(name))!, .png, false)!
	mut r, mut g, mut b, mut c := f64(0), f64(0), f64(0), f64(0)
	for y in u32(0) .. img.height {
		for x in u32(0) .. img.width {
			p := img.pixel_rgba8(x, y)
			r += p[0]
			g += p[1]
			b += p[2]
			c += stdmath.max(p[0], stdmath.max(p[1], p[2])) - stdmath.min(p[0], stdmath.min(p[1],
				p[2]))
		}
	}
	n := f64(img.width * img.height)
	return Mean{r / n, g / n, b / n, c / n}
}

fn check() ! {
	neutral := mean('neutral')!
	exposure := mean('exposure')!
	if exposure.luma() < neutral.luma() + 15 {
		return error('exposure +1: mean luma ${exposure.luma()}, neutral ${neutral.luma()}')
	}
	warm := mean('temperature')!
	if warm.r - warm.b < neutral.r - neutral.b + 5 {
		return error('temperature +0.5 is not warmer: ${warm}, neutral ${neutral}')
	}
	grey := mean('desaturated')!
	if grey.chroma > 3 || neutral.chroma < 8 {
		return error('saturation 0: chroma ${grey.chroma}, neutral ${neutral.chroma}')
	}
	gain := mean('gain')!
	if gain.luma() < neutral.luma() + 5 {
		return error('midtone gain 2: mean luma ${gain.luma()}, neutral ${neutral.luma()}')
	}
}
