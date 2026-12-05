// transparent_window (Bevy's `examples/window/transparent_window.rs`): a
// transparent window without decorations, cleared to no colour, showing
// one sprite (Volery's test image instead of Bevy's logo). On macOS the
// window's Metal layer is made non-opaque (Bevy sets
// `CompositeAlphaMode::PostMultiplied` there); D3D11 windows stay opaque.
// Bounded run: at frame 10 it captures the window and checks the corners
// are transparent and the sprite's centre is opaque, then exits.
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.sprite
import volery.pkg.sprite_render
import volery.pkg.window

const capture = 'build/transparent_window.png'

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:                'transparent_window'
				resolution:           window.WindowResolution.new(640, 480)
				transparent:          true
				decorations:          false
				composite_alpha_mode: .post_multiplied
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(sprite_render.SpriteRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(camera.ClearColor{color.color_none})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('transparent_window exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('transparent_window: ${err}')
		exit(1)
	}
	println('TRANSPARENT_WINDOW_PASS: transparent corners, opaque sprite')
}

struct Setup {
	server ecs.Res[asset.AssetServer]
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{})
	s.commands.spawn(sprite.Sprite.from_image(s.server.get().load[image.Image]('textures/volery_test.png')))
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
	n := s.frames.get().count
	if n == 10 {
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= 16 {
		s.exit.write(app.AppExit.success())
	}
}

fn check() ! {
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	for p in [[u32(2), 2], [img.width - 3, 2], [u32(2), img.height - 3],
		[img.width - 3, img.height - 3]] {
		a := img.pixel_rgba8(p[0], p[1])[3]
		if a != 0 {
			return error('corner ${p} has alpha ${a}')
		}
	}
	centre := img.pixel_rgba8(img.width / 2, img.height / 2)
	if centre[3] != 255 {
		return error('sprite centre has alpha ${centre[3]}')
	}
}
