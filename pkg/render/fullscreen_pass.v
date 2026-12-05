module render

import volery.internal.sokol_gfx as sg

// begin_color_pass opens a full-extent, single-sampled color-only pass.
// The caller ends it; the canonical camera driver alone commits/presents.
// Targets must not alias any texture sampled by draws in this pass.
pub fn begin_color_pass(target Texture) !TrackedRenderPass {
	return begin_color_pass_with([target], none)
}

// begin_color_pass_cleared is begin_color_pass, clearing the target to
// `clear` (linear RGBA) first.
pub fn begin_color_pass_cleared(target Texture, clear [4]f32) !TrackedRenderPass {
	return begin_color_pass_with([target], clear)
}

// begin_color_pass_loaded is begin_color_pass, keeping the target's
// contents (a `LoadOp::Load` pass, for effects that blend onto a view's
// colour, as Bevy's volumetric fog does).
pub fn begin_color_pass_loaded(target Texture) !TrackedRenderPass {
	return begin_color_pass_load([target], none, true)
}

// begin_color_pass_targets opens a full-extent pass over several same-size,
// single-sampled colour targets (multiple render targets, as Bevy's
// depth-of-field bokeh pass writes two), in attachment order. The targets'
// contents are undefined until drawn.
pub fn begin_color_pass_targets(targets []Texture) !TrackedRenderPass {
	return begin_color_pass_with(targets, none)
}

fn begin_color_pass_with(targets []Texture, clear ?[4]f32) !TrackedRenderPass {
	return begin_color_pass_load(targets, clear, false)
}

fn begin_color_pass_load(targets []Texture, clear ?[4]f32, load bool) !TrackedRenderPass {
	if !sg.is_valid() {
		return error('render: color pass requires a live device')
	}
	if targets.len == 0 || targets.len > 4 {
		return error('render: a color pass takes 1 to 4 targets')
	}
	d := targets[0].descriptor
	mut descriptor := sg.Pass{}
	for i, target in targets {
		t := target.descriptor
		if t.width <= 0 || t.height <= 0 || t.width != d.width || t.height != d.height
			|| t.sample_count != 1 || t.format.is_depth() || t.dimension != .d2 || t.layers != 1
			|| !t.usage.render_attachment || target.attachment_view.id == 0
			|| sg.query_view_state(target.attachment_view) != .valid {
			return error('render: color pass requires valid single-sampled 2D color attachments of one size')
		}
		descriptor.attachments.colors[i] = target.attachment_view
		descriptor.action.colors[i].load_action = if load { .load } else { .dontcare }
		if c := clear {
			descriptor.action.colors[i].load_action = .clear
			descriptor.action.colors[i].clear_value = sg.Color{c[0], c[1], c[2], c[3]}
		}
	}
	mut pass := TrackedRenderPass.begin(&descriptor)
	pass.set_viewport(0, 0, d.width, d.height)
	pass.set_scissor_rect(0, 0, d.width, d.height)
	return pass
}
