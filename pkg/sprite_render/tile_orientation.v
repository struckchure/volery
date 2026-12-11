// Tile orientations (Bevy's `tilemap_chunk/tile_orientation.rs`).
module sprite_render

import volery.pkg.math

// TileOrientation is one of the eight ways to show a tile: mirrored
// horizontally and/or vertically, and/or rotated in steps of 90 degrees
// (Bevy's `TileOrientation`). Rotation is counter-clockwise.
//
// The value's bits, from the most significant, are:
// - bit 2: the tile is mirrored horizontally (left and right swapped)
// - bit 1: the tile is mirrored vertically (top and bottom swapped)
// - bit 0: the tile is mirrored diagonally (top-right and bottom-left
//   corners swapped)
// in that order, in UV coordinates (y grows downwards there and upwards in
// the world, so the order differs between the two).
//
// The values start with the default, then successive 90 degree rotations,
// then the horizontally mirrored tile and its successive rotations. Shifted
// left by 29 they are the flip bits of a tile index in a Tiled map.
pub enum TileOrientation as u8 {
	default             = 0b000
	rotate_90           = 0b011
	rotate_180          = 0b110
	rotate_270          = 0b101
	mirror_h            = 0b100
	mirror_h_rotate_90  = 0b001
	mirror_h_rotate_180 = 0b010
	mirror_h_rotate_270 = 0b111
}

const tile_mirror_h_bit = u8(0b100)
const tile_mirror_v_bit = u8(0b010)
const tile_mirror_d_bit = u8(0b001)

// TileOrientation.from_bools is the orientation with the given mirrors.
pub fn TileOrientation.from_bools(mirror_h bool, mirror_v bool, mirror_d bool) TileOrientation {
	mut bits := u8(0)
	if mirror_h {
		bits |= tile_mirror_h_bit
	}
	if mirror_v {
		bits |= tile_mirror_v_bit
	}
	if mirror_d {
		bits |= tile_mirror_d_bit
	}
	return unsafe { TileOrientation(bits) }
}

// flips_h reports whether the tile is mirrored horizontally.
pub fn (o TileOrientation) flips_h() bool {
	return u8(o) & tile_mirror_h_bit != 0
}

// flips_v reports whether the tile is mirrored vertically.
pub fn (o TileOrientation) flips_v() bool {
	return u8(o) & tile_mirror_v_bit != 0
}

// flips_d reports whether the tile is mirrored diagonally.
pub fn (o TileOrientation) flips_d() bool {
	return u8(o) & tile_mirror_d_bit != 0
}

// inverse is the orientation that undoes this one (each orientation taken
// as the transform from the default to it).
pub fn (o TileOrientation) inverse() TileOrientation {
	return match o {
		.rotate_90 { TileOrientation.rotate_270 }
		.rotate_270 { .rotate_90 }
		else { o }
	}
}

// apply_to_ivec2 applies the orientation, as the transform from the default
// to it, to a position (y up).
pub fn (o TileOrientation) apply_to_ivec2(pos math.IVec2) math.IVec2 {
	mut x := pos.x
	// To y-down coordinates (as UVs and Tiled use)
	mut y := -pos.y
	if o.flips_d() {
		x, y = y, x
	}
	if o.flips_h() {
		x = -x
	}
	if o.flips_v() {
		y = -y
	}
	// and back to y-up
	return math.IVec2{x, -y}
}

// and_then is the orientation with the effect of applying this one, then
// `then`.
pub fn (o TileOrientation) and_then(then TileOrientation) TileOrientation {
	mut mirror_h := o.flips_h()
	mut mirror_v := o.flips_v()
	mut mirror_d := o.flips_d()
	if then.flips_d() {
		mirror_d = !mirror_d
		mirror_h, mirror_v = mirror_v, mirror_h
	}
	if then.flips_h() {
		mirror_h = !mirror_h
	}
	if then.flips_v() {
		mirror_v = !mirror_v
	}
	return TileOrientation.from_bools(mirror_h, mirror_v, mirror_d)
}

// str is Bevy's `Display` name of the orientation.
pub fn (o TileOrientation) str() string {
	return match o {
		.default { 'Default' }
		.rotate_90 { 'Rotate90' }
		.rotate_180 { 'Rotate180' }
		.rotate_270 { 'Rotate270' }
		.mirror_h { 'MirrorX' }
		.mirror_h_rotate_90 { 'MirrorXRotate90' }
		.mirror_h_rotate_180 { 'MirrorXRotate180' }
		.mirror_h_rotate_270 { 'MirrorXRotate270' }
	}
}

// source_uv maps a point of the shown tile to the point of the tile's image
// it shows, both as fractions from the top left (Bevy's tilemap chunk
// shader: mirror horizontally, then vertically, then diagonally).
pub fn (o TileOrientation) source_uv(uv math.Vec2) math.Vec2 {
	mut u := uv.x
	mut v := uv.y
	if o.flips_h() {
		u = 1 - u
	}
	if o.flips_v() {
		v = 1 - v
	}
	if o.flips_d() {
		u, v = v, u
	}
	return math.Vec2{u, v}
}

// quarter_turns splits the orientation into a horizontal flip followed by a
// number of counter-clockwise quarter turns, which is how a sprite shows it.
pub fn (o TileOrientation) quarter_turns() (bool, int) {
	return match o {
		.default { false, 0 }
		.rotate_90 { false, 1 }
		.rotate_180 { false, 2 }
		.rotate_270 { false, 3 }
		.mirror_h { true, 0 }
		.mirror_h_rotate_90 { true, 1 }
		.mirror_h_rotate_180 { true, 2 }
		.mirror_h_rotate_270 { true, 3 }
	}
}
