module mesh2d_probe

import volery.pkg.math

fn test_gallery_oracle_distinguishes_shape_silhouettes() {
	assert gallery_radius(0, math.Vec2{0.6, 0.3}) < 1
	assert gallery_radius(1, math.Vec2{0.6, 0.3}) > 1
	assert gallery_radius(2, math.Vec2{0.6, 0.3}) > 1
	assert gallery_radius(2, math.Vec2{0.5, 0.1}) < 1
	assert gallery_radius(1, math.Vec2{0.2, 0.1}) < 1
	assert gallery_center(0, 0) == math.Vec2{-2.4, 1.25}
	assert gallery_center(2, 2) == math.Vec2{2.4, -1.25}
}

fn test_numeric_color_reference_preserves_blend_and_checker_factors() {
	full := codes(gallery_tint)
	blended := codes([gallery_tint[0] * 0.25, gallery_tint[1] * 0.25, gallery_tint[2] * 0.25]!)
	assert full[0] > blended[0] + tolerance
	assert full[1] > blended[1] + tolerance
	assert full[2] > blended[2] + tolerance
	assert custom_center(0) == math.Vec2{-1.5, 0}
	assert custom_center(1) == math.Vec2{1.5, 0}
}
