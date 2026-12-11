// wireframe_2d: wireframes on 2D meshes (Bevy's 2d/wireframe_2d). A black
// triangle that never has a wireframe (`NoWireframe2d`), a black rectangle
// that follows the global setting, and a black circle that always has one,
// in its own colour (`Wireframe2d`, `Wireframe2dColor`). Bevy changes the
// settings with Feathers radio buttons; here keys do, and print the change:
//   1  global wireframe on / off
//   2  global colour red / white
//   3  circle wireframe colour red / green
// Bounded run: it captures the start (global on and white, circle green),
// then presses 1 (global off), then 1 and 2 (global on, red), then 3 (circle
// red), capturing after each, and checks the wireframe colours on each shape.
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.basic
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.sprite_render
import volery.pkg.transform
import volery.pkg.window

const win_w = 1280
const win_h = 720
// The bounded run: the frames to capture, and the keys pressed before them.
const capture_frames = [20, 32, 44, 56]
const presses = {
	24: [input.KeyCode.digit1] // global off, captured at 32
	36: [input.KeyCode.digit1, .digit2] // global on and red, captured at 44
	48: [input.KeyCode.digit3] // circle red, captured at 56
}

fn capture_path(i int) string {
	return 'build/wireframe_2d_${i}.png'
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
				title:      'wireframe_2d'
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
	a.add_plugins(sprite_render.ColorMaterialPlugin{})
		.add_plugins(
		// You need to add this plugin to enable wireframe rendering
		sprite_render.Wireframe2dPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	// Wireframes can be configured with this resource. This can be changed at runtime.
	a.insert_resource(sprite_render.Wireframe2dConfig{
		// The global wireframe config enables drawing of wireframes on every mesh,
		// except those with `NoWireframe2d`. Meshes with `Wireframe2d` will always have a wireframe,
		// regardless of the global configuration.
		global:        true
		// Controls the default color of all wireframes. Used as the default color for global wireframes.
		// Can be changed per mesh using the `Wireframe2dColor` component.
		default_color: color.Color(basic.white)
	})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.pre_update, ecs.system(PressKeys{}))
		.add_systems(app.update, ecs.system(UpdateSettings{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('wireframe_2d exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('wireframe_2d: ${err}')
		exit(1)
	}
	println('WIREFRAME_2D_PASS: never on the triangle, global on the rectangle, always on the circle, colours follow the settings')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[sprite_render.ColorMaterial]]
}

fn (mut s Setup) run() ! {
	black := s.materials.get_mut().add(sprite_render.ColorMaterial.from_color(color.color_black))
	// Triangle: Never renders a wireframe
	s.commands.spawn(mesh.Mesh2d{s.meshes.get_mut().add(mesh.triangle2d(shape.triangle2d(math.Vec2{0, 50},
		math.Vec2{-50, -50}, math.Vec2{50, -50})))})
		.insert(sprite_render.MeshMaterial2d{black})
		.insert(transform.Transform{
			translation: math.Vec3{-150, 0, 0}
		})
		.insert(sprite_render.NoWireframe2d{})
	// Rectangle: Follows global wireframe setting
	s.commands.spawn(mesh.Mesh2d{s.meshes.get_mut().add(mesh.rectangle(shape.rectangle(100,
		100)))})
		.insert(sprite_render.MeshMaterial2d{black})
		.insert(transform.Transform{})
	// Circle: Always renders a wireframe
	s.commands.spawn(mesh.Mesh2d{s.meshes.get_mut().add(mesh.circle(shape.circle(50)))})
		.insert(sprite_render.MeshMaterial2d{black})
		.insert(transform.Transform{
			translation: math.Vec3{150, 0, 0}
		})
		.insert(sprite_render.Wireframe2d{})
		.insert(
		// This lets you configure the wireframe color of this entity.
		// If not set, this will use the color in `WireframeConfig`
		sprite_render.Wireframe2dColor{
			color: color.Color(basic.green)
		})

	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)
	println('Keys: 1 toggles the global wireframe, 2 the global colour (red / white), 3 the circle colour (red / green)')
}

struct CircleColor {
mut:
	color &sprite_render.Wireframe2dColor
}

// UpdateSettings lets you toggle various wireframe settings (Bevy's
// `update_radio_button`, driven by keys).
struct UpdateSettings {
	keyboard ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	config           ecs.ResMut[sprite_render.Wireframe2dConfig]
	wireframe_colors ecs.Query[CircleColor]
}

fn (mut s UpdateSettings) run() ! {
	keys := s.keyboard.get()
	mut config := s.config.get_mut()
	// Toggle showing a wireframe on all meshes
	if keys.just_pressed(.digit1) {
		config.global = !config.global
		println('Global wireframe: ${if config.global { 'ON' } else { 'OFF' }}')
	}
	// Change the global wireframe color
	if keys.just_pressed(.digit2) {
		red := color.Color(basic.red)
		config.default_color = if config.default_color == red {
			color.Color(basic.white)
		} else {
			red
		}
		println('Global color: ${if config.default_color == red { 'RED' } else { 'WHITE' }}')
	}
	// Change the color of the circle wireframe
	if keys.just_pressed(.digit3) {
		for mut c in s.wireframe_colors.iter_mut() {
			red := color.Color(basic.red)
			c.color.color = if c.color.color == red { color.Color(basic.green) } else { red }
			println('Circle wireframe: ${if c.color.color == red { 'RED' } else { 'GREEN' }}')
		}
	}
}

// PressKeys presses the bounded run's keys, each for one frame.
struct PressKeys {
	frames ecs.Res[app.FrameCount]
mut:
	keys ecs.ResMut[input.ButtonInput[input.KeyCode]]
}

fn (mut s PressKeys) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	for key in presses[n] or { [] } {
		s.keys.get_mut().press(key)
	}
	for key in presses[n - 1] or { [] } {
		s.keys.get_mut().release(key)
	}
}

struct Capture {
	frames ecs.Res[app.FrameCount]
mut:
	commands ecs.Commands
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	i := capture_frames.index(n)
	if i >= 0 {
		s.commands.spawn(render.Screenshot{ path: capture_path(i) })
	}
	if n >= capture_frames.last() + 6 {
		s.exit.write(app.AppExit.success())
	}
}

enum Line {
	white
	red
	green
}

// count returns the white, red and green pixels in the square of half size
// 55 around a world position (Camera2d at the origin).
fn count(img &image.Image, cx f32, cy f32) map[Line]int {
	mut out := map[Line]int{}
	sx := f32(img.width) / win_w
	sy := f32(img.height) / win_h
	for y := cy - 55; y <= cy + 55; y += 0.5 {
		for x := cx - 55; x <= cx + 55; x += 0.5 {
			p := img.pixel_rgba8(u32(f32(img.width) / 2 + x * sx), u32(f32(img.height) / 2 - y * sy))
			if p[0] > 200 && p[1] > 200 && p[2] > 200 {
				out[.white]++
			} else if p[0] > 180 && p[1] < 90 && p[2] < 90 {
				out[.red]++
			} else if p[1] > 90 && p[0] < 60 && p[2] < 60 {
				out[.green]++
			}
		}
	}
	return out
}

fn only(what string, c map[Line]int, want ?Line) ! {
	for line in [Line.white, .red, .green] {
		n := c[line] or { 0 }
		if w := want {
			if line == w && n < 100 {
				return error('${what}: only ${n} ${line} wireframe pixels')
			}
			if line != w && n > 20 {
				return error('${what}: ${n} ${line} pixels, want ${w} only')
			}
		} else if n > 20 {
			return error('${what}: ${n} ${line} pixels, want no wireframe')
		}
	}
}

fn check() ! {
	// capture: triangle, rectangle, circle
	want := [
		[?Line(none), ?Line(.white), ?Line(.green)],
		[?Line(none), ?Line(none), ?Line(.green)],
		[?Line(none), ?Line(.red), ?Line(.green)],
		[?Line(none), ?Line(.red), ?Line(.red)],
	]
	names := ['triangle', 'rectangle', 'circle']
	for i in 0 .. capture_frames.len {
		img := image.decode(os.read_bytes(capture_path(i))!, .png, false)!
		for k, x in [f32(-150), 0, 150] {
			only('capture ${i}, ${names[k]}', count(img, x, 0), want[i][k])!
		}
	}
}
