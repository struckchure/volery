// sprite_slice: 9-slice scaling and tiling of sprites, which keep a
// texture's corners in proportion at any sprite size (Bevy's
// 2d/sprite_slice): two rows of six sprites, one row per texture. Bevy's two
// square textures are not in this repository, so both are generated (512
// pixels with a 200-pixel border, 256 with an 80-pixel border): red corners,
// green top and bottom sides, yellow left and right sides and a blue centre,
// each side and the centre with a stripe across it so its repeats can be
// counted.
// Bounded run: it captures a frame and checks every sprite: where the
// corners, sides and centre are, how often the sides and the centre repeat,
// and that the labels drew.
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
import volery.pkg.text
import volery.pkg.transform
import volery.pkg.window

const win_w = 1280
const win_h = 720
const capture = 'build/sprite_slice.png'

// The colours of the generated textures' parts, and of the stripe on each.
const corner = [u8(220), 60, 60, 255]!
const side_h = [u8(60), 180, 60, 255]! // top and bottom sides
const side_h_stripe = [u8(20), 70, 20, 255]!
const side_v = [u8(210), 190, 40, 255]! // left and right sides
const side_v_stripe = [u8(100), 80, 10, 255]!
const centre = [u8(60), 90, 220, 255]!
const centre_stripe = [u8(235), 235, 245, 255]!

// Texture is one generated square texture and where the example puts its row.
struct Texture {
	size   int
	border int
	row_y  f32
}

const textures = [Texture{512, 200, 150}, Texture{256, 80, -150}]

// third is true in the middle third of [lo, hi).
fn third(x int, lo int, hi int) bool {
	return (x - lo) * 3 >= hi - lo && (x - lo) * 3 < (hi - lo) * 2
}

// texel is the texture's colour at pixel (x, y): the top and bottom sides and
// the centre carry a vertical stripe, the left and right sides a horizontal one.
fn (t Texture) texel(x int, y int) [4]u8 {
	lo := t.border
	hi := t.size - t.border
	mid_x := x >= lo && x < hi
	mid_y := y >= lo && y < hi
	if mid_x && mid_y {
		return if third(x, lo, hi) { centre_stripe } else { centre }
	}
	if mid_x {
		return if third(x, lo, hi) { side_h_stripe } else { side_h }
	}
	if mid_y {
		return if third(y, lo, hi) { side_v_stripe } else { side_v }
	}
	return corner
}

fn (t Texture) image() image.Image {
	mut img := image.Image.new(u32(t.size), u32(t.size), .rgba8_unorm_srgb)
	for y in 0 .. t.size {
		for x in 0 .. t.size {
			c := t.texel(x, y)
			o := (y * t.size + x) * 4
			for k in 0 .. 4 {
				img.data[o + k] = c[k]
			}
		}
	}
	return img
}

// Case is one sprite of a row. `tile_centre` and `tile_sides` are the
// stretch values of the tiled centre and sides (0: stretched).
struct Case {
	label            string
	size             math.Vec2
	sliced           bool
	tile_centre      f32
	tile_sides       f32
	max_corner_scale f32 = 1
}

const cases = [
	// Reference sprite
	Case{
		label: 'Original'
		size:  math.Vec2{100, 100}
	},
	// Scaled regular sprite
	Case{
		label: 'Stretched'
		size:  math.Vec2{100, 200}
	},
	// Stretched Scaled sliced sprite
	Case{
		label:  'With Slicing'
		size:   math.Vec2{100, 200}
		sliced: true
	},
	// Scaled sliced sprite
	Case{
		label:       'With Tiling'
		size:        math.Vec2{100, 200}
		sliced:      true
		tile_centre: 0.5
		tile_sides:  0.2
	},
	// Scaled sliced sprite horizontally
	Case{
		label:       'With Tiling'
		size:        math.Vec2{300, 200}
		sliced:      true
		tile_centre: 0.2
		tile_sides:  0.3
	},
	// Scaled sliced sprite horizontally with max scale
	Case{
		label:            'With Corners Constrained'
		size:             math.Vec2{300, 200}
		sliced:           true
		tile_centre:      0.1
		tile_sides:       0.2
		max_corner_scale: 0.2
	},
]

fn scale_mode(stretch f32) sprite.SliceScaleMode {
	if stretch == 0 {
		return sprite.SliceScaleMode(sprite.Stretch{})
	}
	return sprite.SliceScaleMode(sprite.Tile{
		stretch_value: stretch
	})
}

fn (c Case) image_mode(border f32) sprite.SpriteImageMode {
	if !c.sliced {
		return sprite.SpriteImageMode(sprite.Auto{})
	}
	return sprite.SpriteImageMode(sprite.Sliced{
		slicer: sprite.TextureSlicer{
			border:            sprite.BorderRect{
				left:   border
				right:  border
				top:    border
				bottom: border
			}
			center_scale_mode: scale_mode(c.tile_centre)
			sides_scale_mode:  scale_mode(c.tile_sides)
			max_corner_scale:  c.max_corner_scale
		}
	})
}

// start_x is the left edge of the first sprite of a row; `gap` separates sprites.
const start_x = f32(-600)
const gap = f32(40)

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'sprite_slice'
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
		.add_plugins(sprite_render.Text2dPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('sprite_slice exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('sprite_slice: ${err}')
		exit(1)
	}
	println('SPRITE_SLICE_PASS: 12 sprites: corners keep their size, sides and centre stretch or repeat as set, labels drawn')
}

struct Setup {
	server ecs.Res[asset.AssetServer]
mut:
	commands ecs.Commands
	images   ecs.ResMut[asset.Assets[image.Image]]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)
	font := s.server.get().load[text.Font]('fonts/FiraSans-Bold.ttf')
	style := text.TextFont{
		font: text.font(font)
	}
	for t in textures {
		handle := s.images.get_mut().add(t.image())
		mut x := start_x
		for c in cases {
			x += 0.5 * c.size.x
			parent := s.commands.spawn(sprite.Sprite{
				image:       handle
				custom_size: c.size
				image_mode:  c.image_mode(t.border)
			})
				.insert(transform.Transform{ translation: math.Vec3{x, t.row_y, 0} })
				.id()
			s.commands.spawn(sprite_render.Text2d{c.label})
				.insert(style)
				.insert(text.TextLayout.justify(.center))
				.insert(transform.Transform{ translation: math.Vec3{0, -0.5 * c.size.y - 10, 0} })
				.insert(sprite.anchor_top_center)
				.insert(ecs.ChildOf{ parent: parent })
			x += 0.5 * c.size.x + gap
		}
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

fn distance(a [4]u8, b [4]u8) int {
	mut d := 0
	for c in 0 .. 3 {
		d += if a[c] > b[c] { int(a[c] - b[c]) } else { int(b[c] - a[c]) }
	}
	return d
}

// Shot is the capture and one sprite's top-left corner in it, so points are
// given in the sprite's own pixels (y down).
struct Shot {
	img  &image.Image
	left f32
	top  f32
}

fn (s Shot) at(px f32, py f32) [4]u8 {
	x := u32((f32(win_w) / 2 + s.left + px) * f32(s.img.width) / win_w)
	y := u32((f32(win_h) / 2 - s.top + py) * f32(s.img.height) / win_h)
	return s.img.pixel_rgba8(x, y)
}

// want fails unless the point shows `c`.
fn (s Shot) want(what string, px f32, py f32, c [4]u8) ! {
	got := s.at(px, py)
	if distance(got, c) > 24 {
		return error('${what} at (${px}, ${py}) is ${got}, want ${c}')
	}
}

// stripes counts the stripes crossed going from (x0, y0) to (x1, y1): runs
// of capture pixels nearer `stripe` than `base`. Every pixel must be near one
// of the two.
fn (s Shot) stripes(what string, x0 f32, y0 f32, x1 f32, y1 f32, base [4]u8, stripe [4]u8) !int {
	len := if x1 - x0 > y1 - y0 { x1 - x0 } else { y1 - y0 }
	n := int(len * f32(s.img.width) / win_w)
	mut count := 0
	mut in_stripe := false
	mut strays := 0
	for k in 0 .. n {
		f := (f32(k) + 0.5) / f32(n)
		got := s.at(x0 + (x1 - x0) * f, y0 + (y1 - y0) * f)
		db := distance(got, base)
		ds := distance(got, stripe)
		// Filtering blends the two colours at a stripe's edge; anything
		// further from both than they are from each other is another part.
		if db > distance(base, stripe) && ds > distance(base, stripe) {
			strays++
		}
		now := ds < db
		if now && !in_stripe {
			count++
		}
		in_stripe = now
	}
	if strays > n / 20 + 2 {
		return error('${what}: ${strays} of ${n} pixels are neither ${base} nor ${stripe}')
	}
	return count
}

// repeats checks a stripe count against the tiling rule: a part repeats
// once per `stretch` times its texture size (once when stretched, 0).
fn repeats(what string, count int, drawn f32, source f32, stretch f32) ! {
	if stretch == 0 {
		if count != 1 {
			return error('${what}: ${count} stripes, want 1 (stretched)')
		}
		return
	}
	mut r := drawn / (source * stretch)
	if r < 1 {
		r = 1
	}
	// The last repeat may be partial, and may or may not reach its stripe.
	if f32(count) < r - 1.1 || f32(count) > r + 1.1 {
		return error('${what}: ${count} stripes, want about ${r} (${drawn} px of a ${source} px part at stretch ${stretch})')
	}
}

fn check() ! {
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	for t in textures {
		mut x := start_x
		for i, c in cases {
			name := '${t.size} px texture, sprite ${i} "${c.label}"'
			s := Shot{
				img:  &img
				left: x
				top:  t.row_y + c.size.y / 2
			}
			x += c.size.x + gap
			w := c.size.x
			h := c.size.y
			if !c.sliced {
				// The whole texture, scaled: its border is the same share of
				// the sprite along each axis, so a taller sprite has taller corners.
				b := f32(t.border) / f32(t.size)
				s.want('${name}: top-left corner', w * b / 2, h * b / 2, corner)!
				s.want('${name}: bottom-right corner', w * (1 - b / 2), h * (1 - b / 2),
					corner)!
				s.want('${name}: corner, as tall as the border share', w * b / 2, h * b - 6,
					corner)!
				s.want('${name}: left side', w * b / 2, h * (b + 0.03), side_v)!
				s.want('${name}: top side', w * (b + 0.03), h * b / 2, side_h)!
				s.want('${name}: centre stripe', w / 2, h / 2, centre_stripe)!
			} else {
				// Corners keep the border's size, shrunk only as far as needed
				// for two of them to fit the sprite (and by `max_corner_scale`).
				mut f := c.max_corner_scale
				for side in [w, h] {
					if side / f32(2 * t.border) < f {
						f = side / f32(2 * t.border)
					}
				}
				k := f32(t.border) * f // a corner's side on screen
				mid_w := w - 2 * k
				mid_h := h - 2 * k
				source := f32(t.size - 2 * t.border)
				for cx in [k / 2, w - k / 2] {
					for cy in [k / 2, h - k / 2] {
						s.want('${name}: corner', cx, cy, corner)!
					}
				}
				s.want('${name}: corner edge', k - 3, k - 3, corner)!
				if mid_h > 8 {
					for cx in [k / 2, w - k / 2] {
						n := s.stripes('${name}: left or right side', cx, k + 1, cx, h - k - 1,
							side_v, side_v_stripe)!
						repeats('${name}: left or right side', n, mid_h, source, c.tile_sides)!
					}
				}
				if mid_w > 8 {
					for cy in [k / 2, h - k / 2] {
						n := s.stripes('${name}: top or bottom side', k + 1, cy, w - k - 1,
							cy, side_h, side_h_stripe)!
						repeats('${name}: top or bottom side', n, mid_w, source, c.tile_sides)!
					}
				}
				if mid_w > 8 && mid_h > 8 {
					n := s.stripes('${name}: centre', k + 1, h / 2, w - k - 1, h / 2,
						centre, centre_stripe)!
					repeats('${name}: centre', n, mid_w, source, c.tile_centre)!
				}
			}
			// The label: light text just below the sprite.
			mut lit := 0
			for dy in 10 .. 34 {
				for dx in -40 .. 40 {
					px := s.at(w / 2 + f32(dx), h + f32(dy))
					if int(px[0]) + int(px[1]) + int(px[2]) > 600 {
						lit++
					}
				}
			}
			if lit < 20 {
				return error('${name}: its label did not draw (${lit} light pixels)')
			}
		}
	}
}
