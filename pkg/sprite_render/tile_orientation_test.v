module sprite_render

import math as stdmath
import volery.pkg.asset
import volery.pkg.image
import volery.pkg.math
import volery.pkg.mesh

// Ports of the tests in Bevy's `tile_orientation.rs`, then the two ways a
// chunk shows an orientation.

struct Case {
	orientation TileOrientation
	mirror_h    bool
	mirror_v    bool
	mirror_d    bool
}

const cases = [
	Case{.default, false, false, false},
	Case{.rotate_90, false, true, true},
	Case{.rotate_180, true, true, false},
	Case{.rotate_270, true, false, true},
	Case{.mirror_h, true, false, false},
	Case{.mirror_h_rotate_90, false, false, true},
	Case{.mirror_h_rotate_180, false, true, false},
	Case{.mirror_h_rotate_270, true, true, true},
]

fn test_mirror_and_swap_bits_should_extract_correctly() {
	for c in cases {
		assert c.orientation.flips_h() == c.mirror_h
		assert c.orientation.flips_v() == c.mirror_v
		assert c.orientation.flips_d() == c.mirror_d
	}
	assert Tile{}.orientation == .default
}

fn test_from_bools_should_give_correct_orientation() {
	for c in cases {
		from_bools := TileOrientation.from_bools(c.mirror_h, c.mirror_v, c.mirror_d)
		assert from_bools == c.orientation
		bits := u8(from_bools)
		assert (bits & 0b100 != 0) == c.mirror_h
		assert (bits & 0b010 != 0) == c.mirror_v
		assert (bits & 0b001 != 0) == c.mirror_d
	}
}

fn test_applying_transform_and_then_inverse_transform_should_yield_default() {
	for c in cases {
		assert c.orientation.and_then(c.orientation.inverse()) == .default
	}
}

// A point without any symmetry under the mirrors or quarter turns.
const from_pos = math.IVec2{1, 2}

fn test_applying_to_pos_should_give_correct_new_pos() {
	// Where `from_pos` goes under each orientation (Bevy's table).
	ends := [math.IVec2{1, 2}, math.IVec2{-2, 1}, math.IVec2{-1, -2}, math.IVec2{2, -1},
		math.IVec2{-1, 2}, math.IVec2{-2, -1}, math.IVec2{1, -2}, math.IVec2{2, 1}]
	for i, c in cases {
		got := c.orientation.apply_to_ivec2(from_pos)
		assert got == ends[i], '${c.orientation} should map ${from_pos} to ${ends[i]}, got ${got}'
	}
}

fn test_applying_transform_then_inverse_should_leave_pos_unaltered() {
	for c in cases {
		there := c.orientation.apply_to_ivec2(from_pos)
		assert c.orientation.inverse().apply_to_ivec2(there) == from_pos
		back := c.orientation.inverse().apply_to_ivec2(from_pos)
		assert c.orientation.apply_to_ivec2(back) == from_pos
	}
}

fn test_applying_a_pair_one_by_one_matches_the_combined_orientation() {
	for first in cases {
		for second in cases {
			combined := first.orientation.and_then(second.orientation)
			assert second.orientation.apply_to_ivec2(first.orientation.apply_to_ivec2(from_pos)) == combined.apply_to_ivec2(from_pos)
		}
	}
}

fn test_display_names_are_bevys() {
	assert TileOrientation.default.str() == 'Default'
	assert TileOrientation.rotate_270.str() == 'Rotate270'
	assert TileOrientation.mirror_h_rotate_90.str() == 'MirrorXRotate90'
}

fn near(a math.Vec2, b math.Vec2) bool {
	return (a - b).length() < 1e-5
}

// shown_at is where a point of the tile's image (fractions from its top
// left) is shown in the cell, found from `apply_to_ivec2`'s rule on
// positions about the centre (y up).
fn shown_at(o TileOrientation, source math.Vec2) math.Vec2 {
	p := o.apply_to_ivec2(math.IVec2{i32(stdmath.round(source.x * 8 - 4)), i32(stdmath.round(4 - source.y * 8))})
	return math.Vec2{(f32(p.x) + 4) / 8, (4 - f32(p.y)) / 8}
}

fn test_source_uv_is_the_inverse_of_the_position_transform() {
	// A point of the image shown at `q` means the cell samples it there.
	for c in cases {
		for source in [math.Vec2{0.125, 0.25}, math.Vec2{0.75, 0.125}, math.Vec2{1, 0}] {
			q := shown_at(c.orientation, source)
			assert near(c.orientation.source_uv(q), source), '${c.orientation}: ${source} shown at ${q}'
		}
	}
	// Rotate90 is counter-clockwise: the image's top right is shown top left.
	assert near(TileOrientation.rotate_90.source_uv(math.Vec2{0, 0}), math.Vec2{1, 0})
	assert near(TileOrientation.mirror_h.source_uv(math.Vec2{0, 0}), math.Vec2{1, 0})
	assert near(TileOrientation.mirror_h.source_uv(math.Vec2{0, 1}), math.Vec2{1, 1})
}

fn test_quarter_turns_show_the_same_tile_as_source_uv() {
	// A sprite flipped left to right, then turned counter-clockwise: undo the
	// turns (clockwise, about the centre), then the flip.
	for c in cases {
		flip, turns := c.orientation.quarter_turns()
		for q in [math.Vec2{0.125, 0.25}, math.Vec2{0.75, 0.125}, math.Vec2{0, 0}] {
			mut p := q
			for _ in 0 .. turns {
				p = math.Vec2{1 - p.y, p.x}
			}
			if flip {
				p = math.Vec2{1 - p.x, p.y}
			}
			assert near(p, c.orientation.source_uv(q)), '${c.orientation} at ${q}: sprite ${p}, uv ${c.orientation.source_uv(q)}'
		}
	}
}

fn test_flips_combine_with_the_orientation() {
	assert Tile{}.shown_orientation() == .default
	assert Tile{ flip_x: true }.shown_orientation() == .mirror_h
	assert Tile{ flip_y: true }.shown_orientation() == .mirror_h_rotate_180
	assert Tile{ flip_x: true, flip_y: true }.shown_orientation() == .rotate_180
	assert Tile{ orientation: .rotate_90, flip_x: true }.shown_orientation() == TileOrientation.rotate_90.and_then(.mirror_h)
	assert Tile{ orientation: .rotate_90 }.shown_orientation() == .rotate_90
}

fn test_chunk_geometry_and_sprites_follow_the_orientation() {
	mut chunk := TilemapChunk.new(asset.Handle[image.Image]{}, 2, 1, math.Vec2{8, 16}) or {
		panic(err)
	}
	source := math.rect(16, 0, 32, 16)
	chunk.set(0, 0, Tile{ source: source }) or { panic(err) }
	chunk.set(1, 0, Tile{ source: source, orientation: .rotate_90 }) or { panic(err) }
	// A changed orientation is a change.
	revision := chunk.geometry_revision()
	chunk.set(1, 0, Tile{ source: source, orientation: .rotate_90 }) or { panic(err) }
	assert chunk.geometry_revision() == revision
	chunk.set(1, 0, Tile{ source: source, orientation: .rotate_270 }) or { panic(err) }
	assert chunk.geometry_revision() == revision + 1
	chunk.set(1, 0, Tile{ source: source, orientation: .rotate_90 }) or { panic(err) }

	m := chunk.geometry(math.Vec2{64, 16}) or { panic(err) }
	uvs := m.attribute(mesh.attribute_uv_0) or { panic('no uvs') }
	values := uvs.as_float2() or { panic('uvs are not float2') }
	// Default: bottom left, bottom right, top right, top left of the source.
	assert values[0] == [f32(0.25), 1]!
	assert values[1] == [f32(0.5), 1]!
	assert values[2] == [f32(0.5), 0]!
	assert values[3] == [f32(0.25), 0]!
	// Rotate90: the cell's top left shows the source's top right, its bottom
	// left the source's top left.
	assert values[4] == [f32(0.25), 0]!
	assert values[5] == [f32(0.25), 1]!
	assert values[6] == [f32(0.5), 1]!
	assert values[7] == [f32(0.5), 0]!

	instances := chunk.sprite_instances() or { panic(err) }
	assert instances.len == 2
	// The plain tile is as before: anchored bottom left at the cell's origin.
	assert instances[0].transform.translation == math.Vec3{}
	assert instances[0].transform.rotation == math.Quat{0, 0, 0, 1}
	assert instances[0].sprite.custom_size or { panic('size') } == math.Vec2{8, 16}
	// The turned tile is centred in its cell, turned a quarter, with its
	// size's axes swapped so that it still fills the 8 x 16 cell.
	turned := instances[1]
	assert turned.transform.translation == math.Vec3{12, 8, 0}
	assert turned.sprite.custom_size or { panic('size') } == math.Vec2{16, 8}
	assert !turned.sprite.flip_x
	want := math.quat_from_rotation_z(f32(stdmath.pi / 2))
	assert stdmath.abs(turned.transform.rotation.z - want.z) < 1e-6
	assert stdmath.abs(turned.transform.rotation.w - want.w) < 1e-6
}
