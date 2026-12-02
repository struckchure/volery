// split_screen: four cameras draw the same scene into the four quarters of
// one window, each from its own side (after Bevy's 3d/split_screen). Each
// camera clears its viewport with its own colour; viewports follow the
// window size. Bounded run: it checks every quarter shows its own clear
// colour at the corner and the lit scene in the middle.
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

const capture = 'build/split_screen.png'

// clears are the four cameras' clear colours (sRGB 0–255), in viewport
// order: top left, top right, bottom left, bottom right.
const clears = [[u8(90), 20, 20], [u8(20), 90, 20], [u8(20), 20, 90], [u8(90), 90, 20]]

// Quarter marks a camera with its quarter of the window.
struct Quarter {
	index int
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'split_screen'
				resolution:   window.WindowResolution.new(640, 480)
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
		.add_systems(app.update, ecs.chain([ecs.system(SetViewports{}), ecs.system(Capture{})]))
	if a.run().is_error() {
		eprintln('split_screen exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('split_screen: ${err}')
		exit(1)
	}
	println('SPLIT_SCREEN_PASS: four viewports')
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
			x: 5
			y: 5
		}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb(0.3, 0.5, 0.3)
		})})
	cube := s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))
	for i, tint in [color.srgb(0.9, 0.3, 0.2), color.srgb(0.2, 0.4, 0.9), color.srgb(0.9, 0.8, 0.2)] {
		s.commands.spawn(mesh.Mesh3d{cube})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
				base_color: tint
			})})
			.insert(transform.from_xyz(f32(i - 1) * 1.6, 0.5, 0))
	}
	s.commands.spawn(light.DirectionalLight{ illuminance: 8000, shadow_maps_enabled: true })
		.insert(transform.from_xyz(3, 6, 2).looking_at(math.Vec3{}, math.vec3_y))
	for i in 0 .. 4 {
		angle := f32(i) * f32(stdmath.pi) / 2 + f32(stdmath.pi) / 4
		eye := math.Vec3{8 * f32(stdmath.sin(angle)), 5, 8 * f32(stdmath.cos(angle))}
		c := clears[i]
		s.commands.spawn(camera.Camera3d{})
			.insert(transform.from_translation(eye).looking_at(math.Vec3{}, math.vec3_y))
			.insert(camera.Camera{
				order:       i
				clear_color: camera.clear_custom(color.srgb_u8(c[0], c[1], c[2]))
			})
			.insert(render.Tonemapping.none)
			.insert(Quarter{i})
	}
}

struct Viewed {
	quarter &Quarter
mut:
	cam &camera.Camera
}

struct PrimaryWin {
	win &window.Window
}

struct SetViewports {
mut:
	windows ecs.Query[PrimaryWin]
	cams    ecs.Query[Viewed]
}

// run gives each camera its quarter of the window (Bevy's set_camera_viewports).
fn (mut s SetViewports) run() ! {
	win := s.windows.single()!.win
	half := math.UVec2{win.physical_width() / 2, win.physical_height() / 2}
	for mut v in s.cams.iter_mut() {
		v.cam.viewport = camera.Viewport{
			physical_position: math.UVec2{u32(v.quarter.index % 2) * half.x, u32(v.quarter.index / 2) * half.y}
			physical_size:     half
		}
	}
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := s.frames.get().count
	if n == 10 {
		if render.context().views.len != 4 {
			return error('expected four views, got ${render.context().views.len}')
		}
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= 16 {
		s.exit.write(app.AppExit.success())
	}
}

fn close(p [4]u8, rgb []u8) bool {
	for c in 0 .. 3 {
		if stdmath.abs(int(p[c]) - int(rgb[c])) > 6 {
			return false
		}
	}
	return true
}

fn check() ! {
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	hw := img.width / 2
	hh := img.height / 2
	for i in 0 .. 4 {
		x0 := u32(i % 2) * hw
		y0 := u32(i / 2) * hh
		corner := img.pixel_rgba8(x0 + 4, y0 + 4)
		if !close(corner, clears[i]) {
			return error('quarter ${i}: corner ${corner}, want its clear colour ${clears[i]}')
		}
		mid := img.pixel_rgba8(x0 + hw / 2, y0 + hh / 2)
		if close(mid, clears[i]) {
			return error('quarter ${i}: the scene is missing from the middle')
		}
	}
}
