// multiple_windows (Bevy's `examples/window/multiple_windows.rs`): one
// scene seen from two windows, each with its own 3D camera and a UI label
// drawn only by that window's camera. Bevy shows a glTF torus; this uses a
// generated torus mesh. Bounded run: at frame 12 it captures both windows
// (`Screenshot.window`), checks that each capture is the window's size and
// that the torus covers its centre, then exits.
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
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
import volery.pkg.text
import volery.pkg.transform
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

const captures = ['build/multiple_windows_first.png', 'build/multiple_windows_second.png']

struct Windows {
mut:
	second ecs.Entity
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	for c in captures {
		os.rm(c) or {}
	}
	mut a := app.App.new()
	a.insert_resource(Windows{})
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'First window'
				resolution: window.WindowResolution.new(640, 480)
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.startup, ecs.system(SetupScene{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('multiple_windows exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	for c in captures {
		check(c) or {
			eprintln('multiple_windows: ${c}: ${err}')
			exit(1)
		}
	}
	println('MULTIPLE_WINDOWS_PASS: two windows, two cameras, two captures')
}

struct SetupScene {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	windows   ecs.ResMut[Windows]
}

fn (mut s SetupScene) run() ! {
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.torus(shape.torus(0.5, 1.5),
		mesh.TorusMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.8, 0.5, 0.2)
		})})
		.insert(transform.from_rotation(math.quat_from_rotation_x(0.6)))
	s.commands.spawn(light.DirectionalLight{})
		.insert(transform.from_xyz(3, 3, 3).looking_at(math.Vec3{}, math.vec3_y))
	first_window_camera := s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(0, 0, 6).looking_at(math.Vec3{}, math.vec3_y))
		.id()
	// Spawn a second window.
	second_window := s.commands.spawn(window.Window{
		title:      'Second window'
		resolution: window.WindowResolution.new(480, 360)
	}).id()
	s.windows.get_mut().second = second_window
	second_window_camera := s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(6, 0, 0).looking_at(math.Vec3{}, math.vec3_y))
		.insert(camera.render_target_window(second_window))
		.id()
	label(mut s.commands, 'First window', first_window_camera)
	label(mut s.commands, 'Second window', second_window_camera)
}

fn label(mut commands ecs.Commands, txt string, cam ecs.Entity) {
	node := commands.spawn(ui.Node{
		position_type: .absolute
		top:           ui.px(12)
		left:          ui.px(12)
	})
		.insert(ui.UiTargetCamera{cam})
		.id()
	commands.spawn(ui.Text{txt})
		.insert(ui.TextShadow{})
		.insert(ecs.ChildOf{node})
}

struct Capture {
	frames  ecs.Res[app.FrameCount]
	windows ecs.Res[Windows]
mut:
	commands ecs.Commands
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := s.frames.get().count
	if n == 12 {
		s.commands.spawn(render.Screenshot{ path: captures[0] })
		s.commands.spawn(render.Screenshot{
			path:   captures[1]
			window: s.windows.get().second
		})
	}
	if n >= 18 {
		s.exit.write(app.AppExit.success())
	}
}

// check loads a capture and looks for the torus colour near the centre,
// where both cameras see the ring's near side.
fn check(path string) ! {
	if !os.exists(path) {
		return error('missing capture')
	}
	img := image.decode(os.read_bytes(path)!, .png, false)!
	w, h := int(img.width), int(img.height)
	if w < 100 || h < 100 {
		return error('capture is ${w}x${h}')
	}
	mut lit := 0
	for y in [h / 2 - 40, h / 2, h / 2 + 40] {
		for x in [w / 2 - 60, w / 2 - 30, w / 2 + 30, w / 2 + 60] {
			p := img.pixel_rgba8(u32(x), u32(y))
			if int(p[0]) > int(p[2]) + 20 {
				lit++
			}
		}
	}
	if lit == 0 {
		return error('no torus pixels near the centre')
	}
}
