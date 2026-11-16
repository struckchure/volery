module anti_alias

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.extract
import volery.pkg.render
import volery.pkg.shader

// FxaaPlugin filters the canonical tone-mapped batch without owning a frame
// loop or final output transfer. Shader/pipeline/sampler/texture lifetimes all
// remain in render's existing caches and device cleanup.
pub struct FxaaPlugin {}

@[heap]
struct FxaaState {
	component ecs.ComponentId
mut:
	settings map[u64]Fxaa
}

// build registers camera FXAA extraction and the canonical after-tonemapping
// batch hook. RenderPlugin must already be installed.
pub fn (p FxaaPlugin) build(mut a app.App) {
	mut main := a.world_mut()
	ptr := voidptr(&FxaaState{ component: main.register_component[Fxaa]() })
	mut ctx := render.context()
	ctx.add_view_batch_hook(fn [ptr] (view &render.ExtractedView, _ &render.ViewTargetInfo, stage render.PostProcessStage, source render.Texture, mut ctx render.RenderContext) !render.Texture {
		state := unsafe { &FxaaState(ptr) }
		settings := state.settings[view.entity.to_bits()] or { return source }
		return apply_fxaa(settings, stage, source, mut ctx)
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractFxaa{ state: ptr }))
}

struct ExtractFxaa {
	state voidptr
mut:
	extract ecs.Res[extract.ExtractContext]
}

fn (mut system ExtractFxaa) run() ! {
	mut state := unsafe { &FxaaState(system.state) }
	main := system.extract.get().main_world()
	extract_fxaa(main, mut state)
}

fn extract_fxaa(main &ecs.World, mut state FxaaState) {
	state.settings.clear()
	for entity in main.entities_with_id(state.component) {
		if p := main.get_by_id(entity, state.component) {
			state.settings[entity.to_bits()] = unsafe { *&Fxaa(p) }
		}
	}
}

fn apply_fxaa(settings Fxaa, stage render.PostProcessStage, source render.Texture, mut ctx render.RenderContext) !render.Texture {
	if stage != .after_tonemapping || !settings.enabled {
		return source
	}
	d := source.descriptor
	// Match the reference's display-encoded sampling/interpolation, without
	// changing canonical linear texture semantics. An UNORM scratch stores
	// display codes; the final pass decodes once before storing linear output.
	encoded := ctx.texture_cache.get(render.TextureDescriptor{
		label:  'fxaa_display_codes'
		width:  d.width
		height: d.height
		format: .rgba8_unorm
		usage:  render.TextureUsages{ render_attachment: true }
	})!
	fxaa_pass(encoded, source, true, mut ctx)!
	target := ctx.texture_cache.get(render.TextureDescriptor{
		label:  'fxaa'
		width:  d.width
		height: d.height
		format: d.format
		usage:  render.TextureUsages{ render_attachment: true }
	})!
	fxaa_pass(target, encoded, false, mut ctx)!
	return target
}

fn fxaa_pass(target render.Texture, source render.Texture, encode bool, mut ctx render.RenderContext) ! {
	d := source.descriptor
	mut cache := render.pipeline_cache()
	id := cache.queue_render_pipeline(render.RenderPipelineDescriptor{
		label:         'fxaa'
		shader_module: 'anti_alias::fxaa'
		shader_defs:   if encode {
			[shader.def_bool('FXAA_ENCODE', true)]
		} else {
			[]shader.ShaderDefVal{}
		}
		fragment:      render.FragmentState{
			targets: [render.ColorTargetState{ format: target.descriptor.format }]
		}
	})
	cache.block_on_render_pipeline(id)
	if cache.get_render_pipeline(id) == none {
		return error('anti_alias: FXAA pipeline: ${cache.get_render_pipeline_error(id)}')
	}
	sampler := ctx.default_sampler()!
	group := render.BindGroup.new([render.BindGroupView{ slot: 0, view: source.view }],
		[render.BindGroupSampler{ slot: 0, sampler: sampler.handle }])
	values := [f32(1) / d.width, f32(1) / d.height, f32(0), f32(0)]
	mut pass := render.begin_color_pass(target)!
	defer { pass.end() }
	pass.set_cached_pipeline(cache, id)
	pass.set_bind_group(0, &group)
	pass.set_uniforms(0, unsafe { (&u8(values.data)).vbytes(values.len * int(sizeof(f32))) })
	pass.draw(0, 3, 1)
}
