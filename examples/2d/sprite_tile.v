// sprite_tile: a single sprite whose image is tiled in a grid, with the
// sprite's size growing and shrinking between 128 and 512 pixels (Bevy's
// 2d/sprite_tile). Bevy's icon image is not in this repository, so the
// sprite tiles assets/textures/volery_test.png (256x256) instead; at
// `stretch_value` 0.5 the image repeats every 128 pixels.
// Bounded run: once the sprite is wider than 300 pixels it captures a frame
// and checks that the picture repeats every 128 pixels inside the sprite,
// that it is the image at half size rather than one stretched copy, and that
// nothing drew outside the sprite.
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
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
import volery.pkg.time as vtime
import volery.pkg.window

const capture = 'build/sprite_tile.png'
const texture = 'textures/volery_test.png'
const win_w = 1280
const win_h = 720
// The image repeats every 256 * stretch_value pixels.
const tile = f32(128)

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'sprite_tile'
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
	a.insert_resource(AnimationState{
		min:     128
		max:     512
		current: 128
		speed:   50
	})
	a.insert_resource(Shot{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Animate{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('sprite_tile exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	shot := a.world().resource[Shot]()
	check(shot.size) or {
		eprintln('sprite_tile: ${err}')
		exit(1)
	}
	println('SPRITE_TILE_PASS: the image repeats every 128 pixels inside the sprite, nothing outside')
}

struct AnimationState {
mut:
	min     f32
	max     f32
	current f32
	speed   f32
}

// Shot is the sprite size at the capture (bounded run).
struct Shot {
mut:
	frame int = -1
	size  f32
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
		image:      s.server.get().load[image.Image](texture)
		image_mode: sprite.SpriteImageMode(sprite.Tiled{
			tile_x:        true
			tile_y:        true
			stretch_value: 0.5 // The image will tile every 128px
		})
	})
}

struct Tiles {
mut:
	sprite &sprite.Sprite
}

struct Animate {
	t ecs.Res[vtime.Time[vtime.Empty]]
mut:
	sprites ecs.Query[Tiles]
	state   ecs.ResMut[AnimationState]
}

fn (mut s Animate) run() ! {
	mut state := s.state.get_mut()
	if state.current >= state.max || state.current <= state.min {
		state.speed = -state.speed
	}
	state.current += state.speed * s.t.get().delta_secs()
	for mut sp in s.sprites.iter_mut() {
		sp.sprite.custom_size = math.Vec2{state.current, state.current}
	}
}

struct Capture {
	frames ecs.Res[app.FrameCount]
	state  ecs.Res[AnimationState]
mut:
	shot     ecs.ResMut[Shot]
	commands ecs.Commands
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	mut shot := s.shot.get_mut()
	if shot.frame < 0 && s.state.get().current > 300 {
		shot.frame = n
		shot.size = s.state.get().current
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if shot.frame >= 0 && n >= shot.frame + 6 {
		s.exit.write(app.AppExit.success())
	}
	if n > 3000 {
		return error('the sprite never grew past 300 pixels')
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

fn check(size f32) ! {
	if size < 300 {
		return error('no capture was taken')
	}
	shot := image.decode(os.read_bytes(capture)!, .png, false)!
	half := size / 2
	// Inside the sprite, one tile to the right (and up) shows the same
	// picture. Points sit 5 px off the image's 16 px cell borders at half size.
	mut differs_by_half := 0
	mut points := 0
	mut y := -half + 13
	for y + tile < half - 4 {
		mut x := -half + 13
		for x + tile < half - 4 {
			here := sample(shot, x, y)
			if distance(here, sample(shot, x + tile, y)) > 24 {
				return error('(${x}, ${y}) and one tile to the right differ: ${here} against ${sample(shot, x + tile, y)}')
			}
			if distance(here, sample(shot, x, y + tile)) > 24 {
				return error('(${x}, ${y}) and one tile up differ')
			}
			if distance(here, sample(shot, x + tile / 2, y)) > 24 {
				differs_by_half++
			}
			points++
			x += 23
		}
		y += 23
	}
	if points < 4 {
		return error('only ${points} points to compare in a ${size} px sprite')
	}
	// A single stretched copy (or a 256 px period) would repeat every half
	// tile as often as not; the image's quadrants differ, so most do not.
	if differs_by_half * 2 < points {
		return error('the picture repeats every 64 px at ${points - differs_by_half} of ${points} points')
	}
	bg := sample(shot, -600, 340)
	for at in [[-half - 20, f32(0)], [half + 20, 0], [f32(0), half + 20], [f32(0), -half - 20]] {
		if distance(sample(shot, at[0], at[1]), bg) > 12 {
			return error('something drew outside the sprite at ${at}')
		}
	}
}
