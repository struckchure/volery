module render

import volery.internal.sokol_gfx as sg

fn test_capabilities_from_compute_backend() {
	c := RenderCapabilities.from(.metal_macos, sg.Features{
		compute:               true
		msaa_texture_bindings: true
	}, sg.Limits{
		max_texture_bindings_per_stage:        32
		max_storage_buffer_bindings_per_stage: 23
		max_color_attachments:                 8
	})
	assert c.has(.compute | .storage_buffers | .fragment_storage_write | .storage_images)
	assert c.has(.msaa_texture_bindings)
	assert !c.has(.dual_source_blending)
	assert c.missing(.compute | .dual_source_blending) == ['dual_source_blending']
	assert c.max_fragment_images == 32
	assert c.max_storage_buffers == 23
	assert c.max_color_attachments == 8
}

// macOS GL 4.1: no compute, no storage, 16 images per stage.
fn test_capabilities_from_gl41() {
	c := RenderCapabilities.from(.glcore, sg.Features{}, sg.Limits{
		max_texture_bindings_per_stage: 16
		max_color_attachments:          8
	})
	assert !c.has(.compute)
	assert !c.has(.fragment_storage_write)
	assert c.has(Capability.zero())
	assert c.missing(.compute | .storage_buffers) == ['compute', 'storage_buffers']
	assert c.max_fragment_images == 16
}

// The dummy backend has no compute: an effect that needs it is refused, and
// logged only the first time.
fn test_supports_refuses_once_on_dummy_backend() {
	mut ctx := RenderContext{}
	ctx.init_headless() or { panic(err) }
	defer { ctx.shutdown() }
	assert ctx.capabilities.backend == .dummy
	assert ctx.capabilities.max_fragment_images == 16
	assert ctx.supports('Bloom', Capability.zero())
	assert !ctx.supports('SSAO', .compute)
	assert !ctx.supports('SSAO', .compute)
	assert ctx.refused_effects.len == 1
	assert !ctx.supports('OIT', .fragment_storage_write)
	assert ctx.refused_effects.len == 2
}
