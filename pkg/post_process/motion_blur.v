module post_process

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.extract
import volery.pkg.render
import volery.pkg.shader

// Per-object, per-pixel motion blur (Bevy 0.20's
// bevy_post_process/src/motion_blur), from the motion-vector prepass and
// the view's depth (`shaders/post_process/motion_blur/motion_blur.glsl`). It
// runs in the `motion_blur` stage, before bloom, as Bevy's
// `motion_blur.before(bloom)`.

// MotionBlur enables and configures motion blur on a camera (Bevy's
// `MotionBlur`); it requires `environment.MotionVectorPrepass`.
//
// Motion blur simulates how moving objects blur as they change position
// during the exposure of film, a sensor or an eye. Motion vectors estimate
// the path of objects between frames, which has some artifacts: fast objects
// in front of a stationary object or empty space do not have their edges
// blurred, and transparent objects (no depth or motion vectors) are not
// blurred.
pub struct MotionBlur {
pub mut:
	// shutter_angle is the strength of motion blur, the fraction of a frame
	// that the shutter is open: 0.5 (180 degrees) is common for film. Above
	// 1 is non-physical, stretching objects further than they moved.
	shutter_angle f32 = 0.5
	// samples is the number of samples in each direction: 1 takes 3 samples
	// in all (`samples * 2 + 1`); 0 disables motion blur.
	samples u32 = 1
}

// required returns Bevy's `#[require(MotionVectorPrepass)]`.
pub fn (m MotionBlur) required() []ecs.Required {
	return [ecs.require(environment.MotionVectorPrepass{})]
}

// motion_blur_uniform packs `MotionBlur` (Bevy's `MotionBlurUniform`, 8
// bytes; the block is padded to 16).
pub fn motion_blur_uniform(m MotionBlur) []u8 {
	mut buf := []u8{len: 16}
	put_f32s(mut buf, 0, [m.shutter_angle])
	put_i32(mut buf, 4, int(m.samples))
	return buf
}

// MotionBlurPlugin installs motion blur (Bevy's `MotionBlurPlugin`).
// RenderPlugin must already be installed.
pub struct MotionBlurPlugin {}

@[heap]
struct MotionBlurState {
	component ecs.ComponentId
mut:
	settings      map[u64]MotionBlur
	depth_sampler ?render.Sampler
}

// build registers the camera component's extraction, the view depth request
// (Bevy's `prepare_view_depth_texture_usages_for_motion_blur`) and the
// `motion_blur` stage hook.
pub fn (p MotionBlurPlugin) build(mut a app.App) {
	mut main := a.world_mut()
	ptr := voidptr(&MotionBlurState{
		component: main.register_component[MotionBlur]()
	})
	mut ctx := render.context()
	ctx.add_view_depth_texture_query(fn [ptr] (view &render.ExtractedView) bool {
		state := unsafe { &MotionBlurState(ptr) }
		return view.entity.to_bits() in state.settings
	})
	ctx.add_view_batch_hook(fn [ptr] (view &render.ExtractedView, target &render.ViewTargetInfo, stage render.PostProcessStage, source render.Texture, mut ctx render.RenderContext) !render.Texture {
		mut state := unsafe { &MotionBlurState(ptr) }
		if stage != .motion_blur {
			return source
		}
		settings := state.settings[view.entity.to_bits()] or { return source }
		return apply_motion_blur(settings, view, target, source, mut state, mut ctx)
	})
	ctx.register_device_cleanup(fn [ptr] (mut _ render.RenderContext) {
		mut state := unsafe { &MotionBlurState(ptr) }
		if s := state.depth_sampler {
			s.destroy()
			state.depth_sampler = none
		}
	})
	mut sub := a.sub_app_mut(render.render_app)
	sub.add_systems(extract.extract_schedule, ecs.system(ExtractMotionBlur{ state: ptr }))
}

struct ExtractMotionBlur {
	state voidptr
mut:
	extract ecs.Res[extract.ExtractContext]
}

fn (mut system ExtractMotionBlur) run() ! {
	mut state := unsafe { &MotionBlurState(system.state) }
	main := system.extract.get().main_world()
	extract_motion_blur(main, mut state)
}

fn extract_motion_blur(main &ecs.World, mut state MotionBlurState) {
	state.settings.clear()
	for entity in main.entities_with_id(state.component) {
		if p := main.get_by_id(entity, state.component) {
			state.settings[entity.to_bits()] = unsafe { *&MotionBlur(p) }
		}
	}
}

fn (mut state MotionBlurState) nearest_sampler() !render.Sampler {
	if s := state.depth_sampler {
		return s
	}
	s := render.create_sampler(render.SamplerDescriptor{
		mag_filter:    .nearest
		min_filter:    .nearest
		mipmap_filter: .nearest
	})!
	state.depth_sampler = s
	return s
}

fn apply_motion_blur(settings MotionBlur, view &render.ExtractedView, target &render.ViewTargetInfo, source render.Texture, mut state MotionBlurState, mut ctx render.RenderContext) !render.Texture {
	if settings.samples == 0 || settings.shutter_angle <= 0 {
		return source // We can skip running motion blur in these cases.
	}
	depth := target.depth or {
		// Multisampled depth without `msaa_texture_bindings` (macOS GL 4.1).
		ctx.supports('motion blur with MSAA', .msaa_texture_bindings)
		return source
	}
	prepass := ctx.view_prepass_textures(render.ViewKey(view.entity.to_bits())) or {
		return source
	}
	motion_vectors := prepass.motion_vectors or { return source }
	module_name := 'post_process::motion_blur::motion_blur'
	defs := if depth.descriptor.sample_count > 1 {
		[shader.def_bool('MULTISAMPLED', true)]
	} else {
		[]shader.ShaderDefVal{}
	}
	d := source.descriptor
	output := ctx.texture_cache.get(render.TextureDescriptor{
		label:  'motion_blur'
		width:  d.width
		height: d.height
		format: d.format
		usage:  render.TextureUsages{ render_attachment: true }
	})!
	mut cache := render.pipeline_cache()
	id := cache.queue_render_pipeline(render.RenderPipelineDescriptor{
		label:         'motion_blur_pipeline'
		shader_module: module_name
		shader_defs:   defs
		fragment:      render.FragmentState{
			targets: [render.ColorTargetState{ format: d.format }]
		}
	})
	cache.block_on_render_pipeline(id)
	if cache.get_render_pipeline(id) == none {
		return error('post_process: motion blur pipeline: ${cache.get_render_pipeline_error(id)}')
	}
	linear := ctx.default_sampler()!
	nearest := state.nearest_sampler()!
	group := render.BindGroup.new([
		render.BindGroupView{ slot: 0, view: source.view },
		render.BindGroupView{ slot: 1, view: motion_vectors.view },
		render.BindGroupView{ slot: 2, view: depth.view },
	], [
		render.BindGroupSampler{ slot: 0, sampler: linear.handle },
		render.BindGroupSampler{ slot: 1, sampler: nearest.handle },
	])
	mut rpass := render.begin_color_pass(output)!
	defer { rpass.end() }
	rpass.set_cached_pipeline(cache, id)
	rpass.set_bind_group(0, &group)
	rpass.set_uniforms(0, motion_blur_uniform(settings))
	rpass.set_uniforms(shader.ub_globals, ctx.globals.bytes())
	rpass.draw(0, 3, 1)
	return output
}
