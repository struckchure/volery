module render

import volery.internal.sokol_gfx as sg

fn test_depth_array_has_independent_layer_attachments_and_reverse_z_passes() ! {
	mut ctx := RenderContext{}
	ctx.init_headless()!
	defer { ctx.shutdown() }
	array := create_depth_array(16, 7)!
	defer { array.destroy() }
	assert array.texture.descriptor.dimension == .d2_array
	assert array.texture.descriptor.format == .depth32_float
	assert array.texture.descriptor.sample_count == 1
	assert array.texture.descriptor.layers == 7
	assert sg.query_view_state(array.texture.view) == .valid
	for i, layer in array.layers {
		assert sg.query_view_state(layer) == .valid
		for previous in 0 .. i {
			assert layer.id != array.layers[previous].id
		}
		mut pass := array.begin_layer(i)!
		assert pass.stats.draws == 0
		pass.end()
	}
	if _ := array.begin_layer(-1) {
		assert false
	}
	if _ := array.begin_layer(7) {
		assert false
	}
}

fn test_depth_array_rejects_invalid_extents_before_allocation() {
	for size in [0, -1] {
		if _ := create_depth_array(size, 1) {
			assert false
		}
	}
	for count in [0, -1] {
		if _ := create_depth_array(1, count) {
			assert false
		}
	}
}
