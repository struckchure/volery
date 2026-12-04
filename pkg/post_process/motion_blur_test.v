module post_process

import encoding.binary
import math as stdmath
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.shader
import volery.shaders.gen

// Bevy's defaults and `#[require(MotionVectorPrepass)]`.
fn test_motion_blur_defaults_and_requirement() {
	m := MotionBlur{}
	assert m.shutter_angle == f32(0.5) && m.samples == 1
	mut world := ecs.World.new()
	mut state := MotionBlurState{
		component: world.register_component[MotionBlur]()
	}
	e := world.spawn(MotionBlur{ samples: 3 })
	assert world.get[environment.MotionVectorPrepass](e) != none
	extract_motion_blur(world, mut state)
	assert state.settings[e.to_bits()].samples == 3
	world.remove[MotionBlur](e) or { panic(err) }
	extract_motion_blur(world, mut state)
	assert state.settings.len == 0
}

fn test_motion_blur_uniform() {
	u := motion_blur_uniform(MotionBlur{ shutter_angle: 1.25, samples: 4 })
	assert stdmath.f32_from_bits(binary.little_endian_u32_at(u, 0)) == f32(1.25)
	assert binary.little_endian_u32_at(u, 4) == 4
}

// The program compiles on every dialect, with and without multisampled
// depth, and its settings block is the size the packer writes.
fn test_motion_blur_program_compiles() {
	t := gen.table()
	for d in shader.all_dialects() {
		for defs in [[]shader.ShaderDefVal{}, [shader.def_bool('MULTISAMPLED', true)]] {
			v := t.get('post_process::motion_blur::motion_blur', d, defs) or {
				panic('${d}: ${err}')
			}
			settings := v.uniform_blocks.filter(it.slot == 0)
			assert settings.len == 1 && settings[0].size == motion_blur_uniform(MotionBlur{}).len
			assert v.uniform_blocks.any(it.slot == shader.ub_globals)
		}
	}
}
