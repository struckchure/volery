module tone_probe

import math
import volery.pkg.render

fn test_all_current_tone_modes_are_listed_once_and_default_is_first() {
	all := methods()
	assert all.len == 10
	assert all[0] == render.Tonemapping.default()
	for i, method in all {
		assert method !in all[..i]
		rgb := reference_tone([f32(0.4), 0.2, 0.08]!, method) or { panic(err) }
		for value in rgb {
			assert math.is_finite(value)
			assert value >= 0 && value <= 1
		}
	}
}

fn test_none_bypasses_grading_but_linear_applies_it_after_camera_exposure() {
	bypassed := expected_codes(.none, 0.001, 1) or { panic(err) }
	neutral := expected_codes(.none, 0.001, 0) or { panic(err) }
	assert bypassed == neutral
	// Camera exposure 0.001 applied once yields authored red 400 -> 0.4.
	assert math.abs(bypassed[0] - 169.6222) < 0.01
	linear := expected_codes(.linear, 0.001, 1) or { panic(err) }
	assert math.abs(linear[0] - 231.1146) < 0.01 // 0.4 * 2 -> sRGB(0.8)
	half_camera := expected_codes(.linear, 0.0005, 1) or { panic(err) }
	for c in 0 .. 3 {
		assert math.abs(half_camera[c] - neutral[c]) < 0.001
	}
}

fn test_reference_reinhard_and_half_float_asset_decoding() {
	rgb := reference_tone([f32(1), 0.5, 0.25]!, .reinhard) or { panic(err) }
	assert rgb == [f32(0.5), f32(1) / 3, 0.2]!
	assert half_to_float(0x3c00) == 1
	assert half_to_float(0x3800) == 0.5
	assert half_to_float(0x0001) == f32(math.pow(2, -24))
	assert half_to_float(0xbc00) == -1
	tony := render.parse_lut(render.tony_mc_mapface_lut_file()) or { panic(err) }
	assert tony.format == .rgb9e5_ufloat
	agx := render.parse_lut(render.agx_lut_file()) or { panic(err) }
	assert agx.format == .rgba16_float
	filmic := render.parse_lut(render.blender_filmic_lut_file()) or { panic(err) }
	assert filmic.width == 64
}
