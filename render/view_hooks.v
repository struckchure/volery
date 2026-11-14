module render

// ViewTargetInfo describes the canonical target surrounding a view's pass.
// The dimensions are the full target extent; the view carries its viewport.
pub struct ViewTargetInfo {
pub:
	width  int
	height int
	format ViewTargetFormat
}

// BeforeViewHook prepares a view outside its active color pass. It may render
// shadow/prepass targets through the shared device and pipeline cache, but
// must not commit, present, or replace the canonical main attachments.
pub type BeforeViewHook = fn (view &ExtractedView, target &ViewTargetInfo, mut ctx RenderContext) !

// add_background_view_hook draws behind scene geometry regardless of plugin
// registration order. Skyboxes must not overwrite transparent scene pixels.
pub fn (mut ctx RenderContext) add_background_view_hook(hook ViewDrawHook) {
	ctx.background_view_hooks << hook
}

// add_overlay_view_hook draws debug overlays after all ordinary scene hooks.
// Depth testing remains the overlay pipeline's responsibility.
pub fn (mut ctx RenderContext) add_overlay_view_hook(hook ViewDrawHook) {
	ctx.overlay_view_hooks << hook
}

fn (mut ctx RenderContext) draw_view_hooks(view &ExtractedView) {
	for hook in ctx.background_view_hooks {
		hook(view, mut ctx)
	}
	for hook in ctx.view_hooks {
		hook(view, mut ctx)
	}
	for hook in ctx.overlay_view_hooks {
		hook(view, mut ctx)
	}
}

// add_before_view_hook registers an outside-pass preparation stage. Hooks run
// in registration order before each main view pass; register them at build.
pub fn (mut ctx RenderContext) add_before_view_hook(hook BeforeViewHook) {
	ctx.before_view_hooks << hook
}

fn (mut ctx RenderContext) prepare_view(view &ExtractedView, width int, height int) ! {
	info := ViewTargetInfo{
		width:  width
		height: height
		format: view.format
	}
	for hook in ctx.before_view_hooks {
		hook(view, &info, mut ctx)!
	}
}

// PostProcessStage separates linear HDR effects (bloom) from display-space
// effects (FXAA). Both run outside a pass, once per compatible camera batch.
pub enum PostProcessStage {
	before_tonemapping
	after_tonemapping
}

// ViewBatchHook receives the resolved, single-sampled batch color. It must
// retain its returned texture through composition/commit (normally by using
// ctx.texture_cache), and must not commit or present. The camera driver alone
// owns the main attachments and invokes the canonical tone pass between stages.
pub type ViewBatchHook = fn (view &ExtractedView, target &ViewTargetInfo, stage PostProcessStage, source Texture, mut ctx RenderContext) !Texture

pub fn (mut ctx RenderContext) add_view_batch_hook(hook ViewBatchHook) {
	ctx.view_batch_hooks << hook
}

fn (mut ctx RenderContext) process_view_batch(view &ExtractedView, width int, height int, stage PostProcessStage, source Texture) !Texture {
	info := ViewTargetInfo{
		width:  width
		height: height
		format: view.format
	}
	mut result := source
	for hook in ctx.view_batch_hooks {
		result = hook(view, &info, stage, result, mut ctx)!
		d := result.descriptor
		if d.width != width || d.height != height || d.sample_count != 1
			|| d.format != source.descriptor.format {
			return error('render: a view batch hook must return same-size, same-format resolved color')
		}
	}
	return result
}
