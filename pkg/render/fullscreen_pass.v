module render

import volery.internal.sokol_gfx as sg

// begin_color_pass opens a full-extent, single-sampled color-only pass.
// The caller ends it; the canonical camera driver alone commits/presents.
// Targets must not alias any texture sampled by draws in this pass.
pub fn begin_color_pass(target Texture) !TrackedRenderPass {
	d := target.descriptor
	if !sg.is_valid() {
		return error('render: color pass requires a live device')
	}
	if d.width <= 0 || d.height <= 0 || d.sample_count != 1 || d.format.is_depth()
		|| d.dimension != .d2 || d.layers != 1 || !d.usage.render_attachment
		|| target.attachment_view.id == 0
		|| sg.query_view_state(target.attachment_view) != .valid {
		return error('render: color pass requires a valid single-sampled 2D color attachment')
	}
	mut descriptor := sg.Pass{}
	descriptor.attachments.colors[0] = target.attachment_view
	descriptor.action.colors[0].load_action = .dontcare
	mut pass := TrackedRenderPass.begin(&descriptor)
	pass.set_viewport(0, 0, d.width, d.height)
	pass.set_scissor_rect(0, 0, d.width, d.height)
	return pass
}
