module render

import volery.internal.sokol_gfx as sg

// DepthArray owns only a depth texture and its per-layer attachment views.
// Pass submission and presentation remain owned by the canonical camera driver.
pub struct DepthArray {
pub:
	texture Texture
	layers  []sg.View
}

// create_depth_array allocates a sampleable depth32 array and an attachment view
// for each layer, releasing partial allocations if a layer view cannot be made.
pub fn create_depth_array(size int, count int) !DepthArray {
	if size <= 0 || count <= 0 {
		return error('render: depth array requires positive dimensions')
	}
	texture := create_texture(TextureDescriptor{
		label:     'shadow_depth_array'
		width:     size
		height:    size
		layers:    count
		format:    .depth32_float
		dimension: .d2_array
		usage:     TextureUsages{ render_attachment: true }
	}, [])!
	mut layers := []sg.View{}
	for layer in 0 .. count {
		view := sg.make_view(&sg.ViewDesc{
			depth_stencil_attachment: C.sg_image_view_desc{
				image: texture.image
				slice: layer
			}
		})
		if sg.query_view_state(view) != .valid {
			sg.destroy_view(view)
			for previous in layers {
				sg.destroy_view(previous)
			}
			texture.destroy()
			return error('render: depth layer attachment allocation failed')
		}
		layers << view
	}
	return DepthArray{texture, layers}
}

// destroy releases the layer attachments, sampling view and underlying image.
// Call while the owning render device is alive, never after device teardown.
pub fn (a &DepthArray) destroy() {
	for layer in a.layers {
		sg.destroy_view(layer)
	}
	a.texture.destroy()
}

// begin_layer must be called outside any active pass (BeforeViewHook).
// It clears reverse-Z depth to zero; the caller must end the returned pass.
pub fn (a &DepthArray) begin_layer(layer int) !TrackedRenderPass {
	if layer < 0 || layer >= a.layers.len {
		return error('render: depth layer outside array')
	}
	mut descriptor := sg.Pass{}
	descriptor.attachments.depth_stencil = a.layers[layer]
	descriptor.action.depth.load_action = .clear
	descriptor.action.depth.clear_value = 0
	descriptor.action.depth.store_action = .store
	mut pass := TrackedRenderPass.begin(&descriptor)
	pass.set_viewport(0, 0, a.texture.descriptor.width, a.texture.descriptor.height)
	pass.set_scissor_rect(0, 0, a.texture.descriptor.width, a.texture.descriptor.height)
	return pass
}

// depth_sampling_flip_y maps canonical clip XY to attachment sampling UV.
pub fn depth_sampling_flip_y() bool {
	return sg.query_backend() !in [.glcore, .gles3]
}
