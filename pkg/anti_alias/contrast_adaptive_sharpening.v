module anti_alias

import encoding.binary
import math as stdmath
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.extract
import volery.pkg.render
import volery.pkg.shader

// Contrast adaptive sharpening (Bevy 0.20's
// bevy_anti_alias/src/contrast_adaptive_sharpening): AMD FidelityFX's
// robust CAS (`shaders/anti_alias/robust_contrast_adaptive_sharpening.glsl`)
// in the `contrast_adaptive_sharpening` stage, after FXAA and SMAA (Bevy's
// `cas.after(fxaa).after(smaa)`).

// ContrastAdaptiveSharpening applies a contrast adaptive sharpening (CAS)
// filter to the camera (Bevy's `ContrastAdaptiveSharpening`).
//
// CAS is usually used in combination with shader based anti-aliasing
// methods such as FXAA or TAA to regain some of the lost detail from the
// blurring that they introduce.
//
// CAS is designed to adjust the amount of sharpening applied to different
// areas of an image based on the local contrast. This can help avoid
// over-sharpening areas with high contrast and under-sharpening areas with
// low contrast.
//
// To use this, add the component to a 2D or 3D camera.
pub struct ContrastAdaptiveSharpening {
pub mut:
	// enabled enables or disables sharpening.
	enabled bool = true
	// sharpening_strength adjusts sharpening strength. Higher values
	// increase the amount of sharpening. Clamped between 0.0 and 1.0.
	sharpening_strength f32 = 0.6
	// denoise tries to avoid sharpening areas that are already noisy.
	//
	// You probably shouldn't use this, and just leave it set to false.
	// You should generally apply any sort of film grain or similar effects
	// after CAS and upscaling to avoid artifacts.
	denoise bool
}

// ExtractedCas is Bevy's extracted `(DenoiseCas, CasUniform)`.
struct ExtractedCas {
	denoise   bool
	sharpness f32
}

// extract_cas_settings returns what Bevy's `extract_component` extracts:
// nothing when disabled or at zero strength, else the strength clamped to
// [0, 1] (above 1.0 causes extreme artifacts and fireflies).
fn extract_cas_settings(c ContrastAdaptiveSharpening) ?ExtractedCas {
	if !c.enabled || c.sharpening_strength == 0 {
		return none
	}
	return ExtractedCas{
		denoise:   c.denoise
		sharpness: f32(stdmath.clamp(c.sharpening_strength, 0, 1))
	}
}

// cas_uniform packs Bevy's `CasUniform` (4 bytes; the block is padded to
// 16).
fn cas_uniform(c ExtractedCas) []u8 {
	mut buf := []u8{len: 16}
	binary.little_endian_put_u32_at(mut buf, stdmath.f32_bits(c.sharpness), 0)
	return buf
}

// cas_pass_defs returns the CAS program's defs (Bevy's `CasPipelineKey`).
pub fn cas_pass_defs(denoise bool) []shader.ShaderDefVal {
	return if denoise { [shader.def_bool('RCAS_DENOISE', true)] } else { []shader.ShaderDefVal{} }
}

// CasPlugin adds support for contrast adaptive sharpening (Bevy's
// `CasPlugin`). RenderPlugin must already be installed.
pub struct CasPlugin {}

@[heap]
struct CasState {
	component ecs.ComponentId
mut:
	settings map[u64]ExtractedCas
	sampler  ?render.Sampler
}

// build registers the camera component's extraction and the
// `contrast_adaptive_sharpening` stage hook.
pub fn (p CasPlugin) build(mut a app.App) {
	mut main := a.world_mut()
	ptr := voidptr(&CasState{
		component: main.register_component[ContrastAdaptiveSharpening]()
	})
	mut ctx := render.context()
	ctx.add_view_batch_hook(fn [ptr] (view &render.ExtractedView, _ &render.ViewTargetInfo, stage render.PostProcessStage, source render.Texture, mut ctx render.RenderContext) !render.Texture {
		mut state := unsafe { &CasState(ptr) }
		if stage != .contrast_adaptive_sharpening {
			return source
		}
		settings := state.settings[view.entity.to_bits()] or { return source }
		return apply_cas(settings, source, mut state, mut ctx)
	})
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &CasState(ptr) }
		if s := state.sampler {
			s.destroy()
			state.sampler = none
		}
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractCas{ state: ptr }))
}

struct ExtractCas {
	state voidptr
mut:
	extract ecs.Res[extract.ExtractContext]
}

fn (mut system ExtractCas) run() ! {
	mut state := unsafe { &CasState(system.state) }
	main := system.extract.get().main_world()
	extract_cas(main, mut state)
}

fn extract_cas(main &ecs.World, mut state CasState) {
	state.settings.clear()
	for entity in main.entities_with_id(state.component) {
		p := main.get_by_id(entity, state.component) or { continue }
		if c := extract_cas_settings(*unsafe { &ContrastAdaptiveSharpening(p) }) {
			state.settings[entity.to_bits()] = c
		}
	}
}

// nearest_sampler is Bevy's `SamplerDescriptor::default()` (nearest).
fn (mut state CasState) nearest_sampler() !render.Sampler {
	if s := state.sampler {
		return s
	}
	s := render.create_sampler(render.SamplerDescriptor{
		mag_filter:    .nearest
		min_filter:    .nearest
		mipmap_filter: .nearest
	})!
	state.sampler = s
	return s
}

fn apply_cas(settings ExtractedCas, source render.Texture, mut state CasState, mut ctx render.RenderContext) !render.Texture {
	d := source.descriptor
	output := ctx.texture_cache.get(render.TextureDescriptor{
		label:  'contrast_adaptive_sharpening'
		width:  d.width
		height: d.height
		format: d.format
		usage:  render.TextureUsages{
			render_attachment: true
		}
	})!
	mut cache := render.pipeline_cache()
	id := cache.queue_render_pipeline(render.RenderPipelineDescriptor{
		label:         'contrast_adaptive_sharpening'
		shader_module: 'anti_alias::robust_contrast_adaptive_sharpening'
		shader_defs:   cas_pass_defs(settings.denoise)
		fragment:      render.FragmentState{
			targets: [render.ColorTargetState{
				format: d.format
			}]
		}
	})
	cache.block_on_render_pipeline(id)
	if cache.get_render_pipeline(id) == none {
		return error('anti_alias: CAS pipeline: ${cache.get_render_pipeline_error(id)}')
	}
	sampler := state.nearest_sampler()!
	group := render.BindGroup.new([render.BindGroupView{ slot: 0, view: source.view }],
		[render.BindGroupSampler{ slot: 0, sampler: sampler.handle }])
	mut pass := render.begin_color_pass(output)!
	pass.set_cached_pipeline(cache, id)
	pass.set_bind_group(0, &group)
	pass.set_uniforms(0, cas_uniform(settings))
	pass.draw(0, 3, 1)
	pass.end()
	return output
}
