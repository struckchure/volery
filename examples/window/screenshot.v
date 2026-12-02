// screenshot: Space saves the window to screenshot-<n>.png (Bevy's
// window/screenshot), over a small lit scene. Bounded run: it presses
// Space twice through the input resource and checks two numbered,
// window-sized PNGs appear and show the scene.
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

fn shot_path(n int) string {
	return 'build/screenshot-${n}.png'
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	for n in 0 .. 2 {
		os.rm(shot_path(n)) or {}
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'screenshot: press Space'
				resolution:   window.WindowResolution.new(480, 320)
				present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
					.immediate
				} else {
					.auto_vsync
				}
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
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.chain([ecs.system(PressSpace{}), ecs.system(ScreenshotOnSpace{})]))
	if a.run().is_error() {
		eprintln('screenshot exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('screenshot: ${err}')
		exit(1)
	}
	println('SCREENSHOT_PASS: two numbered window captures')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{
			x: 2.5
			y: 2.5
		}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.3, 0.5, 0.3)
		})})
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.8, 0.7, 0.6)
		})})
		.insert(transform.from_xyz(0, 0.5, 0))
	s.commands.spawn(light.PointLight{ shadow_maps_enabled: true })
		.insert(transform.from_xyz(4, 8, 4))
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-2, 2.5, 5).looking_at(math.Vec3{}, math.vec3_y))
}

// PressSpace stands in for the user in a bounded run: Space goes down on
// frames 6 and 14 and up the frame after. It runs just before
// ScreenshotOnSpace; the input systems clear `just_pressed` next frame.
struct PressSpace {
mut:
	keys   ecs.ResMut[input.ButtonInput[input.KeyCode]]
	frames ecs.Res[app.FrameCount]
	exit   ecs.MessageWriter[app.AppExit]
}

fn (mut s PressSpace) run() ! {
	if sdl.interactive() {
		return
	}
	n := s.frames.get().count
	mut keys := s.keys.get_mut()
	if n in [u32(6), 14] {
		keys.press(.space)
	} else if n in [u32(7), 15] {
		keys.release(.space)
	}
	if n >= 22 {
		s.exit.write(app.AppExit.success())
	}
}

// ScreenshotOnSpace is Bevy's screenshot_on_spacebar.
struct ScreenshotOnSpace {
mut:
	commands ecs.Commands
	keys     ecs.Res[input.ButtonInput[input.KeyCode]]
	counter  int
}

fn (mut s ScreenshotOnSpace) run() ! {
	if s.keys.get().just_pressed(.space) {
		s.commands.spawn(render.Screenshot{ path: shot_path(s.counter) })
		s.counter++
	}
}

fn check() ! {
	for n in 0 .. 2 {
		img := image.decode(os.read_bytes(shot_path(n))!, .png, false)!
		if img.width * 2 != img.height * 3 || img.width < 480 {
			return error('${shot_path(n)}: ${img.width}x${img.height}, want the 480x320 window')
		}
		// The cube is in the middle; the clear colour is at the top corner.
		mid := img.pixel_rgba8(img.width / 2, img.height / 2)
		corner := img.pixel_rgba8(2, 2)
		if mid == corner {
			return error('${shot_path(n)}: the scene is missing')
		}
	}
	if os.exists(shot_path(2)) {
		return error('a third screenshot appeared from two presses')
	}
}
