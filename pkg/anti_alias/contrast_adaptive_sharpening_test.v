module anti_alias

import encoding.binary
import math as stdmath
import volery.pkg.ecs
import volery.pkg.shader
import volery.shaders.gen

fn test_cas_defaults_and_extraction() {
	c := ContrastAdaptiveSharpening{}
	assert c.enabled && c.sharpening_strength == 0.6 && !c.denoise
	// Disabled or zero strength: nothing extracted (Bevy's extract_component).
	assert extract_cas_settings(ContrastAdaptiveSharpening{ enabled: false }) == none
	assert extract_cas_settings(ContrastAdaptiveSharpening{ sharpening_strength: 0 }) == none
	// The strength is clamped to [0, 1].
	strong := extract_cas_settings(ContrastAdaptiveSharpening{ sharpening_strength: 3, denoise: true }) or {
		panic('extracted')
	}
	assert strong.sharpness == 1 && strong.denoise
	buf := cas_uniform(strong)
	assert buf.len == 16
	assert stdmath.f32_from_bits(binary.little_endian_u32_at(buf, 0)) == 1
	mut world := ecs.World.new()
	mut state := CasState{
		component: world.register_component[ContrastAdaptiveSharpening]()
	}
	e := world.spawn(ContrastAdaptiveSharpening{})
	off := world.spawn(ContrastAdaptiveSharpening{ enabled: false })
	extract_cas(world, mut state)
	assert state.settings[e.to_bits()].sharpness == 0.6
	assert off.to_bits() !in state.settings
}

fn test_cas_defs_and_program_compiles() {
	assert cas_pass_defs(false).len == 0
	assert cas_pass_defs(true).map(it.name) == ['RCAS_DENOISE']
	t := gen.table()
	for d in shader.all_dialects() {
		for denoise in [false, true] {
			v := t.get('anti_alias::robust_contrast_adaptive_sharpening', d, cas_pass_defs(denoise)) or {
				panic('${d} denoise=${denoise}: ${err}')
			}
			block := v.uniform_blocks.filter(it.slot == 0)
			assert block.len == 1 && block[0].size == 16
		}
	}
}
