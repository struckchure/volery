// tilemap_chunk_orientation (Bevy's `examples/2d/tilemap_chunk_orientation.rs`):
// a tilemap chunk with every tile orientation (rotated, mirrored), one per
// column, and different tiles, colours and alpha per row; the top row is
// left empty.
//
// Differs from Bevy: Volery's `TilemapChunk` is a sparse grid of `Tile`s cut
// from one image by source rectangles (Bevy's is a tile-data component over
// an array texture drawn in one call), so an invisible tile is a cell left
// unset; a generated two-tile image stands in for `textures/arrow.png` (not
// in the repository).
//
// Bounded run: it checks every pixel block of the two lowest rows against
// the tile image turned by the column's orientation, the tints of the
// coloured rows, the blended rows and the empty top row.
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
import volery.pkg.sprite_render
import volery.pkg.transform
import volery.pkg.window

const capture = 'build/tilemap_chunk_orientation.png'

const win_w = 800
const win_h = 600

// The chunk is 8 x 8 tiles of 64 pixels; a tile's image is 16 x 16.
const chunk_size = 8
const tile_display_size = 64
const tile_px = 16

// We'll use each possible orientation, one per column.
const orientations = [sprite_render.TileOrientation.default, .rotate_90, .rotate_180, .rotate_270,
	.mirror_h, .mirror_h_rotate_90, .mirror_h_rotate_180, .mirror_h_rotate_270]

// A different colour and alpha on each row: linear RGBA.
const colors = [[f32(1), 1, 1, 1]!, [f32(1), 0, 0, 1]!, [f32(0), 1, 0, 1]!, [f32(0), 0, 1, 1]!,
	[f32(1), 0, 0, 0.25]!, [f32(0), 1, 0, 0.25]!, [f32(0), 0, 1, 0.25]!, [f32(1), 1, 1, 0.5]!]

const clear = [f32(0.5), 0.5, 0.9]!

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'tilemap_chunk_orientation'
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
	a.add_plugins(sprite_render.TilemapChunkPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.insert_resource(camera.ClearColor{color.srgb(clear[0], clear[1], clear[2])})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('tilemap_chunk_orientation exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('tilemap_chunk_orientation: ${err}')
		exit(1)
	}
	println('TILEMAP_CHUNK_ORIENTATION_PASS: eight orientations, two tiles, tints, alpha and an empty row')
}

// arrow reports whether pixel (x, y) of tile `index` is drawn: an arrow
// pointing up with a block in the top left corner, which no mirror or turn
// maps onto itself. Tile 1 also has a bar along the bottom.
fn arrow(index int, x int, y int) bool {
	if x >= 1 && x <= 3 && y >= 1 && y <= 3 {
		return true
	}
	// The head: rows 2..7, widening by one pixel a row from the centre.
	if y >= 2 && y <= 7 && x >= 9 - y && x <= 6 + y {
		return true
	}
	// The shaft
	if y > 7 && y <= 12 && x >= 7 && x <= 8 {
		return true
	}
	return index == 1 && y >= 13 && y <= 14 && x >= 2 && x <= 13
}

// tileset_image holds the two tiles stacked, white on transparent, as
// Bevy's `arrow.png` holds two stacked tile images.
fn tileset_image() image.Image {
	mut img := image.Image.new(tile_px, tile_px * 2, .rgba8_unorm_srgb)
	for index in 0 .. 2 {
		for y in 0 .. tile_px {
			for x in 0 .. tile_px {
				o := ((index * tile_px + y) * tile_px + x) * 4
				on := arrow(index, x, y)
				img.data[o] = 255
				img.data[o + 1] = 255
				img.data[o + 2] = 255
				img.data[o + 3] = if on { u8(255) } else { u8(0) }
			}
		}
	}
	// Bevy's example uses `ImagePlugin::default_nearest`.
	img.sampler = image.ImageSampler{
		is_default: false
	}
	return img
}

struct Setup {
mut:
	commands ecs.Commands
	images   ecs.ResMut[asset.Assets[image.Image]]
}

fn (mut s Setup) run() ! {
	tileset := s.images.get_mut().add(tileset_image())
	mut chunk := sprite_render.TilemapChunk.new(tileset, chunk_size, chunk_size, math.Vec2{tile_display_size, tile_display_size})!
	for row in 0 .. chunk_size {
		// The last (top) row is invisible.
		if row == 7 {
			continue
		}
		for col in 0 .. chunk_size {
			// Alternate tiles per row.
			index := row % 2
			c := colors[row]
			chunk.set(col, row, sprite_render.Tile{
				source:      math.rect(0, f32(index * tile_px), tile_px, f32((index + 1) * tile_px))
				tint:        color.linear_rgba(c[0], c[1], c[2], c[3])
				orientation: orientations[col]
			})!
		}
	}
	// A chunk's origin is its bottom left corner; Bevy's is its centre.
	half := f32(chunk_size * tile_display_size) / 2
	s.commands.spawn(chunk).insert(transform.from_xyz(-half, -half, 0))
	s.commands.spawn(camera.Camera2d{}).insert(render.Tonemapping.none)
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
	if n == 12 {
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= 18 {
		s.exit.write(app.AppExit.success())
	}
}

// srgb8 encodes a linear value as an sRGB byte.
fn srgb8(v f32) int {
	c := if v <= 0.0031308 { v * 12.92 } else { 1.055 * f32(stdmath.pow(v, 1 / 2.4)) - 0.055 }
	return int(stdmath.round(c * 255))
}

fn linear(srgb f32) f32 {
	return if srgb <= 0.04045 {
		srgb / 12.92
	} else {
		f32(stdmath.pow((srgb + 0.055) / 1.055, 2.4))
	}
}

// expected is the colour of a tile pixel of row `row`: the row's colour
// blended over the clear colour by its alpha where the tile is drawn, the
// clear colour elsewhere.
fn expected(row int, on bool) [3]int {
	mut out := [3]int{}
	for c in 0 .. 3 {
		back := linear(clear[c])
		v := if on { back + (colors[row][c] - back) * colors[row][3] } else { back }
		out[c] = srgb8(v)
	}
	return out
}

fn check() ! {
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	scale := f32(img.width) / f32(win_w)
	left := (f32(win_w) - f32(chunk_size * tile_display_size)) / 2
	top := (f32(win_h) - f32(chunk_size * tile_display_size)) / 2
	block := f32(tile_display_size) / f32(tile_px)
	for row in 0 .. chunk_size {
		for col in 0 .. chunk_size {
			mut wrong := 0
			mut first := ''
			// Every pixel block of the shown tile, sampled at its centre.
			for by in 0 .. tile_px {
				for bx in 0 .. tile_px {
					q := math.Vec2{(f32(bx) + 0.5) / f32(tile_px), (f32(by) + 0.5) / f32(tile_px)}
					src := orientations[col].source_uv(q)
					on := row != 7 && arrow(row % 2, int(src.x * tile_px), int(src.y * tile_px))
					want := expected(row, on)
					// Rows count from the bottom of the chunk.
					x := left + f32(col * tile_display_size) + (f32(bx) + 0.5) * block
					y := top + f32((chunk_size - 1 - row) * tile_display_size) + (f32(by) + 0.5) * block
					got := img.pixel_rgba8(u32(x * scale), u32(y * scale))
					for c in 0 .. 3 {
						d := int(got[c]) - want[c]
						if d > 6 || d < -6 {
							wrong++
							if first == '' {
								first = 'block (${bx}, ${by}) is ${got}, want ${want}'
							}
							break
						}
					}
				}
			}
			if wrong > 0 {
				return error('row ${row}, ${orientations[col]}: ${wrong} of 256 blocks differ; ${first}')
			}
		}
	}
}
