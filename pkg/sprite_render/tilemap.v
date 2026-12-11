// Sparse-grid data and mutation rules ported from the frozen Phase 6 source.
// Draws are adapted to canonical material phases, not the old MeshDraw API.
module sprite_render

import sync.stdatomic
import math as stdmath
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.sprite
import volery.pkg.transform

// Tile is one cell of a `TilemapChunk`: a rectangle of the chunk's image,
// a tint and how the tile is turned.
pub struct Tile {
pub:
	source math.Rect
	tint   color.Color = color.color_white
	// orientation rotates and mirrors the tile within its cell (Bevy's
	// `TileData::orientation`).
	orientation TileOrientation
	// flip_x and flip_y mirror the tile, after `orientation`, left to right
	// and top to bottom.
	flip_x bool
	flip_y bool
}

// shown_orientation is the tile's orientation with its flips applied.
pub fn (t Tile) shown_orientation() TileOrientation {
	mut o := t.orientation
	if t.flip_x {
		o = o.and_then(.mirror_h)
	}
	if t.flip_y {
		o = o.and_then(.mirror_h_rotate_180)
	}
	return o
}

// Tile coordinates are Y-up; source rectangles are top-left image pixels.
pub struct TilemapChunk {
pub:
	image     asset.Handle[image.Image]
	columns   int
	rows      int
	tile_size math.Vec2
mut:
	tiles    map[int]Tile
	revision u64 = 1
}

// TilemapChunk.new validates finite positive grid dimensions and the bounded cell budget
// before creating an empty sparse chunk for one image.
pub fn TilemapChunk.new(texture asset.Handle[image.Image], columns int, rows int, tile_size math.Vec2) !TilemapChunk {
	if columns <= 0 || rows <= 0 || i64(columns) * rows > 1000000
		|| !tile_size.is_finite() || tile_size.x <= 0 || tile_size.y <= 0
		|| !math.Vec2{f32(columns) * tile_size.x, f32(rows) * tile_size.y}.is_finite() {
		return error('tilemap: grid must be positive, finite and at most 1000000 cells')
	}
	return TilemapChunk{
		image:     texture
		columns:   columns
		rows:      rows
		tile_size: tile_size
		revision:  next_tile_revision()
	}
}

// Chunk revisions come from one counter, so two chunk values with the same
// revision hold the same tiles: a replaced chunk never looks unchanged.
struct TileRevisions {
mut:
	n u64 = 1
}

const tile_revisions = &TileRevisions{}

fn next_tile_revision() u64 {
	mut r := unsafe { tile_revisions }
	return stdatomic.add_u64(&r.n, 1)
}

fn (c TilemapChunk) index(x int, y int) !int {
	if x < 0 || y < 0 || x >= c.columns || y >= c.rows {
		return error('tilemap: cell out of bounds')
	}
	return y * c.columns + x
}

// set validates and replaces one grid cell. Identical writes preserve revision.
pub fn (mut c TilemapChunk) set(x int, y int, tile Tile) ! {
	key := c.index(x, y)!
	t := tile.tint.to_linear()
	if !tile.source.min.is_finite() || !tile.source.max.is_finite()
		|| tile.source.min.x < 0 || tile.source.min.y < 0
		|| tile.source.max.x <= tile.source.min.x || tile.source.max.y <= tile.source.min.y
		|| !math.Vec4{t.red, t.green, t.blue, t.alpha}.is_finite() {
		return error('tilemap: finite tint and positive finite source rectangle required')
	}
	if previous := c.tiles[key] {
		if previous == tile {
			return
		}
	}
	c.tiles[key] = tile
	c.revision = next_tile_revision()
}

// remove reports whether an occupied cell was removed; empty cells are no-ops.
pub fn (mut c TilemapChunk) remove(x int, y int) !bool {
	key := c.index(x, y)!
	if key !in c.tiles {
		return false
	}
	c.tiles.delete(key)
	c.revision = next_tile_revision()
	return true
}

// tile returns an occupied cell, or none for empty or out-of-bounds coordinates.
pub fn (c TilemapChunk) tile(x int, y int) ?Tile {
	key := c.index(x, y) or { return none }
	return c.tiles[key] or { return none }
}

// geometry_revision changes on every edit that changes a tile (no-op writes
// keep it); revisions are unique across chunks.
pub fn (c TilemapChunk) geometry_revision() u64 {
	return c.revision
}

// required supplies the transform and inherited visibility of the chunk owner.
pub fn (c TilemapChunk) required() []ecs.Required {
	return [ecs.require(transform.Transform{}), ecs.require(camera.Visibility.inherited)]
}

// bounds tightly encloses occupied cells in local Y-up space, or none if empty.
pub fn (c TilemapChunk) bounds() ?camera.Aabb {
	if c.tiles.len == 0 {
		return none
	}
	mut low := math.Vec3{f32(c.columns) * c.tile_size.x, f32(c.rows) * c.tile_size.y, 0}
	mut high := math.Vec3{}
	for key, _ in c.tiles {
		p := math.Vec3{f32(key % c.columns) * c.tile_size.x, f32(key / c.columns) * c.tile_size.y, 0}
		low = low.min(p)
		high = high.max(p + math.Vec3{c.tile_size.x, c.tile_size.y, 0})
	}
	return camera.Aabb.from_min_max(low, high)
}

// sprite_instances emits occupied cells in deterministic row-major order,
// preserving source rectangles, tint, orientation and local Y-up grid placement.
pub fn (c TilemapChunk) sprite_instances() ![]SpriteInstance {
	if c.columns <= 0 || c.rows <= 0 {
		return error('tilemap: construct a valid chunk with TilemapChunk.new')
	}
	mut keys := c.tiles.keys()
	keys.sort()
	mut out := []SpriteInstance{cap: keys.len}
	for key in keys {
		t := c.tiles[key]
		origin := math.Vec3{f32(key % c.columns) * c.tile_size.x, f32(key / c.columns) * c.tile_size.y, 0}
		flip, turns := t.shown_orientation().quarter_turns()
		if turns == 0 {
			out << SpriteInstance{
				sprite:    sprite.Sprite{
					image:       c.image
					rect:        t.source
					color:       t.tint
					flip_x:      flip
					anchor:      sprite.anchor_bottom_left
					custom_size: c.tile_size
				}
				transform: transform.Transform{
					translation: origin
				}
			}
			continue
		}
		// A turned tile is a sprite turned about the cell's centre. After an
		// odd number of quarter turns its width lies along the cell's
		// height, so its size is the cell's with the axes swapped.
		size := if turns % 2 == 1 { math.Vec2{c.tile_size.y, c.tile_size.x} } else { c.tile_size }
		out << SpriteInstance{
			sprite:    sprite.Sprite{
				image:       c.image
				rect:        t.source
				color:       t.tint
				flip_x:      flip
				custom_size: size
			}
			transform: transform.Transform{
				translation: origin + math.Vec3{c.tile_size.x / 2, c.tile_size.y / 2, 0}
				rotation:    math.quat_from_rotation_z(f32(turns) * f32(stdmath.pi / 2))
			}
		}
	}
	return out
}

// geometry retains the deterministic row-major CPU mesh API. The canonical
// adapter can batch retained tile quads; callers may also store this mesh as
// a single Mesh2d with a textured ColorMaterial.
pub fn (c TilemapChunk) geometry(image_size math.Vec2) !mesh.Mesh {
	c.validate_image_size(image_size)!
	mut positions := [][3]f32{}
	mut uvs := [][2]f32{}
	mut colors := [][4]f32{}
	mut indices := []u32{}
	mut keys := c.tiles.keys()
	keys.sort()
	for key in keys {
		t := c.tiles[key]
		x, y := f32(key % c.columns) * c.tile_size.x, f32(key / c.columns) * c.tile_size.y
		base := u32(positions.len)
		positions << [[x, y, f32(0)]!, [x + c.tile_size.x, y, f32(0)]!,
			[x + c.tile_size.x, y + c.tile_size.y, f32(0)]!, [x, y + c.tile_size.y, f32(0)]!]
		// The cell's corners (bottom left, bottom right, top right, top
		// left), as fractions from its top left, show these points of the
		// source rectangle.
		orientation := t.shown_orientation()
		extent := t.source.max - t.source.min
		for corner in [math.Vec2{0, 1}, math.Vec2{1, 1}, math.Vec2{1, 0}, math.Vec2{0, 0}] {
			p := orientation.source_uv(corner)
			uvs << [(t.source.min.x + p.x * extent.x) / image_size.x,
				(t.source.min.y + p.y * extent.y) / image_size.y]!
		}
		tint := t.tint.to_linear()
		for _ in 0 .. 4 {
			colors << [tint.red, tint.green, tint.blue, tint.alpha]!
		}
		indices << [base, base + 1, base + 2, base, base + 2, base + 3]
	}
	return mesh.Mesh.new(.triangle_list, image.RenderAssetUsages{})
		.with_inserted_attribute(mesh.attribute_position, mesh.float32x3(positions))
		.with_inserted_attribute(mesh.attribute_uv_0, mesh.float32x2(uvs))
		.with_inserted_attribute(mesh.attribute_color, mesh.float32x4(colors))
		.with_inserted_indices(mesh.indices_u32(indices))
}

fn (c TilemapChunk) validate_image_size(image_size math.Vec2) ! {
	if !image_size.is_finite() || image_size.x <= 0 || image_size.y <= 0 {
		return error('tilemap: image dimensions must be positive and finite')
	}
	for _, tile in c.tiles {
		if tile.source.max.x > image_size.x || tile.source.max.y > image_size.y {
			return error('tilemap: source exceeds image dimensions')
		}
	}
}

pub struct TilemapChunkPlugin {}

// build installs the canonical sprite adapter used by sparse chunk draws.
pub fn (p TilemapChunkPlugin) build(mut a app.App) {
	if !a.is_plugin_added[SpriteRenderPlugin]() {
		a.add_plugins(SpriteRenderPlugin{})
	}
}
