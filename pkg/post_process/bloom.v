module post_process

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.extract
import volery.pkg.render

// BloomPlugin installs bloom in the canonical batch's linear HDR stage.
// It owns neither a frame loop nor GPU resources: transient textures and
// pipelines belong to render's caches, including teardown and reopen.
pub struct BloomPlugin {}

@[heap]
struct BloomState {
	component ecs.ComponentId
mut:
	settings map[u64]Bloom
}

// build registers camera bloom extraction and the canonical pre-tonemapping
// batch hook. RenderPlugin must already be installed.
pub fn (p BloomPlugin) build(mut a app.App) {
	mut main := a.world_mut()
	ptr := voidptr(&BloomState{ component: main.register_component[Bloom]() })
	mut ctx := render.context()
	ctx.add_view_batch_hook(fn [ptr] (view &render.ExtractedView, _ &render.ViewTargetInfo, stage render.PostProcessStage, source render.Texture, mut ctx render.RenderContext) !render.Texture {
		state := unsafe { &BloomState(ptr) }
		bloom := state.settings[view.entity.to_bits()] or { return source }
		return apply_bloom(bloom, stage, source, mut ctx)
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractBloom{ state: ptr }))
}

struct ExtractBloom {
	state voidptr
mut:
	extract ecs.Res[extract.ExtractContext]
}

fn (mut system ExtractBloom) run() ! {
	mut state := unsafe { &BloomState(system.state) }
	main := system.extract.get().main_world()
	extract_bloom(main, mut state)
}

fn extract_bloom(main &ecs.World, mut state BloomState) {
	state.settings.clear()
	for entity in main.entities_with_id(state.component) {
		if p := main.get_by_id(entity, state.component) {
			state.settings[entity.to_bits()] = unsafe { *&Bloom(p) }
		}
	}
}

fn bloom_target(mut ctx render.RenderContext, width int, height int, format render.TextureFormat) !render.Texture {
	return ctx.texture_cache.get(render.TextureDescriptor{
		label:  'bloom'
		width:  width
		height: height
		format: format
		usage:  render.TextureUsages{ render_attachment: true }
	})
}

fn apply_bloom(settings Bloom, stage render.PostProcessStage, source render.Texture, mut ctx render.RenderContext) !render.Texture {
	if stage != .before_tonemapping || !settings.enabled {
		return source
	}
	settings.validate()!
	if settings.intensity == 0 {
		return source
	}
	d := source.descriptor
	// Bloom operates on pre-exposed linear radiance, never display RGB. LDR
	// cameras already tone map in their material shaders and bypass bloom.
	if d.format != .rgba16_float {
		return source
	}
	extents := bloom_mip_extents(d.width, d.height, settings.mip_count)
	if extents.len == 0 {
		return source
	}
	mut down := []render.Texture{cap: extents.len}
	mut previous := source
	for i, extent in extents {
		target := bloom_target(mut ctx, extent.width, extent.height, d.format)!
		bloom_pass(target, previous, previous, 1, if i == 0 { settings.threshold } else { f32(0) },
			0, mut ctx)!
		down << target
		previous = target
	}
	// Distinct upsample attachments avoid read/write feedback at every level.
	mut accumulated := down[down.len - 1]
	for i := down.len - 2; i >= 0; i-- {
		target := bloom_target(mut ctx, extents[i].width, extents[i].height, d.format)!
		bloom_pass(target, down[i], accumulated, 2, 0, 0, mut ctx)!
		accumulated = target
	}
	output := bloom_target(mut ctx, d.width, d.height, d.format)!
	bloom_pass(output, source, accumulated, 3, 0, settings.intensity / f32(down.len),
		mut ctx)!
	return output
}

fn bloom_pass(target render.Texture, source render.Texture, bloom render.Texture, mode int, threshold f32, intensity f32, mut ctx render.RenderContext) ! {
	mut cache := render.pipeline_cache()
	id := cache.queue_render_pipeline(render.RenderPipelineDescriptor{
		label:         'bloom'
		shader_module: 'post_process::bloom'
		fragment:      render.FragmentState{
			targets: [render.ColorTargetState{ format: target.descriptor.format }]
		}
	})
	cache.block_on_render_pipeline(id)
	if cache.get_render_pipeline(id) == none {
		return error('post_process: bloom pipeline: ${cache.get_render_pipeline_error(id)}')
	}
	sampler := ctx.default_sampler()!
	group := render.BindGroup.new([
		render.BindGroupView{ slot: 0, view: source.view },
		render.BindGroupView{ slot: 1, view: bloom.view },
	], [render.BindGroupSampler{ slot: 0, sampler: sampler.handle }])
	values := [f32(1) / source.descriptor.width, f32(1) / source.descriptor.height, f32(mode),
		threshold, intensity, f32(0), f32(0), f32(0)]
	mut pass := render.begin_color_pass(target)!
	defer { pass.end() }
	pass.set_cached_pipeline(cache, id)
	pass.set_bind_group(0, &group)
	pass.set_uniforms(0, unsafe { (&u8(values.data)).vbytes(values.len * int(sizeof(f32))) })
	pass.draw(0, 3, 1)
}
