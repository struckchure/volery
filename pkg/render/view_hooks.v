module render

import volery.internal.sokol_gfx as sg
import volery.pkg.log as vlog

// ViewTargetInfo describes the canonical target surrounding a view's pass.
// The dimensions are the full target extent; the view carries its viewport.
pub struct ViewTargetInfo {
pub:
	width  int
	height int
	format ViewTargetFormat
	// depth is the view's main depth texture, bindable for sampling, when a
	// `ViewDepthTextureQuery` asked for it (Bevy's `ViewDepthTexture` with
	// `TEXTURE_BINDING` in `Camera3d::depth_texture_usages`). It holds the
	// batch's depth (multisampled when the view is) after the main passes.
	depth ?Texture
}

// ViewDepthTextureQuery reports whether a view's main depth texture must be
// bindable for sampling (Bevy's effects add `TextureUsages::TEXTURE_BINDING`
// to `Camera3d::depth_texture_usages`, as depth of field does).
pub type ViewDepthTextureQuery = fn (view &ExtractedView) bool

// add_view_depth_texture_query registers a query; a view whose depth any
// query asks for gets a sampleable depth texture in `ViewTargetInfo.depth`.
// Multisampled depth is bindable only with `msaa_texture_bindings`.
pub fn (mut ctx RenderContext) add_view_depth_texture_query(query ViewDepthTextureQuery) {
	ctx.depth_texture_queries << query
}

fn (ctx &RenderContext) view_depth_texture_binding(view &ExtractedView) bool {
	if view.format.sample_count > 1 && !ctx.capabilities.has(.msaa_texture_bindings) {
		return false
	}
	for query in ctx.depth_texture_queries {
		if query(view) {
			return true
		}
	}
	return false
}

// ViewMainPassSplitQuery reports whether a view's draw hooks copy its main
// texture during its main pass (`copy_view_main_texture`), as Bevy's
// transmissive steps copy the main texture between their render passes.
// Such a view's main pass stores its colour and depth so that it can be
// resumed.
pub type ViewMainPassSplitQuery = fn (view &ExtractedView) bool

// add_view_main_pass_split_query registers a query (see
// `ViewMainPassSplitQuery`).
pub fn (mut ctx RenderContext) add_view_main_pass_split_query(query ViewMainPassSplitQuery) {
	ctx.split_queries << query
}

fn (ctx &RenderContext) view_main_pass_splits(view &ExtractedView) bool {
	for query in ctx.split_queries {
		if query(view) {
			return true
		}
	}
	return false
}

// OpenViewPass is the view main pass the draw hooks run in: its
// attachments, the texture that holds its resolved colour after the pass,
// and the view's viewport.
pub struct OpenViewPass {
	pass     sg.Pass
	source   Texture
	color    Texture // the colour attachment (multisampled when the view is)
	depth    Texture
	viewport [4]int
	splits   bool
}

// copy_view_main_texture copies the open view main pass's colour so far into
// `dst` (single-sampled, the view's colour format and the target's size)
// and resumes the pass (Bevy's `copy_texture_to_texture` of the main texture
// between transmissive steps; sokol copies by drawing, and not inside a
// pass). Call it from a draw hook of a view that a
// `ViewMainPassSplitQuery` asked for; the hook's pass state (pipeline,
// bindings, uniforms) must be applied again afterwards.
pub fn (mut ctx RenderContext) copy_view_main_texture(dst Texture) ! {
	open := ctx.open_view_pass or { return error('render: copy_view_main_texture outside a view main pass') }
	if !open.splits {
		return error('render: the view main pass cannot be split; register a ViewMainPassSplitQuery')
	}
	d := dst.descriptor
	if d.sample_count != 1 || d.format != open.source.descriptor.format
		|| d.width != open.source.descriptor.width || d.height != open.source.descriptor.height
		|| !d.usage.render_attachment {
		return error('render: copy_view_main_texture needs a single-sampled ${open.source.descriptor.format} ${open.source.descriptor.width}x${open.source.descriptor.height} render attachment')
	}
	sg.end_pass()
	ctx.blit_into(open.source, dst)!
	resume_view_main_pass(open)
}

// ViewMainPassDraw draws into a colour-only pass over a view's main colour
// attachment, with the view's depth so far bindable (see
// `draw_over_view_main_pass`).
pub type ViewMainPassDraw = fn (depth Texture, mut pass TrackedRenderPass)

// draw_over_view_main_pass ends the open view main pass, runs `draw` in a
// colour-only pass on its colour attachment (loaded and stored,
// multisampled when the view is, the view's viewport set) with the main
// depth texture to sample, and resumes the main pass (Bevy's passes that
// read the view depth between the main opaque and transparent passes, as
// the atmosphere's `render_sky` does; sokol cannot sample an attachment of
// the open pass). Call it from a draw hook of a view that a
// `ViewMainPassSplitQuery` and a `ViewDepthTextureQuery` asked for; pass
// state must be applied again afterwards.
pub fn (mut ctx RenderContext) draw_over_view_main_pass(draw ViewMainPassDraw) ! {
	depth, mut pass := ctx.begin_over_view_main_pass()!
	draw(depth, mut pass)
	ctx.end_over_view_main_pass(mut pass)
}

// begin_over_view_main_pass is the first half of `draw_over_view_main_pass`,
// for a caller that draws without a closure: it suspends the open view main
// pass and returns its depth texture and a pass on its colour target. Draw,
// then call `end_over_view_main_pass`.
pub fn (mut ctx RenderContext) begin_over_view_main_pass() !(Texture, TrackedRenderPass) {
	open := ctx.open_view_pass or { return error('render: draw_over_view_main_pass outside a view main pass') }
	if !open.splits || !open.depth.descriptor.usage.texture_binding {
		return error('render: the view main pass cannot be split with its depth bound; register a ViewMainPassSplitQuery and a ViewDepthTextureQuery')
	}
	sg.end_pass()
	mut over := sg.Pass{}
	over.attachments.colors[0] = open.color.attachment_view
	over.action.colors[0] = C.sg_color_attachment_action{
		load_action:  .load
		store_action: .store
	}
	mut pass := TrackedRenderPass.begin(&over)
	vp := open.viewport
	pass.set_viewport(vp[0], vp[1], vp[2], vp[3])
	pass.set_scissor_rect(vp[0], vp[1], vp[2], vp[3])
	return open.depth, pass
}

// end_over_view_main_pass ends `pass` and resumes the view main pass.
pub fn (mut ctx RenderContext) end_over_view_main_pass(mut pass TrackedRenderPass) {
	pass.end()
	if open := ctx.open_view_pass {
		resume_view_main_pass(open)
	}
}

// restart_view_main_pass ends the open view main pass and resumes it in a
// new pass with its colour and depth loaded, so that draws after it see what
// fragment shaders wrote to storage buffers before it (Bevy runs such
// readers, like the order-independent transparency resolve, as their own
// render pass; sokol forbids reading a buffer in the pass whose fragment
// shaders write it). Call it from a draw hook of a view that a
// `ViewMainPassSplitQuery` asked for; the hook's pass state must be applied
// again afterwards.
pub fn (mut ctx RenderContext) restart_view_main_pass() ! {
	open := ctx.open_view_pass or { return error('render: restart_view_main_pass outside a view main pass') }
	if !open.splits {
		return error('render: the view main pass cannot be split; register a ViewMainPassSplitQuery')
	}
	sg.end_pass()
	resume_view_main_pass(open)
}

// resume_view_main_pass begins `open`'s pass again, loading its colour and
// depth, with its viewport and scissor.
fn resume_view_main_pass(open OpenViewPass) {
	mut resumed := open.pass
	resumed.action.colors[0] = C.sg_color_attachment_action{
		load_action:  .load
		store_action: .store
	}
	resumed.action.depth = C.sg_depth_attachment_action{
		load_action:  .load
		store_action: .store
	}
	sg.begin_pass(&resumed)
	vp := open.viewport
	sg.apply_viewport(vp[0], vp[1], vp[2], vp[3], offscreen_top_left())
	sg.apply_scissor_rect(vp[0], vp[1], vp[2], vp[3], offscreen_top_left())
}

// copy_texture copies `src` into `dst` (a single-sampled render attachment
// of the same size and format) by drawing, outside any pass: sokol has no
// texture copies, so this stands in for Bevy's `copy_texture_to_texture`
// (volumetric fog draws onto a copy of a view's resolved colour).
pub fn (mut ctx RenderContext) copy_texture(src Texture, dst Texture) ! {
	if _ := ctx.open_view_pass {
		return error('render: copy_texture inside a view main pass')
	}
	s, d := src.descriptor, dst.descriptor
	if d.sample_count != 1 || s.sample_count != 1 || d.format != s.format || d.width != s.width
		|| d.height != s.height || !d.usage.render_attachment {
		return error('render: copy_texture needs a single-sampled ${s.format} ${s.width}x${s.height} render attachment')
	}
	ctx.blit_into(src, dst)!
}

fn (mut ctx RenderContext) blit_into(src Texture, dst Texture) ! {
	d := dst.descriptor
	pipeline := ctx.blit.get(mut ctx, d.format.pixel_format(), .none, none, false, 1, false,
		false)!
	sampler := ctx.default_sampler()!
	mut copy := sg.Pass{}
	copy.attachments.colors[0] = dst.attachment_view
	copy.action.colors[0].load_action = .dontcare
	sg.begin_pass(&copy)
	sg.apply_pipeline(pipeline)
	sg.apply_viewport(0, 0, d.width, d.height, offscreen_top_left())
	sg.apply_scissor_rect(0, 0, d.width, d.height, offscreen_top_left())
	mut bindings := sg.Bindings{}
	bindings.views[0] = src.view
	bindings.samplers[0] = sampler.handle
	sg.apply_bindings(&bindings)
	sg.draw(0, 3, 1)
	sg.end_pass()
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
	span := vlog.trace_span('main_pass', 'volery.render', '')
	timing := ctx.time_span('main_pass')
	defer {
		span.end()
		timing.end()
	}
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
	span := vlog.trace_span('prepare_view', 'volery.render', '')
	timing := ctx.time_span('prepare_view')
	defer {
		span.end()
		timing.end()
	}
	for hook in ctx.before_view_hooks {
		hook(view, &info, mut ctx)!
	}
}

// ViewPrepassTextures are a view's prepass outputs this frame (Bevy's
// core_pipeline `ViewPrepassTextures`): single-sampled depth (a copy, with
// `DepthPrepass`), signed world normals in rgba16_float (`NormalPrepass`) and
// rg16_float motion vectors in UV units (`MotionVectorPrepass`) and the
// rgba32_uint G-buffer (`DeferredPrepass`, once drawn this frame).
pub struct ViewPrepassTextures {
pub:
	depth          ?Texture
	normal         ?Texture
	motion_vectors ?Texture
	deferred       ?Texture
}

// ViewPrepassTexturesFn returns a view's prepass textures, none when the
// view has no ready prepass.
pub type ViewPrepassTexturesFn = fn (view ViewKey) ?ViewPrepassTextures

// set_view_prepass_textures registers the prepass owner's lookup (pbr's
// `PrepassPlugin`), so post-processing reads the prepass without depending
// on the module that renders it.
pub fn (mut ctx RenderContext) set_view_prepass_textures(source ViewPrepassTexturesFn) {
	ctx.prepass_textures = source
}

// view_prepass_textures returns `view`'s prepass textures this frame.
pub fn (ctx &RenderContext) view_prepass_textures(view ViewKey) ?ViewPrepassTextures {
	source := ctx.prepass_textures or { return none }
	return source(view)
}

// ViewAutoExposureFn returns the storage buffer holding a view's auto
// exposure this frame (one f32, in F-stops), none when auto exposure did
// not run for it.
pub type ViewAutoExposureFn = fn (view &ExtractedView) ?AutoExposureSource

// AutoExposureSource is where a view's exposure is this frame: a storage
// buffer (the compute path) or a 1x1 R32F texture (the fragment path on
// devices without compute, D15).
pub type AutoExposureSource = StorageBuffer | Texture

// set_view_auto_exposure registers auto exposure's lookup
// (post_process's `AutoExposurePlugin`). Bevy's auto exposure adds its
// result to the view's colour-grading exposure on the GPU; Volery's view
// block is filled on the CPU, so the tonemapping pass reads the buffer
// (the AUTO_EXPOSURE def) and adds it there instead.
pub fn (mut ctx RenderContext) set_view_auto_exposure(source ViewAutoExposureFn) {
	ctx.auto_exposure = source
}

// view_auto_exposure returns `view`'s auto exposure buffer this frame.
pub fn (ctx &RenderContext) view_auto_exposure(view &ExtractedView) ?AutoExposureSource {
	source := ctx.auto_exposure or { return none }
	return source(view)
}

// PostProcessStage names the camera driver's post-processing slots, run in
// declaration order (Bevy 0.20's Core3d schedule: volumetric fog after the
// main pass, `EarlyPostProcess`, then
// `motion_blur.before(bloom)`, `bloom.before(tonemapping)`,
// `depth_of_field.after(bloom)`, `post_processing.after(depth_of_field)`,
// `auto_exposure.before(tonemapping)`, tonemapping, `fxaa` / `smaa`
// `.after(tonemapping)`, `cas.after(fxaa).after(smaa)`, then dev_tools'
// `render_debug_overlay.after(PostProcess)`). Each stage runs
// outside a pass, once per compatible camera batch; a hook acts in its own
// stage and returns the source unchanged in the others. Stages before
// `after_tonemapping` see linear scene colour (HDR when the view is HDR).
pub enum PostProcessStage {
	// volumetric_fog draws fog volumes onto the scene colour (Bevy's
	// `volumetric_fog.after(MainPass).before(EarlyPostProcess)`).
	volumetric_fog
	early_post_process // TAA
	motion_blur
	bloom
	depth_of_field
	effect_stack // chromatic aberration, lens distortion, vignette
	auto_exposure
	after_tonemapping // FXAA, SMAA
	contrast_adaptive_sharpening
	// debug_overlay draws dev_tools' render debug overlay over the finished
	// image (Bevy's `render_debug_overlay.after(Core3dSystems::PostProcess)`).
	debug_overlay
}

// pre_tonemapping_stages are the stages before the tonemapping pass, in order.
pub const pre_tonemapping_stages = [PostProcessStage.volumetric_fog, .early_post_process, .motion_blur,
	.bloom, .depth_of_field, .effect_stack, .auto_exposure]

// post_tonemapping_stages are the stages after the tonemapping pass, in order.
pub const post_tonemapping_stages = [PostProcessStage.after_tonemapping, .contrast_adaptive_sharpening,
	.debug_overlay]

// ViewBatchHook receives the resolved, single-sampled batch color. It must
// retain its returned texture through composition/commit (normally by using
// ctx.texture_cache), and must not commit or present. The camera driver alone
// owns the main attachments and invokes the canonical tone pass between stages.
pub type ViewBatchHook = fn (view &ExtractedView, target &ViewTargetInfo, stage PostProcessStage, source Texture, mut ctx RenderContext) !Texture

// add_view_batch_hook registers a post-processing hook; it is called once
// per stage in `pre_tonemapping_stages` and `post_tonemapping_stages` order.
pub fn (mut ctx RenderContext) add_view_batch_hook(hook ViewBatchHook) {
	ctx.view_batch_hooks << hook
}

fn (mut ctx RenderContext) process_view_batch(view &ExtractedView, width int, height int, stage PostProcessStage, source Texture, depth ?Texture) !Texture {
	info := ViewTargetInfo{
		width:  width
		height: height
		format: view.format
		depth:  depth
	}
	span := if vlog.tracing() && ctx.view_batch_hooks.len > 0 {
		vlog.trace_span(stage.str(), 'volery.render', '')
	} else {
		vlog.TraceSpan{}
	}
	timing := if ctx.view_batch_hooks.len > 0 {
		ctx.time_span(stage.str())
	} else {
		RenderTimeSpan{}
	}
	defer {
		span.end()
		timing.end()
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

fn (mut ctx RenderContext) process_view_stages(view &ExtractedView, width int, height int, stages []PostProcessStage, source Texture, depth ?Texture) !Texture {
	mut result := source
	for stage in stages {
		result = ctx.process_view_batch(view, width, height, stage, result, depth)!
	}
	return result
}
