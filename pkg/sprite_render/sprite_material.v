module sprite_render

import volery.pkg.asset
import volery.pkg.color
import volery.pkg.image
import volery.pkg.material
import volery.pkg.math
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.shader
import volery.pkg.sprite

// SpriteMaterial is renderer data, never another renderer. Source rectangles
// are normalized; explicit flip axes survive Rect constructor normalization.
pub struct SpriteMaterial {
pub:
	image      asset.Handle[image.Image]
	color      color.Color = color.color_white
	source     math.Rect
	flip_x     bool
	flip_y     bool
	image_size math.Vec2
	target     math.Vec2
	mode       sprite.SpriteImageMode = sprite.Auto{}
}

pub struct SpriteMaterial2d {
pub:
	handle asset.Handle[SpriteMaterial]
}

struct SpriteMaterialUniform {
mut:
	color       [4]f32
	source      [4]f32
	destination [4]f32
	source_x    [4]f32
	source_y    [4]f32
	target_x    [4]f32
	target_y    [4]f32
	tile        [4]f32
}

fn sprite_material_uniform(m &SpriteMaterial) !SpriteMaterialUniform {
	c := m.color.to_linear()
	if !math.Vec4{c.red, c.green, c.blue, c.alpha}.is_finite()
		|| !m.source.min.is_finite() || !m.source.max.is_finite()
		|| !m.image_size.is_finite() || m.image_size.x <= 0 || m.image_size.y <= 0
		|| !m.target.is_finite() || m.target.x < 0 || m.target.y < 0 {
		return error('sprite: sampling inputs must be finite with positive image dimensions')
	}
	source := m.source.size()
	if source.x < 0 || source.y < 0 {
		return error('sprite: source rectangle must be normalized; use explicit flip axes')
	}
	start_x := if m.flip_x { m.source.max.x } else { m.source.min.x }
	start_y := if m.flip_y { m.source.max.y } else { m.source.min.y }
	mut u := SpriteMaterialUniform{
		color:       [c.red, c.green, c.blue, c.alpha]!
		source:      [start_x / m.image_size.x, start_y / m.image_size.y,
			(if m.flip_x { -source.x } else { source.x }) / m.image_size.x,
			(if m.flip_y { -source.y } else { source.y }) / m.image_size.y]!
		destination: [m.target.x, m.target.y, f32(0), f32(0)]!
		tile:        [f32(1), 1, 0, 0]!
	}
	match m.mode {
		sprite.Sliced {
			layout := m.mode.slicer.layout(source, m.target)!
			u.destination[2] = 1
			u.source_x = layout.x.source
			u.source_y = layout.y.source
			u.target_x = layout.x.destination
			u.target_y = layout.y.destination
			// Reflect both knot sets for asymmetric flipped borders (frozen
			// Phase 6 mapping rule), not merely the final texture rectangle.
			if m.flip_x {
				u.source_x = [f32(0), source.x - layout.x.source[2], source.x - layout.x.source[1],
					source.x]!
				u.target_x = [f32(0), m.target.x - layout.x.destination[2],
					m.target.x - layout.x.destination[1], m.target.x]!
			}
			if m.flip_y {
				u.source_y = [f32(0), source.y - layout.y.source[2], source.y - layout.y.source[1],
					source.y]!
				u.target_y = [f32(0), m.target.y - layout.y.destination[2],
					m.target.y - layout.y.destination[1], m.target.y]!
			}
			center := m.mode.slicer.center_scale_mode
			sides := m.mode.slicer.sides_scale_mode
			u.tile = [f32(0), 0, source.x, source.y]!
			if center is sprite.Tile {
				u.tile[0] = center.stretch_value
			}
			if sides is sprite.Tile {
				u.tile[1] = sides.stretch_value
			}
		}
		sprite.Tiled {
			repeats := m.mode.repeats(source, m.target)!
			u.tile = [repeats.x, repeats.y, f32(0), f32(0)]!
		}
		else {}
	}
	return u
}

fn prepare_sprite_material(m &SpriteMaterial, mut _ render.RenderContext) !pbr.PreparedMaterial {
	if m.image_size.x <= 0 || m.image_size.y <= 0 {
		return error('sprite: texture dimensions must be positive')
	}
	u := sprite_material_uniform(m)!
	return pbr.PreparedMaterial{
		uniforms:       [material.UniformBlock{
			binding: shader.ub_material_first
			bytes:   unsafe { (&u8(&u)).vbytes(int(sizeof(SpriteMaterialUniform))).clone() }
		}]
		image_bindings: [pbr.MaterialImageBinding{
			image_key:    render.asset_key(m.image.id)
			view_slot:    shader.view_material_first
			sampler_slot: shader.sampler_material_first
			dimension:    .d2
		}]
		alpha_mode:     .blend
	}
}
