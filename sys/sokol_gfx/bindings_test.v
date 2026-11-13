module sokol_gfx

// V only emits C for declarations that code uses, so these tests touch every
// binding; a field or function that does not match sokol_gfx.h fails the C
// compile here.

fn test_limits_match_c() {
	assert max_color_attachments == int(C.SG_MAX_COLOR_ATTACHMENTS)
	assert max_vertex_attributes == int(C.SG_MAX_VERTEX_ATTRIBUTES)
	assert max_vertexbuffer_bindslots == int(C.SG_MAX_VERTEXBUFFER_BINDSLOTS)
	assert max_view_bindslots == int(C.SG_MAX_VIEW_BINDSLOTS)
	assert max_sampler_bindslots == int(C.SG_MAX_SAMPLER_BINDSLOTS)
	assert max_uniformblock_bindslots == int(C.SG_MAX_UNIFORMBLOCK_BINDSLOTS)
	assert max_uniformblock_members == int(C.SG_MAX_UNIFORMBLOCK_MEMBERS)
	assert max_texture_sampler_pairs == int(C.SG_MAX_TEXTURE_SAMPLER_PAIRS)
	assert num_inflight_frames == int(C.SG_NUM_INFLIGHT_FRAMES)
}

fn test_every_resource_kind_and_an_offscreen_pass() {
	mut desc := default_desc()
	desc.environment.defaults.color_format = .rgba8
	desc.environment.defaults.depth_format = .depth_stencil
	desc.environment.defaults.sample_count = 1
	setup(&desc)
	defer {
		shutdown()
	}

	verts := [f32(0), 0, 1, 0, 0, 1]
	buf := make_buffer(&BufferDesc{
		usage: C.sg_buffer_usage{
			vertex_buffer: true
		}
		data:  array_range(verts)
		label: c'triangle'
	})
	assert query_buffer_state(buf) == .valid
	assert array_range(verts).size == 24
	assert query_buffer_info(buf).slot.state == .valid

	target := make_image(&ImageDesc{
		usage:        C.sg_image_usage{
			color_attachment: true
		}
		width:        4
		height:       4
		pixel_format: .rgba8
		sample_count: 1
	})
	assert query_image_state(target) == .valid
	assert query_image_info(target).slot.res_id == target.id

	color_view := make_view(&ViewDesc{
		color_attachment: C.sg_image_view_desc{
			image: target
		}
	})
	texture_view := make_view(&ViewDesc{
		texture: C.sg_texture_view_desc{
			image: target
		}
	})
	assert query_view_state(color_view) == .valid
	assert query_view_state(texture_view) == .valid

	smp := make_sampler(&SamplerDesc{
		min_filter: .nearest
		mag_filter: .nearest
		wrap_u:     .clamp_to_edge
		wrap_v:     .clamp_to_edge
	})
	assert query_sampler_state(smp) == .valid

	shd := make_shader(&ShaderDesc{
		label: c'empty'
	})
	assert query_shader_state(shd) == .valid

	mut pip_desc := PipelineDesc{
		shader:         shd
		primitive_type: .triangles
		cull_mode:      .none
		color_count:    1
	}
	pip_desc.layout.attrs[0].format = .float2
	pip_desc.colors[0].pixel_format = .rgba8
	pip_desc.depth.pixel_format = .none
	pip := make_pipeline(&pip_desc)
	assert query_pipeline_state(pip) == .valid

	mut pass := Pass{
		label: c'offscreen'
	}
	pass.action.colors[0] = C.sg_color_attachment_action{
		load_action: .clear
		clear_value: Color{1, 0, 0, 1}
	}
	pass.attachments.colors[0] = color_view
	begin_pass(&pass)
	apply_viewport(0, 0, 4, 4, true)
	apply_scissor_rect(0, 0, 4, 4, true)
	apply_pipeline(pip)
	mut bind := Bindings{}
	bind.vertex_buffers[0] = buf
	apply_bindings(&bind)
	draw(0, 3, 1)
	end_pass()
	commit()

	destroy_pipeline(pip)
	destroy_shader(shd)
	destroy_sampler(smp)
	destroy_view(texture_view)
	destroy_view(color_view)
	destroy_image(target)
	destroy_buffer(buf)
	assert query_buffer_state(buf) == .invalid
}

fn test_native_queries_are_empty_on_the_dummy_backend() {
	desc := default_desc()
	setup(&desc)
	defer {
		shutdown()
	}
	img := make_image(&ImageDesc{
		width:        2
		height:       2
		pixel_format: .rgba8
		usage:        C.sg_image_usage{
			color_attachment: true
		}
	})
	assert mtl_device() == unsafe { nil }
	assert mtl_command_queue() == unsafe { nil }
	assert mtl_render_command_encoder() == unsafe { nil }
	assert mtl_query_image_info(img).tex[0] == unsafe { nil }
	assert d3d11_device() == unsafe { nil }
	assert d3d11_device_context() == unsafe { nil }
	assert d3d11_query_image_info(img).tex2d == unsafe { nil }
	assert gl_query_image_info(img).tex[0] == 0
	// The dummy backend reports no features (`_sg_dummy_setup_backend`).
	f := query_features()
	assert !f.origin_top_left && !f.compute
}

fn test_read_image_reports_the_dummy_backend() {
	desc := default_desc()
	setup(&desc)
	defer {
		shutdown()
	}
	img := make_image(&ImageDesc{
		width:        2
		height:       2
		pixel_format: .rgba8
		usage:        C.sg_image_usage{
			color_attachment: true
		}
	})
	if _ := read_image(img, 2, 2) {
		assert false, 'the dummy backend has no pixels to read'
	} else {
		assert err.msg().contains('dummy backend')
	}
}
