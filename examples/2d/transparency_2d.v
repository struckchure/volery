// transparency_2d: transparency in 2D: three copies of one image on top of
// each other, the second tinted blue at 70% opacity and the third green at
// 30% (Bevy's 2d/transparency_2d). Bevy's icon is not in this repository, so
// the sprites show assets/textures/volery_test.png (256x256, opaque).
// Bounded run: it captures a frame and checks the pixels where one, two and
// three sprites overlap against the blend computed from the image: each
// sprite over the ones with a lower z.
import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.sprite
import volery.pkg.sprite_render
import volery.pkg.transform
import volery.pkg.window

const capture = 'build/transparency_2d.png'
const texture = 'textures/volery_test.png'
const win_w = 1280
const win_h = 720

// Layer is one sprite: where it is and its colour (sRGB red, green, blue and
// alpha), which multiplies the image.
struct Layer {
	x    f32
	z    f32
	tint [4]f32
}

const layers = [
	Layer{-100, 0, [f32(1), 1, 1, 1]!},
	Layer{0, 0.1, [f32(0), 0, 1, 0.7]!},
	Layer{100, 0.2, [f32(0), 1, 0, 0.3]!},
]

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'transparency_2d'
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
		eprintln('transparency_2d exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('transparency_2d: ${err}')
		exit(1)
	}
	println('TRANSPARENCY_2D_PASS: opaque, 70% blue and 30% green sprites blend in z order where they overlap')
}

struct Setup {
	server ecs.Res[asset.AssetServer]
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	// Tonemapping off so the capture holds the image's own colours.
	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)
	sprite_handle := s.server.get().load[image.Image](texture)
	for l in layers {
		s.commands.spawn(sprite.Sprite{
			image: sprite_handle
			// Alpha channel of the color controls transparency.
			color: color.srgba(l.tint[0], l.tint[1], l.tint[2], l.tint[3])
		}).insert(transform.Transform{ translation: math.Vec3{l.x, 0, l.z} })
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

fn to_linear(v u8) f64 {
	c := f64(v) / 255
	return if c <= 0.04045 { c / 12.92 } else { stdmath.pow((c + 0.055) / 1.055, 2.4) }
}

fn to_srgb(c f64) u8 {
	v := if c <= 0.0031308 { c * 12.92 } else { 1.055 * stdmath.pow(c, 1 / 2.4) - 0.055 }
	return u8(stdmath.round(stdmath.max(0.0, stdmath.min(1.0, v)) * 255))
}

fn check() ! {
	shot := image.decode(os.read_bytes(capture)!, .png, false)!
	src := image.decode(os.read_bytes('assets/${texture}')!, .png, false)!
	bg := sample(shot, -600, 340)
	// Columns under sprite 1 alone, 1 and 2, all three, 2 and 3, and 3 alone,
	// each in the middle of an image cell of every sprite it crosses.
	mut seen := []int{}
	for x in [f32(-204), -108, -12, 84, 180] {
		for y in [f32(48), -48] {
			// Blend in linear light, lowest z first, starting from the background.
			mut out := [to_linear(bg[0]), to_linear(bg[1]), to_linear(bg[2])]
			mut covering := 0
			for l in layers {
				u := x - l.x + f32(src.width) / 2
				v := f32(src.height) / 2 - y
				if u < 0 || u >= f32(src.width) {
					continue
				}
				covering++
				t := src.pixel_rgba8(u32(u), u32(v))
				for k in 0 .. 3 {
					// The tints are 0 or 1, the same in sRGB and linear.
					c := to_linear(t[k]) * f64(l.tint[k])
					out[k] = c * f64(l.tint[3]) + out[k] * (1 - f64(l.tint[3]))
				}
			}
			want := [to_srgb(out[0]), to_srgb(out[1]), to_srgb(out[2]), 255]!
			got := sample(shot, x, y)
			if distance(got, want) > 15 {
				return error('at (${x}, ${y}), under ${covering} sprites, the capture shows ${got}, want ${want}')
			}
			seen << covering
		}
	}
	if seen != [1, 1, 2, 2, 3, 3, 2, 2, 1, 1] {
		return error('the sample columns cross ${seen} sprites')
	}
	if distance(sample(shot, 0, 200), bg) > 12 {
		return error('something drew above the sprites')
	}
}
