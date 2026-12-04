module render

import volery.internal.sokol_gfx as sg

// begin_prepass_pass opens a single-sample reverse-Z depth pass, optionally
// paired with signed HDR normal output. Call only outside an active pass.
// The caller ends it; canonical view_target alone submits and presents.
pub fn begin_prepass_pass(depth Texture, normal ?Texture) !TrackedRenderPass {
	return begin_prepass_pass_with(depth, normal, none)
}

// begin_prepass_pass_with also attaches motion vectors (Bevy's
// MOTION_VECTOR_PREPASS_FORMAT, rg16_float, cleared to zero), at colour
// attachment 1 after normals or 0 without them, as the prepass shader writes.
pub fn begin_prepass_pass_with(depth Texture, normal ?Texture, motion ?Texture) !TrackedRenderPass {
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
	if m := motion {
		md := m.descriptor
		if md.width != d.width || md.height != d.height || md.sample_count != 1
			|| md.dimension != .d2 || md.layers != 1 || md.format != .rg16_float
			|| !md.usage.render_attachment || sg.query_view_state(m.attachment_view) != .valid {
			return error('render: prepass motion attachment must match depth extent and use rg16_float')
		}
		i := if normal != none { 1 } else { 0 }
		descriptor.attachments.colors[i] = m.attachment_view
		descriptor.action.colors[i].load_action = .clear
		descriptor.action.colors[i].clear_value = sg.Color{0, 0, 0, 0}
		descriptor.action.colors[i].store_action = .store
	}
	mut pass := TrackedRenderPass.begin(&descriptor)
	pass.set_viewport(0, 0, d.width, d.height)
	pass.set_scissor_rect(0, 0, d.width, d.height)
	return pass
}

// begin_gbuffer_pass opens the deferred G-buffer pass (Bevy's deferred
// prepass targets): the G-buffer (rgba32_uint) and lighting pass ids
// (r8_uint), cleared to zero, over the prepass depth, loaded and tested.
pub fn begin_gbuffer_pass(depth Texture, gbuffer Texture, pass_id Texture) !TrackedRenderPass {
	d := depth.descriptor
	if !sg.is_valid() || d.format != .depth32_float || !d.usage.render_attachment
		|| sg.query_view_state(depth.attachment_view) != .valid {
		return error('render: G-buffer pass requires a depth32 attachment')
	}
	for t in [gbuffer, pass_id] {
		td := t.descriptor
		if td.width != d.width || td.height != d.height || td.sample_count != 1
			|| sg.query_view_state(t.attachment_view) != .valid {
			return error('render: G-buffer attachments must match the depth extent')
		}
	}
	if gbuffer.descriptor.format != .rgba32_uint || pass_id.descriptor.format != .r8_uint {
		return error('render: G-buffer is rgba32_uint and pass ids r8_uint')
	}
	mut descriptor := sg.Pass{}
	descriptor.attachments.depth_stencil = depth.attachment_view
	descriptor.action.depth.load_action = .clear
	descriptor.action.depth.clear_value = 0
	descriptor.action.depth.store_action = .store
	for i, t in [gbuffer, pass_id] {
		descriptor.attachments.colors[i] = t.attachment_view
		descriptor.action.colors[i].load_action = .clear
		descriptor.action.colors[i].clear_value = sg.Color{0, 0, 0, 0}
		descriptor.action.colors[i].store_action = .store
	}
	mut pass := TrackedRenderPass.begin(&descriptor)
	pass.set_viewport(0, 0, d.width, d.height)
	pass.set_scissor_rect(0, 0, d.width, d.height)
	return pass
}
