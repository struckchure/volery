module environment_render

import volery.pkg.render

struct SkyboxParams {
	inverse_clip [16]f32
	rotation     [4]f32
	options      [4]f32
}

fn skybox_params(view &render.ExtractedView, env EnvironmentView) ![]u8 {
	clip_from_world := view.jittered_clip_from_view().mul_mat4(view.world_from_view.inverse())
	p := SkyboxParams{
		inverse_clip: clip_from_world.inverse().to_cols_array()
		rotation:     inverse_rotation(env.skybox_rotation)!
		options:      [env.skybox_brightness * view.exposure, f32(0), 0, 0]!
	}
	return unsafe { (&u8(&p)).vbytes(int(sizeof(SkyboxParams))).clone() }
}

// skybox_pipeline describes a target-matched reverse-Z skybox without depth writes.
// PipelineCache resolves backend variants; no standalone shader/GPU owner.
pub fn skybox_pipeline(format render.ViewTargetFormat) render.RenderPipelineDescriptor {
	return render.RenderPipelineDescriptor{
		label:         'environment_skybox'
		shader_module: 'environment::skybox'
		depth_stencil: render.DepthStencilState{
			format:        format.depth
			depth_compare: .greater_equal
		}
		multisample:   render.MultisampleState{ count: format.sample_count }
		fragment:      render.FragmentState{
			targets: [render.ColorTargetState{ format: format.color }]
		}
	}
}

fn draw_skybox(view &render.ExtractedView, mut _ render.RenderContext) {
	if view.core != .core_3d { return }
	st := environment_state() or { return }
	prepared := st.views[view.entity.to_bits()] or { return }
	skybox := prepared.skybox or { return }
	sampler := st.sampler or { return }
	mut pass := render.TrackedRenderPass{}
	if !pass.set_cached_pipeline(render.pipeline_cache(), prepared.pipeline) { return }
	pass.set_view(environment_view_slot, skybox.texture.view)
	pass.set_sampler(environment_sampler_slot, sampler.handle)
	pass.set_uniforms(0, prepared.skybox_uniform)
	pass.draw(0, 3, 1)
}
