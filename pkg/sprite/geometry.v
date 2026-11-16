// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
module sprite

import volery.pkg.image
import volery.pkg.math

// CPU sampling intent, not extracted render data. Flipped source axes have
// min > max. Bounds are local Y-up; fit may occupy less than the footprint.
pub struct SpriteGeometry {
pub:
	source math.Rect
	bounds math.Rect
}

// geometry resolves fit/fill and sampling flips without emitting render data.
pub fn (s Sprite) geometry(image_size ?math.Vec2, layout ?image.TextureAtlasLayout) !SpriteGeometry {
	mut source := s.source_rect(image_size, layout)!
	size := s.size(image_size, layout)!
	mut bounds := anchored_rect(size, s.anchor)!
	source_size := source.size()
	match s.image_mode {
		Auto {}
		Scale {
			if source_size.x > 0 && source_size.y > 0 && size.x > 0 && size.y > 0 {
				mode := s.image_mode.mode
				fit := mode in [.fit_center, .fit_start, .fit_end]
				rx := size.x / source_size.x
				ry := size.y / source_size.y
				factor := if fit { f32_min(rx, ry) } else { -f32_min(-rx, -ry) }
				align := match mode {
					.fill_start, .fit_start { f32(0) }
					.fill_end, .fit_end { f32(1) }
					else { f32(0.5) }
				}
				if fit {
					used := math.Vec2{source_size.x * factor, source_size.y * factor}
					left := bounds.min.x + (size.x - used.x) * align
					top := bounds.max.y - (size.y - used.y) * align
					bounds = math.rect(left, top - used.y, left + used.x, top)
				} else {
					used := math.Vec2{size.x / factor, size.y / factor}
					source.min.x += (source_size.x - used.x) * align
					source.min.y += (source_size.y - used.y) * align
					source.max = math.Vec2{source.min.x + used.x, source.min.y + used.y}
				}
			}
		}
		Sliced {
			s.image_mode.slicer.layout(source_size, size)!
		}
		Tiled {
			validate_stretch(s.image_mode.stretch_value)!
		}
	}
	if s.flip_x {
		source.min.x, source.max.x = source.max.x, source.min.x
	}
	if s.flip_y {
		source.min.y, source.max.y = source.max.y, source.min.y
	}
	return SpriteGeometry{source, bounds}
}

// repeats reports source spans per axis. Disabled axes and threshold equality stretch once.
pub fn (t Tiled) repeats(source math.Vec2, target math.Vec2) !math.Vec2 {
	validate_size(source)!
	validate_size(target)!
	validate_stretch(t.stretch_value)!
	return math.Vec2{repeat_axis(t.tile_x, source.x, target.x, t.stretch_value), repeat_axis(t.tile_y, source.y, target.y, t.stretch_value)}
}

fn repeat_axis(enabled bool, source f32, target f32, stretch f32) f32 {
	if enabled && source > 0 && target > source * stretch {
		return target / (source * stretch)
	}
	return 1
}
