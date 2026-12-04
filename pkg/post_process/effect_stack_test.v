module post_process

import encoding.binary
import math as stdmath
import volery.pkg.app
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.math
import volery.pkg.render
import volery.pkg.shader
import volery.shaders.gen

fn f32_at(buf []u8, offset int) f32 {
	return stdmath.f32_from_bits(binary.little_endian_u32_at(buf, offset))
}

fn new_effect_state(mut world ecs.World) EffectStackState {
	return EffectStackState{
		chromatic_aberration: world.register_component[ChromaticAberration]()
		vignette:             world.register_component[Vignette]()
		lens_distortion:      world.register_component[LensDistortion]()
	}
}

// Bevy's defaults (chromatic_aberration.rs, vignette.rs, lens_distortion.rs).
fn test_defaults_match_bevy() {
	ca := ChromaticAberration{}
	assert ca.intensity == f32(0.02) && ca.max_samples == 8 && ca.color_lut == none
	v := Vignette{}
	assert v.intensity == 1 && v.radius == f32(0.75) && v.smoothness == 5 && v.roundness == 1
	assert v.center == math.Vec2{0.5, 0.5} && v.edge_compensation == 1
	assert v.color.to_srgba() == color.color_black.to_srgba()
	l := LensDistortion{}
	assert l.intensity == f32(0.5) && l.scale == 1 && l.multiplier == math.Vec2{1, 1}
	assert l.center == math.Vec2{0.5, 0.5} && l.edge_curvature == 0
}

// Bevy extracts an effect only above its visual threshold and skips the
// pass when none applies.
fn test_extraction_skips_negligible_effects() {
	mut world := ecs.World.new()
	mut state := new_effect_state(mut world)
	a := world.spawn(Vignette{})
	b := world.spawn(ChromaticAberration{ intensity: 0 })
	c := world.spawn(LensDistortion{ intensity: -0.3 })
	world.insert(c, Vignette{ intensity: 0.00001 }) or { panic(err) }
	extract_effect_stacks(world, mut state)
	assert state.stacks.len == 2
	sa := state.stacks[a.to_bits()] or { panic('missing') }
	assert sa.vignette != none && sa.chromatic_aberration == none && sa.lens_distortion == none
	assert b.to_bits() !in state.stacks
	sc := state.stacks[c.to_bits()] or { panic('missing') }
	assert sc.lens_distortion != none && sc.vignette == none
	world.remove[Vignette](a) or { panic(err) }
	extract_effect_stacks(world, mut state)
	assert a.to_bits() !in state.stacks
}

// The uniforms follow the shader blocks' std140 layouts and Bevy's clamps.
fn test_uniform_packing() {
	ca := chromatic_aberration_uniform(ChromaticAberration{ intensity: 0.1, max_samples: 32 })
	assert ca.len == 16 && f32_at(ca, 0) == f32(0.1)
	assert binary.little_endian_u32_at(ca, 4) == 32
	assert chromatic_aberration_uniform(none) == []u8{len: 16}
	v := vignette_uniform(Vignette{
		intensity: 2
		radius:    0
		roundness: 3
		center:    math.Vec2{0.25, 0.75}
		color:     color.srgb(1, 0.5, 0)
	})
	assert v.len == 48
	assert f32_at(v, 0) == 1 // intensity.min(1)
	assert f32_at(v, 4) == f32(1e-6) // radius.max(1e-6)
	assert f32_at(v, 12) == f32(2.0 - 1e-6) // roundness clamp
	assert f32_at(v, 16) == f32(0.25) && f32_at(v, 20) == f32(0.75)
	assert f32_at(v, 24) == 1 // edge compensation
	assert f32_at(v, 32) == 1 && f32_at(v, 36) == f32(0.5) && f32_at(v, 44) == 1
	l := lens_distortion_uniform(LensDistortion{ scale: -1, multiplier: math.Vec2{0.5, 1} })
	assert l.len == 32
	assert f32_at(l, 0) == f32(0.5) && f32_at(l, 4) == f32(1e-6)
	assert f32_at(l, 8) == f32(0.5) && f32_at(l, 16) == f32(0.5)
}

fn test_plugin_hook_acts_only_in_its_stage() {
	mut a := app.App.new()
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(EffectStackPlugin{})
	mut world := a.world_mut()
	e := world.spawn(Vignette{})
	a.update()
	mut ctx := render.context()
	assert ctx.view_batch_hooks.len == 1
	source := render.Texture{
		descriptor: render.TextureDescriptor{
			width:  4
			height: 4
			format: .rgba16_float
		}
	}
	hook := ctx.view_batch_hooks[0]
	view := render.ExtractedView{ entity: e }
	for stage in [render.PostProcessStage.bloom, .depth_of_field, .after_tonemapping] {
		result := hook(&view, &render.ViewTargetInfo{}, stage, source, mut ctx) or { panic(err) }
		assert result.descriptor == source.descriptor
	}
	// Without a device the effect stage reports it, so the
	// hook did reach the pass for the vignetted camera.
	if _ := hook(&view, &render.ViewTargetInfo{}, .effect_stack, source, mut ctx) {
		assert false
	}
	other := render.ExtractedView{}
	untouched := hook(&other, &render.ViewTargetInfo{}, .effect_stack, source, mut ctx) or {
		panic(err)
	}
	assert untouched.descriptor == source.descriptor
}

// The program compiles on every dialect, and its uniform blocks are the
// sizes the packers write (sokol rejects any other size).
fn test_effect_stack_program_compiles_with_packed_block_sizes() {
	t := gen.table()
	for d in shader.all_dialects() {
		v := t.get('post_process::effect_stack::post_process', d, []shader.ShaderDefVal{}) or {
			panic(err)
		}
		mut sizes := map[int]int{}
		for ub in v.uniform_blocks {
			sizes[ub.slot] = ub.size
		}
		assert sizes[0] == chromatic_aberration_uniform(none).len
		assert sizes[1] == vignette_uniform(none).len
		assert sizes[2] == lens_distortion_uniform(none).len
	}
}
