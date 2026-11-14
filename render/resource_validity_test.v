module render

fn test_resource_validity_is_guarded_and_checks_required_views() {
	mut ctx := &RenderContext{}
	assert !GpuBuffer{}.is_valid()
	assert !Sampler{}.is_valid()
	ctx.init_headless() or { panic(err) }
	buffer := create_buffer_with_data(.vertex, []u8{len: 16}, 'validity_probe') or { panic(err) }
	sampler := create_sampler(SamplerDescriptor{}) or { panic(err) }
	texture := create_texture(TextureDescriptor{
		width:  4
		height: 4
		format: .rgba8_unorm
		usage:  TextureUsages{ resolve_target: true }
	}, []) or { panic(err) }
	assert buffer.is_valid() && sampler.is_valid() && texture.is_valid()
	missing_sampling_view := Texture{
		image:           texture.image
		attachment_view: texture.attachment_view
		descriptor:      texture.descriptor
	}
	assert !missing_sampling_view.is_valid()
	missing_resolve_view := Texture{
		image:      texture.image
		view:       texture.view
		descriptor: texture.descriptor
	}
	assert !missing_resolve_view.is_valid()
	buffer.destroy()
	sampler.destroy()
	texture.destroy()
	assert !buffer.is_valid() && !sampler.is_valid() && !texture.is_valid()
	ctx.shutdown()
	// Guarded no-device checks, not assertions about identities on a future
	// device that may recycle these same numeric resource handles.
	assert !buffer.is_valid() && !sampler.is_valid() && !texture.is_valid()
}
