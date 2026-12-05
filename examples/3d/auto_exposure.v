// auto_exposure (Bevy's `examples/3d/auto_exposure.rs`): auto exposure
// adjusts the brightness of the scene automatically (but not instantly),
// mimicking the human eye. The camera sits in a dimly lit box with a slot
// that looks out on a very bright sky, metered through Bevy's basic metering
// mask with Bevy's example compensation curve. Bevy rotates the camera and
// toggles the curve and the mask with the keyboard; this port looks at the
// bright slot, then turns to a dim wall, and checks that the exposure adapts
// both ways: the bright view darkens and the dim view brightens towards
// middle grey. Time advances by 1/60 s per frame, so runs are repeatable.
// Without compute shaders (macOS GL 4.1, GLES3, WebGL2), Volery runs auto
// exposure as raster passes (D15; Bevy has it off on WebGL2); it is off
// only where R32F targets cannot blend.
// Simplified from Bevy: a bright emissive panel stands in for the Pisa
// skybox (KTX2 waits for Phase 13); no mask overlay or help text.
import os
import time
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.curve
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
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
import volery.pkg.time as vtime

const capture_dir = 'build/auto_exposure'
const shots = ['bright_start', 'bright_adapted', 'dim_start', 'dim_adapted']

struct Probe {
mut:
	camera  ecs.Entity
	compute bool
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
				title:      'auto_exposure'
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
		.add_plugins(post_process.AutoExposurePlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
		.insert_resource(light.GlobalAmbientLight{
			color:      color.color_white
			brightness: 0
		})
		.insert_resource(Probe{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(SelfCheck{}))
	if a.run().is_error() {
		eprintln('auto_exposure exited with an application error')
		exit(1)
	}
	if sdl.interactive() || ci_recipe() {
		return
	}
	if !a.world().resource[Probe]().compute {
		println('AUTO_EXPOSURE_PASS: no compute or float blending on this device; auto exposure is off')
		return
	}
	check() or {
		eprintln('auto_exposure: ${err}')
		exit(1)
	}
	println('AUTO_EXPOSURE_PASS: the bright view darkens and the dim view brightens')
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
	curves    ecs.ResMut[asset.Assets[post_process.AutoExposureCompensationCurve]]
	server    ecs.Res[asset.AssetServer]
	probe     ecs.ResMut[Probe]
}

fn (mut s Setup) run() ! {
	metering_mask := s.server.get().load[image.Image]('textures/basic_metering_mask.png')
	points := [math.Vec2{-4, -2}, math.Vec2{0, 0}, math.Vec2{2, 0}, math.Vec2{4, 2}]
	spline := curve.linear_spline(points).to_curve()!
	compensation_curve := s.curves.get_mut().add(post_process.AutoExposureCompensationCurve.from_curve(spline)!)
	// The camera starts facing the slot (+Z) and later turns to a dim wall.
	cam := s.commands.spawn(camera.Camera3d{})
	cam.insert(transform.from_xyz(0, 0, -1).looking_at(math.vec3_zero, math.vec3_y))
	cam.insert(post_process.AutoExposure{
		metering_mask:      metering_mask
		compensation_curve: compensation_curve
	})
	s.probe.get_mut().camera = cam.id()
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	plane := meshes.add(mesh.plane(shape.Plane3d{
		normal:    math.dir3_neg_z
		half_size: math.Vec2{2.0, 0.5}
	}, mesh.PlaneMeshOptions{}))
	// Build a dimly lit box around the camera, with a slot to see the bright
	// sky.
	for level in -1 .. 2 {
		for side in [math.vec3_neg_x, math.vec3_x, math.vec3_neg_z, math.vec3_z] {
			if level == 0 && side == math.vec3_z {
				continue
			}
			height := math.vec3_y.mul_scalar(f32(level))
			m := materials.add(pbr.StandardMaterial{
				base_color: color.srgb(0.5 + side.x * 0.5, 0.75 - f32(level) * 0.25, 0.5 +
					side.z * 0.5)
			})
			s.commands.spawn(mesh.Mesh3d{plane})
				.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{m})
				.insert(transform.from_translation(side.mul_scalar(2.0) + height).looking_at(height,
					math.vec3_y))
		}
	}
	// The sky seen through the slot, standing in for Bevy's skybox (the Pisa
	// map at `light_consts::lux::DIRECT_SUNLIGHT` brightness): a few stops
	// above middle grey through the camera's default exposure.
	sky := materials.add(pbr.StandardMaterial{
		base_color: color.color_black
		emissive:   color.LinearRgba{4000, 5000, 6000, 1}
	})
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.plane(shape.Plane3d{
		normal:    math.dir3_neg_z
		half_size: math.Vec2{8, 8}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{sky})
		.insert(transform.from_xyz(0, 0, 6))
	s.commands.spawn(light.PointLight{
		intensity: 2000.0
	})
		.insert(transform.from_xyz(0, 0, 0))
}

// SelfCheck captures the bright slot before and after adapting, turns to a
// dim wall, and captures it before and after adapting.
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
			caps := render.context().capabilities
			s.probe.get_mut().compute = caps.has(.compute) || caps.has(.float32_blend)
			s.commands.spawn(render.Screenshot{ path: capture_path('bright_start') })
		}
		240 {
			s.commands.spawn(render.Screenshot{ path: capture_path('bright_adapted') })
		}
		242 {
			s.commands.entity(cam).insert(transform.from_xyz(1, 0, 0).looking_at(math.vec3_zero,
				math.vec3_y))
		}
		246 {
			s.commands.spawn(render.Screenshot{ path: capture_path('dim_start') })
		}
		900 {
			s.commands.spawn(render.Screenshot{ path: capture_path('dim_adapted') })
		}
		904 {
			s.exit.write(app.AppExit.success())
		}
		else {}
	}
}

// mean_luma is the mean luma of a capture's rows from `top` to `bottom`
// (fractions of the height).
fn mean_luma(name string, top f64, bottom f64) !f64 {
	img := image.decode(os.read_bytes(capture_path(name))!, .png, false)!
	mut sum := f64(0)
	y0 := u32(top * f64(img.height))
	y1 := u32(bottom * f64(img.height))
	for y in y0 .. y1 {
		for x in u32(0) .. img.width {
			p := img.pixel_rgba8(x, y)
			sum += (f64(p[0]) * 0.2126 + f64(p[1]) * 0.7152 + f64(p[2]) * 0.0722)
		}
	}
	return sum / f64(img.width * (y1 - y0))
}

fn check() ! {
	// The slot fills the middle third of the bright view.
	slot_start := mean_luma('bright_start', 0.4, 0.6)!
	slot_adapted := mean_luma('bright_adapted', 0.4, 0.6)!
	dim_start := mean_luma('dim_start', 0, 1)!
	dim_adapted := mean_luma('dim_adapted', 0, 1)!
	println('auto_exposure: sky ${slot_start:.1f} -> ${slot_adapted:.1f}, dim wall ${dim_start:.1f} -> ${dim_adapted:.1f}')
	if slot_adapted > slot_start - 30 {
		return error('the bright sky did not darken: ${slot_start:.1f} -> ${slot_adapted:.1f}')
	}
	if dim_adapted < dim_start * 2 {
		return error('the dim view did not brighten: ${dim_start:.1f} -> ${dim_adapted:.1f}')
	}
	if dim_adapted < 30 || dim_adapted > 220 {
		return error('the adapted dim view is not near middle grey: ${dim_adapted:.1f}')
	}
}
