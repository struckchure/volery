// Ported from frozen Phase 6–7 source (azm30nebw2pf), integration slice I2.
module sprite

import volery.pkg.color
import volery.pkg.image
import volery.pkg.math
import math as stdmath

fn test_defaults_and_size() {
	s := Sprite{}
	assert s.color == color.color_white
	assert !s.flip_x && !s.flip_y
	assert s.anchor == anchor_center
	assert s.image_mode is Auto
	assert s.texture_atlas == none
	assert s.custom_size == none
	assert s.rect == none
	assert s.size(math.Vec2{40, 20}, none)! == math.Vec2{40, 20}
	assert calculate_bounds_2d(s, math.Vec2{40, 20}, none)! == math.rect(-20, -10, 20, 10)
}

fn test_bounds_reject_nonfinite_anchors_and_finite_overflow() {
	for anchor in [math.Vec2{f32(stdmath.nan()), 0}, math.Vec2{f32(stdmath.inf(1)), 0},
		math.Vec2{3.0e38, 0}] {
		s := Sprite{ anchor: Anchor{anchor}, custom_size: math.Vec2{4, 4} }
		if _ := calculate_bounds_2d(s, math.Vec2{4, 4}, none) {
			assert false, 'nonfinite or overflowing bounds must fail'
		}
		if _ := s.geometry(math.Vec2{4, 4}, none) {
			assert false, 'geometry must reject nonfinite bounds too'
		}
	}
}

fn test_atlas_rect_precedence() {
	l := image.TextureAtlasLayout.from_grid([u32(20), 10]!, 3, 2, none, none)
	mut s := Sprite{ texture_atlas: TextureAtlas{ index: 4 } }
	assert s.source_rect(none, l)! == math.rect(20, 10, 40, 20)
	s.rect = math.rect(1, 2, 8, 9)
	assert s.source_rect(none, l)! == math.rect(21, 12, 28, 19)
	assert s.size(none, l)! == math.Vec2{7, 7}
	s.texture_atlas = none
	assert s.source_rect(none, none)! == math.rect(1, 2, 8, 9)
	s.custom_size = math.Vec2{80, 30}
	assert s.size(none, none)! == math.Vec2{80, 30}
}

fn test_anchors_and_flips_do_not_change_bounds() {
	for anchor in [anchor_center, anchor_bottom_left, anchor_bottom_center, anchor_bottom_right,
		anchor_center_left, anchor_center_right, anchor_top_left, anchor_top_center, anchor_top_right,
		Anchor{math.Vec2{2, -1}}] {
		mut s := Sprite{
			anchor:      anchor
			custom_size: math.Vec2{40, 20}
		}
		expected := math.rect_from_center_size(math.Vec2{-40 * anchor.value.x, -20 * anchor.value.y},
			math.Vec2{40, 20})
		for flips in [[false, false]!, [true, false]!, [false, true]!, [true, true]!] {
			s.flip_x = flips[0]
			s.flip_y = flips[1]
			g := s.geometry(math.Vec2{8, 4}, none)!
			assert g.bounds == expected
			assert calculate_bounds_2d(s, none, none)! == expected
			assert g.source.min.x == if s.flip_x { f32(8) } else { f32(0) }
			assert g.source.max.x == if s.flip_x { f32(0) } else { f32(8) }
			assert g.source.min.y == if s.flip_y { f32(4) } else { f32(0) }
			assert g.source.max.y == if s.flip_y { f32(0) } else { f32(4) }
		}
	}
}

fn test_scale_modes() {
	for i, mode in [SpriteScalingMode.fill_start, .fill_center, .fill_end] {
		s := Sprite{ custom_size: math.Vec2{100, 100}, image_mode: Scale{mode} }
		g := s.geometry(math.Vec2{200, 100}, none)!
		assert g.source == math.rect(f32(i * 50), 0, f32(i * 50 + 100), 100)
		assert g.bounds == math.rect(-50, -50, 50, 50)
	}
	for i, mode in [SpriteScalingMode.fit_start, .fit_center, .fit_end] {
		s := Sprite{ custom_size: math.Vec2{100, 100}, image_mode: Scale{mode} }
		g := s.geometry(math.Vec2{200, 100}, none)!
		assert g.source == math.rect(0, 0, 200, 100)
		assert g.bounds == math.rect(-50, f32(-i * 25), 50, f32(50 - i * 25))
		assert calculate_bounds_2d(s, none, none)! == math.rect(-50, -50, 50, 50)
	}
	s := Sprite{ custom_size: math.Vec2{0, 10}, image_mode: Scale{.fill_center} }
	assert s.geometry(math.Vec2{0, 0}, none)!.bounds == math.rect(0, -5, 0, 5)
}

fn test_slice_layout_and_tiling() {
	slicer := TextureSlicer{
		border:            BorderRect{ left: 10, right: 20, top: 5, bottom: 15 }
		center_scale_mode: Tile{2}
	}
	l := slicer.layout(math.Vec2{100, 80}, math.Vec2{200, 160})!
	assert l.x.source == [f32(0), 10, 80, 100]!
	assert l.x.destination == [f32(0), 10, 180, 200]!
	assert l.y.destination == [f32(0), 5, 145, 160]!
	small := slicer.layout(math.Vec2{100, 80}, math.Vec2{15, 80})!
	assert small.x.destination == [f32(0), 5, 5, 15]!
	assert small.y.destination == [f32(0), 2.5, 72.5, 80]!
	assert TextureSlicer{}.layout(math.Vec2{}, math.Vec2{})!.x.source == [f32(0), 0, 0, 0]!
	t := Tiled{ tile_x: true, stretch_value: 2 }
	assert t.repeats(math.Vec2{10, 10}, math.Vec2{20, 100})! == math.Vec2{1, 1}
	assert t.repeats(math.Vec2{10, 10}, math.Vec2{50, 100})! == math.Vec2{2.5, 1}
	for mode in [SpriteImageMode(Sliced{slicer}), SpriteImageMode(t)] {
		s := Sprite{ custom_size: math.Vec2{200, 160}, image_mode: mode }
		assert s.geometry(math.Vec2{100, 80}, none)!.bounds == math.rect(-100, -80, 100, 80)
	}
}

fn test_unavailable_and_invalid_inputs_are_explicit() {
	if _ := (Sprite{}).source_rect(none, none) {
		assert false
	}
	s := Sprite{ texture_atlas: TextureAtlas{ index: -1 } }
	if _ := s.source_rect(math.Vec2{10, 10}, none) {
		assert false
	}
	if _ := s.source_rect(none, image.TextureAtlasLayout{}) {
		assert false
	}
	if _ := (Sprite{ custom_size: math.Vec2{-1, 2} }).size(none, none) {
		assert false
	}
	if _ := (Sprite{ rect: math.Rect{ min: math.Vec2{4, 4} } }).source_rect(none, none) {
		assert false
	}
	if _ := (Tiled{ stretch_value: 0 }).repeats(math.Vec2{10, 10}, math.Vec2{20, 20}) {
		assert false
	}
	if _ := (TextureSlicer{ border: BorderRect{ left: 20 } }).layout(math.Vec2{10, 10}, math.Vec2{20, 20}) {
		assert false
	}
}
