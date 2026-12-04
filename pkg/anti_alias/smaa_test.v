module anti_alias

import encoding.binary
import math as stdmath
import volery.pkg.ecs
import volery.pkg.render
import volery.pkg.shader
import volery.shaders.gen

fn test_smaa_defaults_and_preset_defs() {
	assert Smaa{}.preset == .high
	assert SmaaPreset.low.shader_defs().map(it.name) == ['SMAA_PRESET_LOW',
		'SMAA_DISABLE_DIAG_DETECTION', 'SMAA_DISABLE_CORNER_DETECTION']
	assert SmaaPreset.medium.shader_defs().map(it.name) == ['SMAA_PRESET_MEDIUM',
		'SMAA_DISABLE_DIAG_DETECTION', 'SMAA_DISABLE_CORNER_DETECTION']
	assert SmaaPreset.high.shader_defs().map(it.name) == ['SMAA_PRESET_HIGH']
	assert SmaaPreset.ultra.shader_defs().map(it.name) == ['SMAA_PRESET_ULTRA']
	assert smaa_pass_defs(.blending_weight_calculation, .ultra).map(it.name) == [
		'SMAA_BLENDING_WEIGHT_CALCULATION',
		'SMAA_PRESET_ULTRA',
	]
}

fn test_smaa_info_uniform() {
	buf := smaa_info_uniform(1280, 720)
	assert buf.len == 16
	vals := [0, 4, 8, 12].map(stdmath.f32_from_bits(binary.little_endian_u32_at(buf, it)))
	assert vals == [f32(1) / 1280, f32(1) / 720, 1280, 720]
}

// The LUTs decoded from Bevy's KTX2 files have SMAA's sizes and formats.
fn test_smaa_luts() {
	area := render.parse_lut(smaa_area_lut_file()) or { panic(err) }
	assert area.width == 160 && area.height == 560 && area.depth == 1
	assert area.format == .rg8_unorm
	search := render.parse_lut(smaa_search_lut_file()) or { panic(err) }
	assert search.width == 64 && search.height == 16 && search.depth == 1
	assert search.format == .r8_unorm
}

fn test_smaa_extraction_refresh() {
	mut world := ecs.World.new()
	mut state := SmaaState{
		component: world.register_component[Smaa]()
	}
	e := world.spawn(Smaa{ preset: .ultra })
	extract_smaa(world, mut state)
	assert state.settings[e.to_bits()].preset == .ultra
	world.remove[Smaa](e) or { panic(err) }
	extract_smaa(world, mut state)
	assert state.settings.len == 0
}

// Every pass compiles at every preset on every dialect, with the 16-byte
// info block and the pass's own views.
fn test_smaa_program_compiles_for_every_pass_and_preset() {
	t := gen.table()
	for d in shader.all_dialects() {
		for pass in [SmaaPass.edge_detection, .blending_weight_calculation, .neighborhood_blending] {
			for preset in [SmaaPreset.low, .medium, .high, .ultra] {
				v := t.get('anti_alias::smaa', d, smaa_pass_defs(pass, preset)) or {
					panic('${d} ${pass} ${preset}: ${err}')
				}
				info := v.uniform_blocks.filter(it.slot == 0)
				assert info.len == 1 && info[0].size == 16
			}
		}
	}
}
