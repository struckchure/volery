// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
module sprite

import volery.pkg.math

pub type SpriteImageMode = Auto | Scale | Sliced | Tiled

pub struct Auto {}

// Start/end align to top-left/bottom-right in pixel coordinates.
pub enum SpriteScalingMode {
	fill_center
	fill_start
	fill_end
	fit_center
	fit_start
	fit_end
}

pub struct Scale {
pub:
	mode SpriteScalingMode
}

pub struct Sliced {
pub:
	slicer TextureSlicer
}

pub struct Tiled {
pub:
	tile_x        bool
	tile_y        bool
	stretch_value f32 = 1
}

pub type SliceScaleMode = Stretch | Tile

pub struct Stretch {}

pub struct Tile {
pub:
	stretch_value f32 = 1
}

// BorderRect uses source-image pixels, not normalized UV coordinates.
pub struct BorderRect {
pub:
	left   f32
	right  f32
	top    f32
	bottom f32
}

pub struct TextureSlicer {
pub:
	border            BorderRect
	center_scale_mode SliceScaleMode = Stretch{}
	sides_scale_mode  SliceScaleMode = Stretch{}
	max_corner_scale  f32            = 1
}

pub struct SliceAxis {
pub:
	source      [4]f32
	destination [4]f32
}

pub struct SliceLayout {
pub:
	x SliceAxis
	y SliceAxis
}

// layout produces breakpoints, not meshes or rendered pixels. Destination
// corners shrink together when the target cannot accommodate both borders.
pub fn (s TextureSlicer) layout(source math.Vec2, target math.Vec2) !SliceLayout {
	validate_size(source)!
	validate_size(target)!
	b := s.border
	for value in [b.left, b.right, b.top, b.bottom, s.max_corner_scale] {
		if !math.Vec2{value, value}.is_finite() || value < 0 {
			return error('slice borders and corner scale must be finite and non-negative')
		}
	}
	if b.left + b.right > source.x || b.top + b.bottom > source.y {
		return error('slice borders exceed the source size')
	}
	validate_slice_mode(s.center_scale_mode)!
	validate_slice_mode(s.sides_scale_mode)!
	mut factor := s.max_corner_scale
	if b.left + b.right > 0 {
		factor = f32_min(factor, target.x / (b.left + b.right))
	}
	if b.top + b.bottom > 0 {
		factor = f32_min(factor, target.y / (b.top + b.bottom))
	}
	return SliceLayout{
		x: SliceAxis{[f32(0), b.left, source.x - b.right, source.x]!, [f32(0), b.left * factor,
			target.x - b.right * factor, target.x]!}
		y: SliceAxis{[f32(0), b.top, source.y - b.bottom, source.y]!, [f32(0), b.top * factor,
			target.y - b.bottom * factor, target.y]!}
	}
}

fn validate_slice_mode(mode SliceScaleMode) ! {
	if mode is Tile {
		validate_stretch(mode.stretch_value)!
	}
}

fn validate_stretch(value f32) ! {
	if !math.Vec2{value, value}.is_finite() || value <= 0 {
		return error('tile stretch_value must be finite and positive')
	}
}

fn f32_min(a f32, b f32) f32 {
	return if a < b { a } else { b }
}
