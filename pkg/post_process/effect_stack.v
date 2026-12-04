module post_process

import encoding.binary
import math as stdmath
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.extract
import volery.pkg.image
import volery.pkg.math
import volery.pkg.render

// Bevy 0.20's built-in postprocessing stack (bevy_post_process/src/effect_stack):
// chromatic aberration, lens distortion and vignette in one fullscreen pass
// (`shaders/post_process/effect_stack/post_process.glsl`). It runs in the
// `effect_stack` stage, after depth of field and before tonemapping, as
// Bevy's `post_processing.after(depth_of_field).before(tonemapping)`.

// effect_visual_threshold is the intensity below which Bevy does not extract
// an effect (its `extract_component` returns `None`).
const effect_visual_threshold = f32(1e-4)

// default_chromatic_aberration_lut_data is Bevy's default gradient: one red,
// one green and one blue texel (`DEFAULT_CHROMATIC_ABERRATION_LUT_DATA`).
const default_chromatic_aberration_lut_data = [u8(255), 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255]

// ChromaticAberration adds coloured fringes to the edges of objects (Bevy's
// `ChromaticAberration`, after *Inside*'s technique, Gjøl & Svendsen 2016).
pub struct ChromaticAberration {
pub:
	// color_lut is the lookup texture that sets the colour gradient, sampled
	// at its vertical centre; none is a 3x1 red, green, blue texture.
	color_lut ?asset.Handle[image.Image]
	// intensity is the size of the streaks, as a fraction of the window size.
	intensity f32 = 0.02
	// max_samples caps the texture samples per pixel.
	max_samples u32 = 8
}

// Vignette shades the edges of the screen, drawing focus towards the centre
// (Bevy's `Vignette`).
pub struct Vignette {
pub:
	// intensity is the strength of the darkening, 0 (none) to 1 (black corners).
	intensity f32 = 1.0
	// radius is the size of the unvignetted centre area.
	radius f32 = 0.75
	// smoothness is the softness of the edge between the clear and dark areas.
	smoothness f32 = 5.0
	// roundness is the shape; 1 is a circle.
	roundness f32 = 1.0
	// center is the centre in UV coordinates.
	center math.Vec2 = math.Vec2{0.5, 0.5}
	// edge_compensation fits the vignette to the screen, 0 (none) to 1.
	edge_compensation f32 = 1.0
	// color is the vignette's colour.
	color color.Color = color.color_black
}

// LensDistortion warps the image like a real camera lens, a special case of
// the Brown-Conrady model with only k1 and k2 (Bevy's `LensDistortion`).
pub struct LensDistortion {
pub:
	// intensity is k1: positive is barrel, negative pincushion distortion.
	intensity f32 = 0.5
	// scale zooms the distorted image to crop stretched edges (1 is no zoom).
	scale f32 = 1.0
	// multiplier scales the distortion along X and Y.
	multiplier math.Vec2 = math.Vec2{1, 1}
	// center is the centre of the distortion in UV space.
	center math.Vec2 = math.Vec2{0.5, 0.5}
	// edge_curvature controls k2 through k1 (0 is the natural look).
	edge_curvature f32
}

// EffectStack is one view's extracted effects; an effect below Bevy's
// visual threshold is none.
pub struct EffectStack {
pub:
	chromatic_aberration ?ChromaticAberration
	vignette             ?Vignette
	lens_distortion      ?LensDistortion
}

// is_empty reports whether no effect applies (Bevy skips the pass).
pub fn (e EffectStack) is_empty() bool {
	return e.chromatic_aberration == none && e.vignette == none && e.lens_distortion == none
}

// EffectStackPlugin installs the built-in postprocessing stack (Bevy's
// `EffectStackPlugin`). RenderPlugin must already be installed.
pub struct EffectStackPlugin {}

@[heap]
struct EffectStackState {
	chromatic_aberration ecs.ComponentId
	vignette             ecs.ComponentId
	lens_distortion      ecs.ComponentId
mut:
	stacks      map[u64]EffectStack
	default_lut ?render.Texture
}

// build registers the three components' extraction and the `effect_stack`
// stage hook.
pub fn (p EffectStackPlugin) build(mut a app.App) {
	mut main := a.world_mut()
	ptr := voidptr(&EffectStackState{
		chromatic_aberration: main.register_component[ChromaticAberration]()
		vignette:             main.register_component[Vignette]()
		lens_distortion:      main.register_component[LensDistortion]()
	})
	mut ctx := render.context()
	ctx.add_view_batch_hook(fn [ptr] (view &render.ExtractedView, _ &render.ViewTargetInfo, stage render.PostProcessStage, source render.Texture, mut ctx render.RenderContext) !render.Texture {
		mut state := unsafe { &EffectStackState(ptr) }
		if stage != .effect_stack {
			return source
		}
		stack := state.stacks[view.entity.to_bits()] or { return source }
		return apply_effect_stack(stack, source, mut state, mut ctx)
	})
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &EffectStackState(ptr) }
		if lut := state.default_lut {
			lut.destroy()
			state.default_lut = none
		}
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractEffectStack{ state: ptr }))
}

struct ExtractEffectStack {
	state voidptr
mut:
	extract ecs.Res[extract.ExtractContext]
}

fn (mut system ExtractEffectStack) run() ! {
	mut state := unsafe { &EffectStackState(system.state) }
	main := system.extract.get().main_world()
	extract_effect_stacks(main, mut state)
}

fn extract_effect_stacks(main &ecs.World, mut state EffectStackState) {
	state.stacks.clear()
	mut entities := map[u64]ecs.Entity{}
	for id in [state.chromatic_aberration, state.vignette, state.lens_distortion] {
		for entity in main.entities_with_id(id) {
			entities[entity.to_bits()] = entity
		}
	}
	for key, entity in entities {
		mut ca := ?ChromaticAberration(none)
		if p := main.get_by_id(entity, state.chromatic_aberration) {
			c := unsafe { *&ChromaticAberration(p) }
			if c.intensity > effect_visual_threshold {
				ca = c
			}
		}
		mut vignette := ?Vignette(none)
		if p := main.get_by_id(entity, state.vignette) {
			v := unsafe { *&Vignette(p) }
			if v.intensity > effect_visual_threshold {
				vignette = v
			}
		}
		mut lens := ?LensDistortion(none)
		if p := main.get_by_id(entity, state.lens_distortion) {
			l := unsafe { *&LensDistortion(p) }
			if stdmath.abs(l.intensity) > effect_visual_threshold {
				lens = l
			}
		}
		stack := EffectStack{
			chromatic_aberration: ca
			vignette:             vignette
			lens_distortion:      lens
		}
		if !stack.is_empty() {
			state.stacks[key] = stack
		}
	}
}

fn put_f32s(mut buf []u8, offset int, values []f32) {
	for i, v in values {
		binary.little_endian_put_u32_at(mut buf, stdmath.f32_bits(v), offset + i * 4)
	}
}

fn put_i32(mut buf []u8, offset int, v int) {
	binary.little_endian_put_u32_at(mut buf, u32(v), offset)
}

// chromatic_aberration_uniform packs `ChromaticAberrationSettings` (16
// bytes); a missing effect packs zeros, as Bevy's `Default` uniform.
pub fn chromatic_aberration_uniform(c ?ChromaticAberration) []u8 {
	mut buf := []u8{len: 16}
	if ca := c {
		put_f32s(mut buf, 0, [ca.intensity])
		put_i32(mut buf, 4, int(ca.max_samples))
	}
	return buf
}

// vignette_uniform packs `VignetteSettings` (48 bytes) with Bevy's clamps
// from `prepare_post_processing_uniforms`; the colour is uploaded as sRGB
// components, as Bevy's `color.to_srgba().to_vec4()`.
pub fn vignette_uniform(v ?Vignette) []u8 {
	mut buf := []u8{len: 48}
	if vg := v {
		c := vg.color.to_srgba()
		put_f32s(mut buf, 0, [min_f32(vg.intensity, 1.0), max_f32(vg.radius, 1e-6),
			max_f32(vg.smoothness, 0), clamp_f32(vg.roundness, 1e-6, 2.0 - 1e-6), vg.center.x,
			vg.center.y, vg.edge_compensation])
		put_f32s(mut buf, 32, [c.red, c.green, c.blue, c.alpha])
	}
	return buf
}

// lens_distortion_uniform packs `LensDistortionSettings` (32 bytes) with
// Bevy's scale clamp.
pub fn lens_distortion_uniform(l ?LensDistortion) []u8 {
	mut buf := []u8{len: 32}
	if ld := l {
		put_f32s(mut buf, 0, [ld.intensity, max_f32(ld.scale, 1e-6), ld.multiplier.x, ld.multiplier.y,
			ld.center.x, ld.center.y, ld.edge_curvature])
	}
	return buf
}

fn min_f32(a f32, b f32) f32 {
	return if a < b { a } else { b }
}

fn max_f32(a f32, b f32) f32 {
	return if a > b { a } else { b }
}

fn clamp_f32(v f32, lo f32, hi f32) f32 {
	return min_f32(max_f32(v, lo), hi)
}

fn (mut state EffectStackState) default_chromatic_aberration_lut(ctx &render.RenderContext) !render.Texture {
	if lut := state.default_lut {
		return lut
	}
	if !ctx.device.ready {
		return error('post_process: the effect stack needs a device')
	}
	lut := render.create_texture(render.TextureDescriptor{
		label:  'default_chromatic_aberration_lut'
		width:  3
		height: 1
		format: .rgba8_unorm_srgb
	}, default_chromatic_aberration_lut_data)!
	state.default_lut = lut
	return lut
}

fn apply_effect_stack(stack EffectStack, source render.Texture, mut state EffectStackState, mut ctx render.RenderContext) !render.Texture {
	// Bevy skips the pass until a custom LUT is prepared.
	mut lut := state.default_chromatic_aberration_lut(ctx)!
	if ca := stack.chromatic_aberration {
		if handle := ca.color_lut {
			gpu := render.render_assets[render.GpuImage]().get_by_key(render.asset_key(handle.id)) or {
				return source
			}
			lut = gpu.texture
		}
	}
	d := source.descriptor
	target := ctx.texture_cache.get(render.TextureDescriptor{
		label:  'post_processing'
		width:  d.width
		height: d.height
		format: d.format
		usage:  render.TextureUsages{ render_attachment: true }
	})!
	mut cache := render.pipeline_cache()
	id := cache.queue_render_pipeline(render.RenderPipelineDescriptor{
		label:         'postprocessing'
		shader_module: 'post_process::effect_stack::post_process'
		fragment:      render.FragmentState{
			targets: [render.ColorTargetState{ format: d.format }]
		}
	})
	cache.block_on_render_pipeline(id)
	if cache.get_render_pipeline(id) == none {
		return error('post_process: effect stack pipeline: ${cache.get_render_pipeline_error(id)}')
	}
	// Bevy's common sampler: bilinear for both the source and the LUT.
	sampler := ctx.default_sampler()!
	group := render.BindGroup.new([
		render.BindGroupView{ slot: 0, view: source.view },
		render.BindGroupView{ slot: 1, view: lut.view },
	], [render.BindGroupSampler{ slot: 0, sampler: sampler.handle }])
	mut pass := render.begin_color_pass(target)!
	defer { pass.end() }
	pass.set_cached_pipeline(cache, id)
	pass.set_bind_group(0, &group)
	pass.set_uniforms(0, chromatic_aberration_uniform(stack.chromatic_aberration))
	pass.set_uniforms(1, vignette_uniform(stack.vignette))
	pass.set_uniforms(2, lens_distortion_uniform(stack.lens_distortion))
	pass.draw(0, 3, 1)
	return target
}
