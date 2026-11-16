module render

import volery.internal.sokol_gfx as sg

// begin_prepass_pass opens a single-sample reverse-Z depth pass, optionally
// paired with signed HDR normal output. Call only outside an active pass.
// The caller ends it; canonical view_target alone submits and presents.
pub fn begin_prepass_pass(depth Texture, normal ?Texture) !TrackedRenderPass {
	d := depth.descriptor
	if !sg.is_valid() || d.width <= 0 || d.height <= 0 || d.sample_count != 1
		|| d.dimension != .d2 || d.layers != 1 || d.format != .depth32_float
		|| !d.usage.render_attachment || sg.query_view_state(depth.attachment_view) != .valid {
		return error('render: prepass requires valid single-sample depth32 attachment')
	}
	mut descriptor := sg.Pass{}
	descriptor.attachments.depth_stencil = depth.attachment_view
	descriptor.action.depth.load_action = .clear
	descriptor.action.depth.clear_value = 0
	descriptor.action.depth.store_action = .store
	if n := normal {
		nd := n.descriptor
		if nd.width != d.width || nd.height != d.height || nd.sample_count != 1
			|| nd.dimension != .d2 || nd.layers != 1 || nd.format != .rgba16_float
			|| !nd.usage.render_attachment || sg.query_view_state(n.attachment_view) != .valid {
			return error('render: prepass normal attachment must match depth extent and use rgba16_float')
		}
		descriptor.attachments.colors[0] = n.attachment_view
		descriptor.action.colors[0].load_action = .clear
		descriptor.action.colors[0].clear_value = sg.Color{0, 0, 0, 0}
		descriptor.action.colors[0].store_action = .store
	}
	mut pass := TrackedRenderPass.begin(&descriptor)
	pass.set_viewport(0, 0, d.width, d.height)
	pass.set_scissor_rect(0, 0, d.width, d.height)
	return pass
}
