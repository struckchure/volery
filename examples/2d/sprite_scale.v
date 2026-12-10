// sprite_scale: sprite scaling modes that fill a sprite's rectangle with its
// texture or fit the texture into it, for whole images and for animated
// texture-atlas frames (Bevy's 2d/sprite_scale). Bevy's images are not in
// this repository, so the square (64x64), the banner (256x64) and the
// seven-frame sheet (24-pixel frames) are generated: grids of flat colours,
// so the part of the texture a sprite shows can be told from its pixels.
// Bounded run: it captures a frame and checks, for every sprite, that points
// across its rectangle show the texture colour the scaling mode puts there
// (or the background where a fitted texture leaves the rectangle empty), and
// that the labels drew.
import os
import time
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
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const win_w = 1280
const win_h = 720
const capture = 'build/sprite_scale.png'
const capture_frame = 40

// The generated textures: `cells` flat-coloured cells across and down.
const square_size = [64, 64]
const banner_size = [256, 64]
const frame_px = 24
const sheet_frames = 7

enum Tex {
	square
	banner
	sheet
}

// texel is the colour of a texture at (u, v) in [0, 1) across the image (for
// the sheet: across frame `frame`). Each texture is a 4x4 grid of colours
// (2x2 for a sheet frame), every cell different.
fn texel(t Tex, frame int, u f32, v f32) [4]u8 {
	match t {
		.square {
			return [u8(40 + int(u * 4) * 60), u8(40 + int(v * 4) * 60), 220, 255]!
		}
		.banner {
			return [u8(40 + int(u * 4) * 60), u8(40 + int(v * 4) * 60), 30, 255]!
		}
		.sheet {
			return [u8(60 + frame * 30), u8(60 + int(u * 2) * 150), u8(60 + int(v * 2) * 150),
				255]!
		}
	}
}

fn make_image(t Tex, w int, h int, frames int) image.Image {
	mut img := image.Image.new(u32(w * frames), u32(h), .rgba8_unorm_srgb)
	for y in 0 .. h {
		for x in 0 .. w * frames {
			c := texel(t, x / w, (f32(x % w) + 0.5) / f32(w), (f32(y) + 0.5) / f32(h))
			o := (y * w * frames + x) * 4
			for k in 0 .. 4 {
				img.data[o + k] = c[k]
			}
		}
	}
	return img
}

// Case is one sprite of the example: Bevy's `Rect` and `SpriteSheet` rows.
struct Case {
	size  math.Vec2
	label string
	at    math.Vec2
	tex   Tex
	mode  sprite.SpriteImageMode
}

fn scale(mode sprite.SpriteScalingMode) sprite.SpriteImageMode {
	return sprite.SpriteImageMode(sprite.Scale{
		mode: mode
	})
}

fn auto() sprite.SpriteImageMode {
	return sprite.SpriteImageMode(sprite.Auto{})
}

fn cases() []Case {
	return [
		Case{math.Vec2{100, 225}, 'Stretched', math.Vec2{-570, 230}, .square, auto()},
		Case{math.Vec2{100, 225}, 'Fill Center', math.Vec2{-450, 230}, .square, scale(.fill_center)},
		Case{math.Vec2{100, 225}, 'Fill Start', math.Vec2{-330, 230}, .square, scale(.fill_start)},
		Case{math.Vec2{100, 225}, 'Fill End', math.Vec2{-210, 230}, .square, scale(.fill_end)},
		Case{math.Vec2{300, 100}, 'Fill Start Horizontal', math.Vec2{10, 290}, .square, scale(.fill_start)},
		Case{math.Vec2{300, 100}, 'Fill End Horizontal', math.Vec2{10, 155}, .square, scale(.fill_end)},
		Case{math.Vec2{200, 200}, 'Fill Center', math.Vec2{280, 230}, .banner, scale(.fill_center)},
		Case{math.Vec2{200, 100}, 'Fill Center', math.Vec2{500, 230}, .square, scale(.fill_center)},
		Case{math.Vec2{100, 100}, 'Stretched', math.Vec2{-570, -40}, .banner, auto()},
		Case{math.Vec2{200, 200}, 'Fit Center', math.Vec2{-400, -40}, .banner, scale(.fit_center)},
		Case{math.Vec2{200, 200}, 'Fit Start', math.Vec2{-180, -40}, .banner, scale(.fit_start)},
		Case{math.Vec2{200, 200}, 'Fit End', math.Vec2{40, -40}, .banner, scale(.fit_end)},
		Case{math.Vec2{100, 200}, 'Fit Center', math.Vec2{210, -40}, .banner, scale(.fit_center)},
		// The animated texture-atlas sprites.
		Case{math.Vec2{120, 50}, 'Stretched', math.Vec2{-570, -200}, .sheet, auto()},
		Case{math.Vec2{120, 50}, 'Fill Center', math.Vec2{-570, -300}, .sheet, scale(.fill_center)},
		Case{math.Vec2{120, 50}, 'Fill Start', math.Vec2{-430, -200}, .sheet, scale(.fill_start)},
		Case{math.Vec2{120, 50}, 'Fill End', math.Vec2{-430, -300}, .sheet, scale(.fill_end)},
		Case{math.Vec2{50, 120}, 'Fill Center', math.Vec2{-300, -250}, .sheet, scale(.fill_center)},
		Case{math.Vec2{50, 120}, 'Fill Start', math.Vec2{-190, -250}, .sheet, scale(.fill_start)},
		Case{math.Vec2{50, 120}, 'Fill End', math.Vec2{-90, -250}, .sheet, scale(.fill_end)},
		Case{math.Vec2{120, 50}, 'Fit Center', math.Vec2{20, -200}, .sheet, scale(.fit_center)},
		Case{math.Vec2{120, 50}, 'Fit Start', math.Vec2{20, -300}, .sheet, scale(.fit_start)},
		Case{math.Vec2{120, 50}, 'Fit End', math.Vec2{160, -200}, .sheet, scale(.fit_end)},
	]
}

struct AnimationIndices {
	first int
	last  int
}

struct AnimationTimer {
mut:
	timer vtime.Timer
}

struct Probe {
mut:
	shown []int // the sheet frame of each animated sprite at the capture
	steps int   // animation steps taken, over all sprites
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'sprite_scale'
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
		.insert_resource(Probe{})
	if !sdl.interactive() {
		a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{time.second / 60}))
	}
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.chain([ecs.system(AnimateSprite{}), ecs.system(Capture{})]))
	if a.run().is_error() {
		eprintln('sprite_scale exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check(a.world().resource[Probe]()) or {
		eprintln('sprite_scale: ${err}')
		exit(1)
	}
	println('SPRITE_SCALE_PASS: 23 sprites show the texture part their scaling mode selects; fitted textures leave the rest empty; labels drawn')
}

struct Setup {
mut:
	commands ecs.Commands
	images   ecs.ResMut[asset.Assets[image.Image]]
	layouts  ecs.ResMut[asset.Assets[image.TextureAtlasLayout]]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)
	mut images := s.images.get_mut()
	square := images.add(make_image(.square, square_size[0], square_size[1], 1))
	banner := images.add(make_image(.banner, banner_size[0], banner_size[1], 1))
	sheet := images.add(make_image(.sheet, frame_px, frame_px, sheet_frames))
	indices := AnimationIndices{
		first: 0
		last:  sheet_frames - 1
	}
	atlas := sprite.TextureAtlas{
		layout: s.layouts.get_mut().add(image.TextureAtlasLayout.from_grid([
			u32(frame_px),
			u32(frame_px),
		]!,
			u32(sheet_frames), 1, none, none))
		index:  indices.first
	}
	for c in cases() {
		mut e := s.commands.spawn(sprite.Sprite{
			image:         match c.tex {
				.square { square }
				.banner { banner }
				.sheet { sheet }
			}
			texture_atlas: if c.tex == .sheet { ?sprite.TextureAtlas(atlas) } else { none }
			custom_size:   c.size
			image_mode:    c.mode
		})
		e.insert(transform.Transform{ translation: math.Vec3{c.at.x, c.at.y, 0} })
		if c.tex == .sheet {
			e.insert(indices)
			e.insert(AnimationTimer{ timer: vtime.timer_from_seconds(0.1, .repeating) })
		}
		parent := e.id()
		// The label hangs below the sprite.
		s.commands.spawn(sprite_render.Text2d{c.label})
			.insert(text.TextLayout.justify(.center))
			.insert(text.TextFont.from_font_size(text.FontSize.px(15)))
			.insert(transform.Transform{ translation: math.Vec3{0, -0.5 * c.size.y - 10, 0} })
			.insert(sprite.anchor_top_center)
			.insert(ecs.ChildOf{ parent: parent })
	}
}

struct Animated {
	indices &AnimationIndices
mut:
	timer  &AnimationTimer
	sprite &sprite.Sprite
}

struct AnimateSprite {
mut:
	t     ecs.Res[vtime.Time[vtime.Empty]]
	q     ecs.Query[Animated]
	probe ecs.ResMut[Probe]
}

fn (mut s AnimateSprite) run() ! {
	for mut a in s.q.iter_mut() {
		if a.timer.timer.tick(s.t.get().delta()).just_finished() {
			if mut atlas := a.sprite.texture_atlas {
				atlas.index = if atlas.index == a.indices.last {
					a.indices.first
				} else {
					atlas.index + 1
				}
				a.sprite.texture_atlas = atlas
				s.probe.get_mut().steps++
			}
		}
	}
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	q        ecs.Query[Animated]
	probe    ecs.ResMut[Probe]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := int(s.frames.get().count)
	if n == capture_frame {
		for a in s.q.iter_mut() {
			atlas := a.sprite.texture_atlas or { return error('a sprite lost its atlas') }
			s.probe.get_mut().shown << atlas.index
		}
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= capture_frame + 6 {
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

// placed returns where the sprite of `c` puts its whole texture: the
// texture's left, top, width and height on screen, measured from the
// sprite's top-left corner (y down). A filled sprite's texture reaches past
// its rectangle and is cropped; a fitted one lies inside. It follows the
// definitions of the scaling modes: fill scales the texture to cover the
// rectangle, fit scales it to lie inside; start is the left or top, end the
// right or bottom.
fn placed(c Case) (f32, f32, f32, f32) {
	src := match c.tex {
		.square { math.Vec2{f32(square_size[0]), f32(square_size[1])} }
		.banner { math.Vec2{f32(banner_size[0]), f32(banner_size[1])} }
		.sheet { math.Vec2{frame_px, frame_px} }
	}
	m := c.mode
	if m is sprite.Scale {
		rx := c.size.x / src.x
		ry := c.size.y / src.y
		align := match m.mode {
			.fill_start, .fit_start { f32(0) }
			.fill_end, .fit_end { f32(1) }
			else { f32(0.5) }
		}
		fit := m.mode in [.fit_center, .fit_start, .fit_end]
		f := if (rx < ry) == fit { rx } else { ry }
		w := src.x * f
		h := src.y * f
		return (c.size.x - w) * align, (c.size.y - h) * align, w, h
	}
	return 0, 0, c.size.x, c.size.y
}

fn check(p &Probe) ! {
	all := cases()
	sheets := all.filter(it.tex == .sheet).len
	if p.shown.len != sheets {
		return error('${p.shown.len} animated sprites at the capture, want ${sheets}')
	}
	// 0.1 s steps at 1/60 s frames: three or more steps each by the capture.
	if p.steps < sheets * 3 || p.shown[0] == 0 {
		return error('the atlas sprites did not animate (${p.steps} steps, frame ${p.shown[0]})')
	}
	for idx in p.shown {
		if idx != p.shown[0] {
			return error('the atlas sprites are on different frames: ${p.shown}')
		}
	}
	shot := image.decode(os.read_bytes(capture)!, .png, false)!
	bg := sample(shot, 620, -350)
	mut textured := 0
	mut empty := 0
	for i, c in all {
		cells := if c.tex == .sheet { 2 } else { 4 }
		left, top, w, h := placed(c)
		x0 := c.at.x - c.size.x / 2
		y0 := c.at.y + c.size.y / 2
		// Nine points in every texture cell, where they lie in the rectangle.
		mut seen := 0
		for k in 0 .. cells * cells * 9 {
			cx := (k / 9) % cells
			cy := k / 9 / cells
			u := (f32(cx) + 0.25 + 0.25 * f32(k % 3)) / f32(cells)
			v := (f32(cy) + 0.25 + 0.25 * f32(k % 9 / 3)) / f32(cells)
			px := left + u * w
			py := top + v * h
			if px < 3 || px > c.size.x - 3 || py < 3 || py > c.size.y - 3 {
				continue
			}
			want := texel(c.tex, p.shown[0], u, v)
			got := sample(shot, x0 + px, y0 - py)
			if distance(got, want) > 18 {
				return error('sprite ${i} "${c.label}" ${c.tex} shows ${got} at (${px}, ${py}), want ${want} (texture cell ${cx}, ${cy})')
			}
			seen++
		}
		if seen < 12 {
			return error('sprite ${i} "${c.label}": only ${seen} texture points visible')
		}
		textured += seen
		// Points of the rectangle the texture does not reach stay empty.
		for gy in 0 .. 10 {
			for gx in 0 .. 10 {
				px := c.size.x * (f32(gx) + 0.5) / 10
				py := c.size.y * (f32(gy) + 0.5) / 10
				if px > left - 4 && px < left + w + 4 && py > top - 4 && py < top + h + 4 {
					continue
				}
				got := sample(shot, x0 + px, y0 - py)
				if distance(got, bg) > 12 {
					return error('sprite ${i} "${c.label}" ${c.tex} drew ${got} at (${px}, ${py}), outside its fitted texture')
				}
				empty++
			}
		}
		// The label: light text just below the sprite.
		mut lit := 0
		for dy in 10 .. 30 {
			for dx in -60 .. 60 {
				px := sample(shot, c.at.x + f32(dx), c.at.y - c.size.y / 2 - f32(dy))
				if int(px[0]) + int(px[1]) + int(px[2]) > 600 {
					lit++
				}
			}
		}
		if lit < 20 {
			return error('sprite ${i} "${c.label}": its label did not draw (${lit} light pixels)')
		}
	}
	if empty < 100 {
		return error('only ${empty} empty points checked around fitted textures')
	}
	// Stretched sprites show all 16 (or 4) cells; cropped ones fewer.
	if textured < 1200 {
		return error('only ${textured} texture cells checked')
	}
}
