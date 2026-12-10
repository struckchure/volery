// sprite_flipping: a single sprite made from an image and flipped on its
// x axis (Bevy's 2d/sprite_flipping). Bevy's logo image is not in this
// repository, so the sprite shows assets/textures/volery_test.png (256x256)
// instead; its four quadrants have different colours, so the flip is visible.
// Bounded run: it captures a frame and checks that the image is mirrored
// left to right and not upside down.
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.sprite
import volery.pkg.sprite_render
import volery.pkg.window

const capture = 'build/sprite_flipping.png'
const texture = 'textures/volery_test.png'
const win_w = 1280
const win_h = 720

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'sprite_flipping'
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
	a.add_plugins(sprite_render.SpriteRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('sprite_flipping exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('sprite_flipping: ${err}')
		exit(1)
	}
	println('SPRITE_FLIPPING_PASS: the image is mirrored left to right, not top to bottom')
}

struct Setup {
	server ecs.Res[asset.AssetServer]
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	// Tonemapping off so the capture holds the image's own colours.
	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)
	s.commands.spawn(sprite.Sprite{
		image:  s.server.get().load[image.Image](texture)
		// Flip the image to the left
		flip_x: true
		// And don't flip it upside-down (the default)
		flip_y: false
	})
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
	if n == 30 {
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= 36 {
		s.exit.write(app.AppExit.success())
	}
}

// sample returns the captured pixel at a world position (Camera2d at the
// origin; the capture may be larger than the window on a high-density display).
fn sample(img &image.Image, x f32, y f32) [4]u8 {
	px := u32(f32(img.width) / 2 + x * f32(img.width) / win_w)
	py := u32(f32(img.height) / 2 - y * f32(img.height) / win_h)
	return img.pixel_rgba8(px, py)
}

fn distance(a [4]u8, b [4]u8) int {
	mut d := 0
	for c in 0 .. 3 {
		d += if a[c] > b[c] { int(a[c] - b[c]) } else { int(b[c] - a[c]) }
	}
	return d
}

fn check() ! {
	shot := image.decode(os.read_bytes(capture)!, .png, false)!
	src := image.decode(os.read_bytes('assets/${texture}')!, .png, false)!
	// The image is a grid of 32-pixel cells: compare the middle of each one.
	mut cells := 0
	for cy in 0 .. 8 {
		for cx in 0 .. 8 {
			u := u32(cx * 32 + 16)
			v := u32(cy * 32 + 16)
			want := src.pixel_rgba8(u, v)
			// Mirrored: the image's left edge is on the right of the sprite.
			x := f32(src.width) / 2 - f32(u)
			y := f32(src.height) / 2 - f32(v)
			got := sample(shot, x, y)
			if distance(got, want) > 12 {
				return error('image pixel (${u}, ${v}) is ${want}, the capture shows ${got} at its mirrored place')
			}
			// The image is not symmetric: the unflipped place holds another colour.
			if cy == 0 && distance(sample(shot, -x, y), want) < 60 {
				return error('image pixel (${u}, ${v}) is also at its unflipped place')
			}
			cells++
		}
	}
	bg := sample(shot, -600, 340)
	for at in [[f32(-160), 0], [f32(160), 0], [f32(0), 160], [f32(0), -160]] {
		if distance(sample(shot, at[0], at[1]), bg) > 12 {
			return error('something drew outside the sprite at ${at}')
		}
	}
	if distance(sample(shot, -100, 100), bg) < 60 {
		return error('the sprite looks like the background')
	}
}
