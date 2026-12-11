// cpu_draw: drawing into a texture from the CPU, one pixel per fixed step
// at 1024 steps a second, so a spiral pattern appears over time on a beige
// image whose alpha fades out towards its edge (Bevy's 2d/cpu_draw). Pixels
// are set with `Image.set_color_at`, which takes a `Color` and encodes it in
// the texture's format. The random colours come from V's `rand` with a fixed
// seed, not Bevy's ChaCha8, so they differ from Bevy's.
// Bounded run: it captures the sprite twice and checks the image's bytes
// along the spiral (colour set, alpha kept), the untouched pixels, and that
// the captures show the fading beige disc with more drawn pixels in the
// second one.
import math as stdmath
import os
import rand
import time
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.css
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.sprite
import volery.pkg.sprite_render
import volery.pkg.time as vtime
import volery.pkg.window

const image_width = u32(256)
const image_height = u32(256)
const win_w = 1280
const win_h = 720
const capture_frames = [60, 120]

// MyProcGenImage holds the handle of the image the example draws to.
struct MyProcGenImage {
	handle asset.Handle[image.Image]
}

// DrawState is where the drawing is: Bevy keeps these in `Local`s.
struct DrawState {
mut:
	i          u32
	draw_color color.Color
}

struct Probe {
mut:
	steps  []u32  // pixels drawn by each capture
	pixels [][]u8 // the image's bytes at each capture
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'cpu_draw'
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
		.insert_resource(
		// A fixed timestep draws the pattern one pixel at a time, at a speed
		// that is not tied to the frame rate. It is very fast, so the pattern
		// does not take too long.
		vtime.new_fixed_time_from_hz(1024.0))
		.insert_resource(DrawState{})
		.insert_resource(Probe{})
	if !sdl.interactive() {
		a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
	}
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.fixed_update, ecs.system(Draw{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('cpu_draw exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('cpu_draw: ${err}')
		exit(1)
	}
	println('CPU_DRAW_PASS: one pixel a step along the spiral, alpha kept; the sprite shows the fading image and the new pixels')
}

// fade is the alpha of the pixel at (x, y): 1 at the centre, 0 from the
// inscribed circle outwards.
fn fade(x u32, y u32) f32 {
	dx := f32(x) - f32(image_width) / 2
	dy := f32(y) - f32(image_height) / 2
	max_radius := f32(if image_height < image_width { image_height } else { image_width }) / 2
	a := 1 - stdmath.sqrtf(dx * dx + dy * dy) / max_radius
	return if a < 0 { f32(0) } else { a }
}

// color_at reads the pixel at (x, y) of an `rgba8_unorm_srgb` image as a
// colour (Bevy's `Image::get_color_at`, which Volery's `Image` lacks).
fn color_at(img &image.Image, x u32, y u32) color.Color {
	o := int(y * img.width + x) * 4
	return color.srgba_u8(img.data[o], img.data[o + 1], img.data[o + 2], img.data[o + 3])
}

// spiral is the pixel the `i`th step draws.
fn spiral(i u32) (u32, u32) {
	max_radius := f32(if image_height < image_width { image_height } else { image_width }) / 2
	rot_speed := f32(0.0123)
	period := f32(0.12345)
	r := stdmath.sinf(f32(i) * period) * max_radius
	x := stdmath.cosf(f32(i) * rot_speed) * r + f32(image_width) / 2
	y := stdmath.sinf(f32(i) * rot_speed) * r + f32(image_height) / 2
	return u32(x), u32(y)
}

struct Setup {
mut:
	commands ecs.Commands
	images   ecs.ResMut[asset.Assets[image.Image]]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)

	// Create an image that we are going to draw into: 256x256, filled with
	// beige, in the same encoding as the colour.
	beige := css.beige.to_u8_array()
	mut img := image.Image.new_fill(image_width, image_height, [beige[0], beige[1], beige[2], beige[3]], .rgba8_unorm_srgb)

	// To make it extra fancy, set the alpha of each pixel so that the image
	// fades out in a circular fashion. Alpha is the 4th byte of each pixel
	// in this format.
	for y in 0 .. image_height {
		for x in 0 .. image_width {
			img.data[int(y * image_width + x) * 4 + 3] = u8(fade(x, y) * 255)
		}
	}

	// Add it to the assets; the handle can be shown in a sprite, in UI, etc.
	handle := s.images.get_mut().add(img)

	// Create a sprite entity using our image
	s.commands.spawn(sprite.Sprite.from_image(handle))
	s.commands.insert_resource(MyProcGenImage{handle})

	// The seed makes the example the same on every run.
	rand.seed([u32(19878367), 467712])
}

fn random_color() color.Color {
	return color.linear_rgb(rand.f32(), rand.f32(), rand.f32())
}

struct Draw {
	my_handle ecs.Res[MyProcGenImage]
mut:
	images ecs.ResMut[asset.Assets[image.Image]]
	state  ecs.ResMut[DrawState]
}

// run draws one more pixel of the spiral every fixed step.
fn (mut s Draw) run() ! {
	mut state := s.state.get_mut()
	if state.i == 0 {
		// Generate a random color on first run.
		state.draw_color = random_color()
	}

	// Get the image from the asset storage.
	mut img := s.images.get_mut().get_mut(s.my_handle.get().handle.id) or {
		return error('Image not found')
	}

	// Compute the position of the pixel to draw.
	x, y := spiral(state.i)

	// Get the old color of that pixel.
	old_color := color_at(img, x, y)

	// If the old color is our current color, change our drawing color.
	tolerance := f32(1.0 / 255.0)
	if old_color.distance(state.draw_color) <= tolerance {
		state.draw_color = random_color()
	}

	// Set the new color, but keep old alpha value from image.
	img.set_color_at(x, y, state.draw_color.with_alpha(old_color.alpha()))!

	state.i++
}

struct Capture {
	frames    ecs.Res[app.FrameCount]
	state     ecs.Res[DrawState]
	my_handle ecs.Res[MyProcGenImage]
	images    ecs.Res[asset.Assets[image.Image]]
mut:
	commands ecs.Commands
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	i := capture_frames.index(n)
	if i >= 0 {
		img := s.images.get().get(s.my_handle.get().handle.id) or {
			return error('Image not found')
		}
		s.probe.get_mut().steps << s.state.get().i
		s.probe.get_mut().pixels << img.data.clone()
		s.commands.spawn(render.Screenshot{ path: 'build/cpu_draw-${i}.png' })
	}
	if n >= capture_frames.last() + 6 {
		s.exit.write(app.AppExit.success())
	}
}

fn to_linear(v u8) f64 {
	c := f64(v) / 255
	return if c <= 0.04045 { c / 12.92 } else { stdmath.pow((c + 0.055) / 1.055, 2.4) }
}

fn to_srgb(c f64) u8 {
	v := if c <= 0.0031308 { c * 12.92 } else { 1.055 * stdmath.pow(c, 1 / 2.4) - 0.055 }
	return u8(stdmath.round(stdmath.max(0.0, stdmath.min(1.0, v)) * 255))
}

fn distance(a [4]u8, b [4]u8) int {
	mut d := 0
	for c in 0 .. 3 {
		d += if a[c] > b[c] { int(a[c] - b[c]) } else { int(b[c] - a[c]) }
	}
	return d
}

fn check(p &Probe) ! {
	if p.steps.len != capture_frames.len {
		return error('${p.steps.len} captures, want ${capture_frames.len}')
	}
	beige := css.beige.to_u8_array()
	mut off_beige := []int{}
	for i, steps in p.steps {
		// 1024 steps a second at 1/60 s a frame: about 17 a frame.
		want_steps := capture_frames[i] * 1024 / 60
		if steps < u32(want_steps - 40) || steps > u32(want_steps + 40) {
			return error('capture ${i}: ${steps} pixels drawn, want about ${want_steps}')
		}
		data := p.pixels[i]
		// The pixels of the spiral so far are drawn; the rest are untouched.
		mut drawn := map[int]bool{}
		for k in 0 .. steps {
			x, y := spiral(k)
			drawn[int(y * image_width + x)] = true
		}
		mut recoloured := 0
		for y in 0 .. image_height {
			for x in 0 .. image_width {
				at := int(y * image_width + x)
				px := [data[at * 4], data[at * 4 + 1], data[at * 4 + 2], data[at * 4 + 3]]!
				if px[3] != u8(fade(x, y) * 255) {
					return error('capture ${i}: pixel (${x}, ${y}) has alpha ${px[3]}, want ${u8(fade(x, y) * 255)}: drawing must keep the alpha')
				}
				if at in drawn {
					if distance(px, beige) > 30 {
						recoloured++
					}
				} else if distance(px, beige) != 0 {
					return error('capture ${i}: pixel (${x}, ${y}) is ${px} but the spiral has not reached it')
				}
			}
		}
		// A random colour is almost never beige.
		if recoloured * 10 < drawn.len * 9 || drawn.len < int(steps) / 3 {
			return error('capture ${i}: ${recoloured} of ${drawn.len} spiral pixels changed colour, after ${steps} steps')
		}
		// The sprite: each image pixel over the background, by its alpha.
		shot := image.decode(os.read_bytes('build/cpu_draw-${i}.png')!, .png, false)!
		scale := int(shot.width) / win_w
		bg := shot.pixel_rgba8(4, 4)
		mut wrong := 0
		mut changed := 0
		for y in 0 .. image_height {
			for x in 0 .. image_width {
				at := int(y * image_width + x)
				a := f64(data[at * 4 + 3]) / 255
				mut want := [u8(0), 0, 0, 255]!
				mut plain := [u8(0), 0, 0, 255]!
				for k in 0 .. 3 {
					want[k] = to_srgb(to_linear(data[at * 4 + k]) * a + to_linear(bg[k]) * (1 - a))
					plain[k] = to_srgb(to_linear(beige[k]) * a + to_linear(bg[k]) * (1 - a))
				}
				// The middle of the image pixel on screen: the sprite is at
				// the centre of the window, one image pixel per window pixel.
				sx := (win_w / 2 - int(image_width) / 2 + int(x)) * scale + scale / 2
				sy := (win_h / 2 - int(image_height) / 2 + int(y)) * scale + scale / 2
				got := shot.pixel_rgba8(u32(sx), u32(sy))
				if at in drawn {
					// A lone pixel is softened by filtering on a dense
					// display; it must still stand out from the beige.
					if distance(want, plain) > 60 && distance(got, plain) > 20 {
						changed++
					}
				} else if distance(got, want) > 12 {
					// Next to a drawn pixel, filtering mixes some of it in.
					mut beside := false
					for dy in -1 .. 2 {
						for dx in -1 .. 2 {
							if (at + dy * int(image_width) + dx) in drawn {
								beside = true
							}
						}
					}
					if !beside {
						wrong++
						if wrong > 20 {
							return error('capture ${i}: image pixel (${x}, ${y}) shows ${got}, want ${want}')
						}
					}
				}
			}
		}
		off_beige << changed
	}
	if off_beige[0] < 200 || off_beige[1] < off_beige[0] + 200 {
		return error('the captures show ${off_beige} drawn pixels; want a few hundred, and more in the second')
	}
}
