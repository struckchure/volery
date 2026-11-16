module sprite_render

import volery.pkg.math
import volery.pkg.sprite

fn test_sprite_uniform_keeps_atlas_and_flips_after_remapping() {
	u := sprite_material_uniform(&SpriteMaterial{
		source:     math.rect(16, 8, 48, 24)
		flip_x:     true
		image_size: math.Vec2{64, 32}
		target:     math.Vec2{96, 16}
		mode:       sprite.Tiled{ tile_x: true }
	}) or { panic(err) }
	assert u.source == [f32(0.75), 0.25, -0.5, 0.5]!
	assert u.tile[0] == 3
	assert u.tile[1] == 1
}

fn test_sprite_uniform_slicing_uses_shared_corner_scale() {
	u := sprite_material_uniform(&SpriteMaterial{
		source:     math.rect(0, 0, 32, 32)
		image_size: math.Vec2{32, 32}
		target:     math.Vec2{8, 24}
		mode:       sprite.Sliced{
			slicer: sprite.TextureSlicer{
				border:            sprite.BorderRect{ left: 8, right: 8, top: 8, bottom: 8 }
				center_scale_mode: sprite.Tile{ stretch_value: 2 }
			}
		}
	}) or { panic(err) }
	assert u.destination[2] == 1
	assert u.target_x == [f32(0), 4, 4, 8]!
	assert u.target_y == [f32(0), 4, 20, 24]!
	assert u.tile == [f32(2), 0, 32, 32]!
}

fn test_sprite_quad_uses_local_bounds_without_touching_entity_transform() {
	q := sprite_quad(math.rect(-16, -4, 48, 12))
	assert q.count_vertices() == 4
	assert q.indices() or { panic('missing indices') }.len() == 6
	assert q.compute_aabb() != none
}

fn test_asymmetric_flipped_slice_exchanges_destination_border_widths() {
	m := SpriteMaterial{
		source:     math.rect(0, 0, 32, 16)
		flip_x:     true
		image_size: math.Vec2{32, 16}
		target:     math.Vec2{64, 32}
		mode:       sprite.Sliced{
			slicer: sprite.TextureSlicer{
				border: sprite.BorderRect{ left: 4, right: 12, top: 2, bottom: 6 }
			}
		}
	}
	u := sprite_material_uniform(&m) or { panic(err) }
	assert u.target_x == [f32(0), 12, 60, 64]!
	assert u.source_x == [f32(0), 12, 28, 32]!
	left_boundary := map_sprite_uv(m, math.Vec2{12.0 / 64.0, 0}) or { panic(err) }
	assert left_boundary.x == f32(20.0 / 32.0)
}
