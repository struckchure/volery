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
	if stage != .bloom || !settings.enabled {
		return source
	}
	settings.validate()!
	if settings.intensity == 0 {
		return source
	}
	d := source.descriptor
	// Bloom operates on pre-exposed linear radiance, never display RGB. LDR
	// cameras already tone map in their material shaders and bypass bloom
	// (Bevy's `!camera.hdr`).
	if d.format != .rgba16_float {
		return source
	}
	extents := bloom_mip_extents(d.width, d.height, settings.max_mip_dimension)
	if extents.len == 0 {
		return source
	}
	// Downsample: the scene into the largest image, then each into the next.
	mut mips := []render.Texture{cap: extents.len}
	mut previous := source
	for i, extent in extents {
		target := bloom_target(mut ctx, extent.width, extent.height, d.format)!
		bloom_pass(target, previous, previous, BloomPass{
			kind:     if i == 0 { 1 } else { 2 }
			settings: settings
		}, mut ctx)!
		mips << target
		previous = target
	}
	// Upsample: each image, blurriest first, is blended into the sharper one
	// above it. Bevy blends in place; a pass here cannot read its own
	// attachment, so every level gets a new target.
	max_mip := f32(mips.len - 1)
	mut accumulated := mips[mips.len - 1]
	for mip := mips.len - 1; mip >= 1; mip-- {
		target := bloom_target(mut ctx, extents[mip - 1].width, extents[mip - 1].height,
			d.format)!
		bloom_pass(target, accumulated, mips[mip - 1], BloomPass{
			kind:     3
			blend:    settings.blend_factor(f32(mip), max_mip)
			settings: settings
		}, mut ctx)!
		accumulated = target
	}
	// The last upsample blends the sharpest image into the scene.
	output := bloom_target(mut ctx, d.width, d.height, d.format)!
	bloom_pass(output, accumulated, source, BloomPass{
		kind:     3
		blend:    settings.blend_factor(0, max_mip)
		settings: settings
	}, mut ctx)!
	return output
}

// BloomPass is one pass of the pyramid: 1 first downsample, 2 downsample,
// 3 upsample and blend with `blend` (the shader's `params.x`).
struct BloomPass {
	kind     int
	blend    f32
	settings Bloom
}

// bloom_uniforms packs the shader's `bloom_params` block for a pass reading
// an input of `width` x `height` pixels.
fn bloom_uniforms(pass BloomPass, width int, height int) []f32 {
	s := pass.settings
	t := s.prefilter.threshold_precomputations()
	return [t[0], t[1], t[2], t[3], s.scale.x / f32(width), s.scale.y / f32(height), 0, 0,
		f32(pass.kind), pass.blend, if s.composite_mode == .additive { f32(1) } else { f32(0) },
		if s.prefilter.threshold > 0 { f32(1) } else { f32(0) }]
}

// bloom_pass draws one pass into `target`: `input` is filtered, `dest` is
// what an upsample blends over (the downsamples ignore it).
fn bloom_pass(target render.Texture, input render.Texture, dest render.Texture, settings BloomPass, mut ctx render.RenderContext) ! {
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
		render.BindGroupView{ slot: 0, view: input.view },
		render.BindGroupView{ slot: 1, view: dest.view },
	], [render.BindGroupSampler{ slot: 0, sampler: sampler.handle }])
	values := bloom_uniforms(settings, input.descriptor.width, input.descriptor.height)
	mut pass := render.begin_color_pass(target)!
	defer { pass.end() }
	pass.set_cached_pipeline(cache, id)
	pass.set_bind_group(0, &group)
	pass.set_uniforms(0, unsafe { (&u8(values.data)).vbytes(values.len * int(sizeof(f32))) })
	pass.draw(0, 3, 1)
}
