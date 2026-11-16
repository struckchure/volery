module pbr

import math as stdmath
import volery.pkg.math

fn test_material_extension_numeric_references() {
	d := lighting_anisotropic_distribution(0.25, 0.5, 1, 0, 0)
	assert stdmath.abs(d - 8 / stdmath.pi) < 0.000001
	expected := math.Vec3{0, 2.4, 1.6}.normalize()
	mapped := lighting_mikk_normal(math.Vec3{0, 0, 2}, math.Vec4{2, 0, 0, 1},
		math.Vec3{0, 0.6, 0.8}, false)
	back := lighting_mikk_normal(math.Vec3{0, 0, 2}, math.Vec4{2, 0, 0, 1},
		math.Vec3{0, 0.6, 0.8}, true)
	assert (mapped - expected).length() < 0.000001
	assert (back + expected).length() < 0.000001
	parallax := lighting_parallax_constant_depth(math.Vec2{0.2, 0.3},
		math.Vec3{0.5, 0.25, -1}, 0.1, 0.5)
	assert (parallax - math.Vec2{0.225, 0.2875}).length() < 0.000001
	coat := lighting_coat_normal_incidence(0.5, 0.5)
	assert stdmath.abs(coat.x - 0.02) < 0.000001
	assert stdmath.abs(coat.y - 0.08 / stdmath.pi) < 0.000001
}

fn test_specular_texture_encoding_is_not_interchangeable() {
	one := math.Vec3{1, 1, 1}
	texture := math.Vec3{0.5, 1, 0.5}
	bevy := lighting_specular_f0(0.5, one, 0.5, texture, false, true)
	khronos := lighting_specular_f0(0.5, one, 0.5, texture, true, true)
	assert (bevy - math.Vec3{0.000625, 0.0025, 0.000625}).length() < 0.000001
	assert (khronos - math.Vec3{0.01, 0.02, 0.01}).length() < 0.000001
	absent := lighting_specular_f0(0.5, one, 1, one, false, false)
	assert (absent - math.Vec3{0.04, 0.04, 0.04}).length() < 0.000001
}
