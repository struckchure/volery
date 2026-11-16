module render

import volery.internal.sokol_gfx as sg

fn set_callback_temporary(mut pass TrackedRenderPass) {
	mut temporary := []u8{len: 16, init: u8(index)}
	pass.set_uniforms_owned(3, temporary)
	// Mutation/release of the callback's storage must not change pending data.
	temporary[0] = 255
}

fn owned_uniform_shader(_ sg.Backend) &sg.ShaderDesc {
	mut descriptor := &sg.ShaderDesc{ label: c'owned_uniform_test' }
	descriptor.uniform_blocks[3] = C.sg_shader_uniform_block{
		stage: .fragment
		size:  16
	}
	return descriptor
}

fn test_callback_uniform_is_owned_until_the_later_draw() ! {
	mut ctx := RenderContext{}
	ctx.init_headless()!
	defer { ctx.shutdown() }
	mut cache := PipelineCache{}
	defer { cache.destroy() }
	pipeline := cache.queue_render_pipeline(RenderPipelineDescriptor{
		shader_desc: owned_uniform_shader
		fragment:    FragmentState{ targets: [ColorTargetState{ format: .rgba8_unorm }] }
	})
	cache.process_queue()
	texture := create_texture(TextureDescriptor{
		width:  4
		height: 4
		format: .rgba8_unorm
		usage:  TextureUsages{ render_attachment: true }
	}, [])!
	defer { texture.destroy() }
	mut descriptor := sg.Pass{}
	descriptor.attachments.colors[0] = texture.attachment_view
	mut pass := TrackedRenderPass.begin(&descriptor)
	assert pass.set_cached_pipeline(&cache, pipeline)
	set_callback_temporary(mut pass)
	assert pass.uniforms[3].pending_owned == []u8{len: 16, init: u8(index)}
	assert pass.uniforms[3].pending == pass.uniforms[3].pending_owned.data
	assert pass.stats.uniforms == 0 // callback returned; upload is still deferred
	pass.draw(0, 3, 1)
	assert pass.stats.uniforms == 1
	assert pass.uniforms[3].applied == []u8{len: 16, init: u8(index)}
	pass.end()
}
