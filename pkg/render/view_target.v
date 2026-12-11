module render

import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.log as vlog
import volery.pkg.shader
import volery.internal.sokol_gfx as sg

// View targets and the camera driver (Bevy's `ViewTarget`,
// `prepare_view_targets`, `camera_driver` and `upscaling`, T13b). Each
// view draws into a main texture: rgba8 sRGB, or rgba16 float for `Hdr`
// cameras, multisampled per `Msaa` and resolved. Views on the same window
// with compatible output policies and viewports share one main texture, which is
// cleared only by the first of them each frame (Bevy's `ColorAttachment`
// first-use clear). Each view clears depth. The upscaling step then blits
// every main texture onto the window's swapchain, encoding to sRGB there
// because sokol swapchains are not sRGB formats.

// Msaa is a camera's multisample count (Bevy's `Msaa` component; cameras
// without one use 4 samples, Bevy's default).
pub enum Msaa {
	off     = 1
	sample2 = 2
	sample4 = 4
	sample8 = 8
}

// samples returns the sample count.
pub fn (m Msaa) samples() int {
	return int(m)
}

// Hdr marks a camera that renders into a float main texture (Bevy's `Hdr`
// component).
pub struct Hdr {}

// ViewTextures are one main texture set: the colour attachment (multisampled
// when `samples > 1`), its resolve target, and depth.
struct ViewTextures {
mut:
	color   Texture
	resolve ?Texture
	depth   Texture
	cleared bool // cleared by a view this frame
	format  ViewTargetFormat
	// Every view sharing these textures has the same output policy.
	output camera.CameraOutputMode
	// view supplies the common viewport and postprocessing policy.
	view ExtractedView
	// processed is the batch's current resolved color, including tone mapping.
	processed ?Texture
}

// sampled returns the texture the upscaling pass samples.
fn (t &ViewTextures) sampled() Texture {
	if processed := t.processed {
		return processed
	}
	return t.scene_color()
}

// scene_color is never a postprocessed output: clear:none cameras load the
// preceding scene attachment, not a tone-mapped image that would be toned twice.
fn (t &ViewTextures) scene_color() Texture {
	if r := t.resolve {
		return r
	}
	return t.color
}

fn view_textures(mut cache TextureCache, width int, height int, f ViewTargetFormat, depth_binding bool) !ViewTextures {
	ms := f.sample_count > 1
	color := cache.get(TextureDescriptor{
		label:        'main_texture'
		width:        width
		height:       height
		format:       f.color
		sample_count: f.sample_count
		usage:        TextureUsages{
			texture_binding:   !ms
			render_attachment: true
		}
	})!
	mut resolve := ?Texture(none)
	if ms {
		resolve = cache.get(TextureDescriptor{
			label:  'main_texture_resolve'
			width:  width
			height: height
			format: f.color
			usage:  TextureUsages{
				resolve_target: true
			}
		})!
	}
	depth := cache.get(TextureDescriptor{
		label:        'view_depth_texture'
		width:        width
		height:       height
		format:       f.depth
		sample_count: f.sample_count
		usage:        TextureUsages{
			texture_binding:   depth_binding
			render_attachment: true
		}
	})!
	return ViewTextures{
		color:   color
		resolve: resolve
		depth:   depth
		format:  f
	}
}

// BlitPipelines holds the upscaling pipelines per output colour format.
struct BlitPipelines {
mut:
	// shaders by mode: bit 0 encodes to sRGB (windows and screenshots,
	// whose sokol formats are not sRGB; Bevy's are) where unset writes
	// linear, as Bevy does into images (sRGB formats encode on store);
	// bit 1 is the solid clear; bit 2 draws into a window's default
	// framebuffer (`VOLERY_GL_WINDOW`: no GL y flip, D18).
	shaders   [8]?sg.Shader
	pipelines map[int]sg.Pipeline
}

fn (mut b BlitPipelines) get(mut ctx RenderContext, color sg.PixelFormat, depth sg.PixelFormat, blend ?camera.BlendState, encode_srgb bool, samples int, solid bool, window bool) !sg.Pipeline {
	blend_key := if bs := blend { int(bs) + 1 } else { 0 }
	encode := if encode_srgb { 1 } else { 0 }
	mode := encode + (if solid { 2 } else { 0 }) + if window { 4 } else { 0 }
	key := (((int(color) * 1000 + int(depth)) * 8 + blend_key) * 8 + mode) * 16 + samples
	if p := b.pipelines[key] {
		return p
	}
	shaders := ctx.shaders or { return error('render: no shaders for backend ${ctx.device.backend}') }
	mut shd := sg.Shader{}
	if s := b.shaders[mode] {
		shd = s
	} else {
		mut defs := []shader.ShaderDefVal{}
		if encode_srgb {
			defs << shader.def_bool('OUTPUT_SRGB', true)
		}
		if window {
			defs << shader.def_bool('VOLERY_GL_WINDOW', true)
		}
		module_name := if solid { 'core_pipeline::clear' } else { 'core_pipeline::blit' }
		shd = shaders.make_shader(module_name, defs)!
		b.shaders[mode] = shd
	}
	mut desc := sg.PipelineDesc{
		shader:         shd
		primitive_type: .triangles
		color_count:    1
		sample_count:   samples
		label:          c'upscaling'
	}
	desc.colors[0] = C.sg_color_target_state{
		pixel_format: color
		blend:        blend_state(blend)
	}
	desc.depth = C.sg_depth_state{
		pixel_format: depth
		compare:      .always
	}
	p := sg.make_pipeline(&desc)
	if sg.query_pipeline_state(p) != .valid {
		return error('render: creating the upscaling pipeline failed')
	}
	b.pipelines[key] = p
	return p
}

// blend_state maps a camera output blend (none: replace, Bevy's default).
fn blend_state(b ?camera.BlendState) C.sg_blend_state {
	bs := b or { return C.sg_blend_state{} }
	return match bs {
		.replace {
			C.sg_blend_state{}
		}
		.alpha_blending {
			C.sg_blend_state{
				enabled:          true
				src_factor_rgb:   .src_alpha
				dst_factor_rgb:   .one_minus_src_alpha
				src_factor_alpha: .one
				dst_factor_alpha: .one_minus_src_alpha
			}
		}
		.premultiplied_alpha_blending {
			C.sg_blend_state{
				enabled:          true
				src_factor_rgb:   .one
				dst_factor_rgb:   .one_minus_src_alpha
				src_factor_alpha: .one
				dst_factor_alpha: .one_minus_src_alpha
			}
		}
	}
}

fn color_action(c [4]f32) C.sg_color_attachment_action {
	return C.sg_color_attachment_action{
		load_action: .clear
		clear_value: sg.Color{c[0], c[1], c[2], c[3]}
	}
}

// Only adjacent views with the same policy may share attachments. Looking up
// any earlier matching format changes A/B/A camera order into A/A/B, and using
// the first camera's grading silently changes the later camera's output.
fn compatible_view_targets(a &ExtractedView, b &ExtractedView) bool {
	return a.format == b.format && a.viewport == b.viewport && a.output == b.output
		&& a.tonemapping == b.tonemapping && a.deband == b.deband && a.grading == b.grading
}

fn (ctx &RenderContext) can_share_view_target(a &ExtractedView, b &ExtractedView) bool {
	// Hooks may select their policy by camera entity or arbitrary extracted
	// settings. Without a common extensible key, no cross-camera merging is safe.
	return ctx.view_batch_hooks.len == 0 && compatible_view_targets(a, b)
}

// render_views draws `views` (one target, `width` × `height`) into their
// main textures and returns those textures in first-use order (Bevy's
// main passes driven by `camera_driver`).
fn (mut ctx RenderContext) render_views(views []ExtractedView, width int, height int) ![]ViewTextures {
	mut targets := []ViewTextures{}
	for view in views {
		v := view
		mut ti := -1
		if targets.len > 0 && ctx.can_share_view_target(&targets[targets.len - 1].view, &v) {
			ti = targets.len - 1
		}
		mut previous := ?Texture(none)
		if ti < 0 {
			if v.clear == none && targets.len > 0 {
				previous = targets[targets.len - 1].scene_color()
			}
			mut nt := view_textures(mut ctx.texture_cache, width, height, v.format,
				ctx.view_depth_texture_binding(&v))!
			nt.output = v.output
			nt.view = v
			targets << nt
			ti = targets.len - 1
		}
		// Auxiliary passes must finish before the canonical color pass opens.
		// This driver remains the sole owner of main attachments/presentation.
		ctx.prepare_view(&v, width, height)!
		mut t := unsafe { &targets[ti] }
		mut pass := sg.Pass{}
		pass.attachments.colors[0] = t.color.attachment_view
		if r := t.resolve {
			pass.attachments.resolves[0] = r.attachment_view
		}
		pass.attachments.depth_stencil = t.depth.attachment_view
		if !t.cleared {
			// Bevy's first-use clear, shared by every view on the texture: only
			// the first view's clear colour applies. A first view that does
			// not clear starts from the default colour rather than garbage.
			pass.action.colors[0] = color_action(v.clear or { ctx.clear_linear })
			t.cleared = true
		} else {
			pass.action.colors[0] = C.sg_color_attachment_action{
				load_action: .load
			}
		}
		pass.action.depth = C.sg_depth_attachment_action{
			load_action:  .clear
			clear_value:  0 // reverse-Z: far is 0
			store_action: if t.depth.descriptor.usage.texture_binding { .store } else { .dontcare }
		}
		// A pass a draw hook splits (copy_view_main_texture) keeps its
		// colour, multisampled too, and depth for the resumed part.
		splits := ctx.view_main_pass_splits(&v)
		if splits {
			pass.action.colors[0].store_action = .store
			pass.action.depth.store_action = .store
		}
		sg.begin_pass(&pass)
		if source := previous {
			// Carry the immediately preceding scene across a policy/format
			// boundary. Different batches keep distinct attachments, so A/B/A
			// ordering and clear:none work without adopting A's tone for B.
			ctx.copy_scene_color(source, t, width, height) or {
				sg.end_pass()
				return err
			}
		}
		vp := v.viewport
		sg.apply_viewport(vp[0], vp[1], vp[2], vp[3], offscreen_top_left())
		sg.apply_scissor_rect(vp[0], vp[1], vp[2], vp[3], offscreen_top_left())
		ctx.open_view_pass = OpenViewPass{
			pass:     pass
			source:   t.scene_color()
			color:    t.color
			depth:    t.depth
			viewport: vp
			splits:   splits
		}
		ctx.draw_view_hooks(&v)
		ctx.open_view_pass = none
		sg.end_pass()
	}
	// Tonemapping (Bevy's `tonemapping` node): HDR main textures are mapped
	// into an LDR texture; LDR views tonemap in their shaders.
	for mut t in targets {
		depth := if t.depth.descriptor.usage.texture_binding { ?Texture(t.depth) } else { none }
		scene := ctx.process_view_stages(&t.view, width, height, pre_tonemapping_stages,
			t.sampled(), depth)!
		if !t.format.hdr || !t.view.tonemapping.is_enabled() {
			t.processed = ctx.process_view_stages(&t.view, width, height, post_tonemapping_stages,
				scene, depth)!
			continue
		}
		dst := ctx.texture_cache.get(TextureDescriptor{
			label:  'tonemapped_texture'
			width:  width
			height: height
			format: .rgba8_unorm_srgb
			usage:  TextureUsages{
				render_attachment: true
			}
		})!
		ctx.tonemap_graded(scene, dst, &t.view, t.view.tonemapping, t.view.deband,
			t.view.grading)!
		t.processed = ctx.process_view_stages(&t.view, width, height, post_tonemapping_stages,
			dst, depth)!
	}
	return targets
}

// copy_scene_color runs inside the destination's already-open canonical pass.
fn (mut ctx RenderContext) copy_scene_color(source Texture, target &ViewTextures, width int, height int) ! {
	pipeline := ctx.blit.get(mut ctx, target.format.color.pixel_format(),
		target.format.depth.pixel_format(), none, false, target.format.sample_count, false,
		false)!
	sampler := ctx.default_sampler()!
	sg.apply_pipeline(pipeline)
	sg.apply_viewport(0, 0, width, height, offscreen_top_left())
	sg.apply_scissor_rect(0, 0, width, height, offscreen_top_left())
	mut bindings := sg.Bindings{}
	bindings.views[0] = source.view
	bindings.samplers[0] = sampler.handle
	sg.apply_bindings(&bindings)
	sg.draw(0, 3, 1)
}

struct WindowShot {
	texture Texture
	paths   []string
	width   int
	height  int
}

// draw_windows renders, for each window, every view targeting it into its
// main texture, then composites the main textures onto the window's
// swapchain (Bevy's `camera_driver` followed by `upscaling`). All windows
// share one frame and one commit; each is presented after it.
fn (mut ctx RenderContext) draw_windows(windows []ExtractedWindow) ! {
	mut dev := &ctx.device
	metal := dev.backend == .metal_macos || dev.backend == .metal_ios
		|| dev.backend == .metal_simulator
	pool := if metal { sg.metal_pool_push() } else { unsafe { nil } }
	defer {
		if metal {
			sg.metal_pool_pop(pool)
		}
	}
	// The `vlog.bench_span`s time the frame's parts for the bench mode's
	// `VOLERY_BENCH_STAGES` line; they are empty otherwise.
	image_span := vlog.bench_span('image_targets')
	ctx.draw_image_targets()!
	image_span.end()
	primary := primary_window(windows)
	mut shots := []WindowShot{}
	for w in windows {
		swap_color := color_format(w.handles)
		views_span := vlog.bench_span('render_views')
		targets := ctx.render_views(ctx.views_of(w.entity), w.width, w.height)!
		views_span.end()
		// Upscaling: composite the main textures onto the window.
		sc := dev.swapchain(w)
		swap_span := vlog.bench_span('swapchain_pass')
		mut pass := sg.Pass{
			swapchain: sc
		}
		pass.action.colors[0] = color_action(ctx.clear_color)
		sg.begin_pass(&pass)
		ctx.composite(targets, swap_color, .depth_stencil, true, true)!
		sg.end_pass()
		swap_span.end()
		paths := ctx.take_screenshot_paths(w.entity, w.entity == primary)
		if paths.len > 0 {
			shots << WindowShot{
				texture: ctx.capture(targets, w.width, w.height)!
				paths:   paths
				width:   w.width
				height:  w.height
			}
		}
	}
	commit_span := vlog.bench_span('commit')
	if metal && vlog.bench_spans_on() {
		bench_track_gpu()
	}
	sg.commit()
	commit_span.end()
	if ctx.diagnostics != unsafe { nil } {
		mut r := unsafe { ctx.diagnostics }
		r.end_gpu_frame(dev.frame_end_dependency(windows))
	}
	ctx.save_texture_screenshots()
	for shot in shots {
		ctx.save_screenshots(shot.texture, shot.paths, shot.width, shot.height)
	}
	for i, w in windows {
		dev.present(w, i == windows.len - 1 && wants_vsync(w.present_mode))
	}
}

// primary_window is the window with `PrimaryWindow`, else the first one.
fn primary_window(windows []ExtractedWindow) ecs.Entity {
	for w in windows {
		if w.primary {
			return w.entity
		}
	}
	return windows[0].entity
}

// composite blits every main texture into the current pass (Bevy's
// `upscaling`). `window` is set for the pass into a window's default
// framebuffer, the one place GL keeps its bottom-left origin (D18).
fn (mut ctx RenderContext) composite(targets []ViewTextures, color sg.PixelFormat, depth sg.PixelFormat, encode_srgb bool, window bool) ! {
	if targets.len == 0 {
		return
	}
	sampler := ctx.default_sampler()!
	top_left := window || offscreen_top_left()
	for t in targets {
		if t.output.skip {
			continue
		}
		pip := ctx.blit.get(mut ctx, color, depth, t.output.blend_state, encode_srgb, 1,
			false, window)!
		sg.apply_pipeline(pip)
		// The source is a full-size attachment. Keep its UV mapping full-size,
		// but write only this batch's viewport so an isolated split-screen
		// camera cannot overwrite another camera with its cleared margins.
		d := t.color.descriptor
		sg.apply_viewport(0, 0, d.width, d.height, top_left)
		vp := t.view.viewport
		sg.apply_scissor_rect(vp[0], vp[1], vp[2], vp[3], top_left)
		if clear := output_clear_color(t.output.clear_color, ctx.clear_linear) {
			clear_pipeline := ctx.blit.get(mut ctx, color, depth, none, encode_srgb, 1,
				true, window)!
			sg.apply_pipeline(clear_pipeline)
			sg.apply_bindings(&sg.Bindings{})
			sg.apply_uniforms(0, &sg.Range{
				// Sokol copies these stack bytes synchronously.
				ptr:  unsafe { &clear[0] }
				size: uint(4 * sizeof(f32))
			})
			sg.draw(0, 3, 1)
			sg.apply_pipeline(pip)
		}
		mut b := sg.Bindings{}
		b.views[0] = t.sampled().view
		b.samplers[0] = sampler.handle
		sg.apply_bindings(&b)
		sg.draw(0, 3, 1)
	}
}

fn output_clear_color(config camera.ClearColorConfig, default_color [4]f32) ?[4]f32 {
	return match config.kind {
		.none { none }
		.default_color { default_color }
		.custom { linear_array(config.color) }
	}
}

// draw_image_targets renders the cameras that draw to images, before the
// windows (Bevy runs every camera in order; image cameras usually have a
// lower order). Each image gets a render-attachment texture of its size
// and format that replaces its prepared `GpuImage` texture, so materials
// sampling the image see what the camera drew. Images not prepared yet
// are skipped this frame.
fn (mut ctx RenderContext) draw_image_targets() ! {
	mut store := render_assets_opt[GpuImage]() or { return }
	// Removed images must release their render-target allocation even when no
	// camera remains. Prepared images borrow these textures; this map owns them.
	for key, texture in ctx.image_targets {
		if key !in store.assets {
			texture.destroy()
			ctx.image_targets.delete(key)
		}
	}
	views := ctx.image_views()
	if views.len == 0 {
		return
	}
	mut keys := []string{}
	for v in views {
		if v.image_key !in keys {
			keys << v.image_key
		}
	}
	for key in keys {
		gi := store.assets[key] or { continue }
		d := gi.texture.descriptor
		mut fresh := true
		if old := ctx.image_targets[key] {
			od := old.descriptor
			if od.width == d.width && od.height == d.height && od.format == d.format {
				fresh = false
			} else {
				old.destroy()
			}
		}
		if fresh {
			ctx.image_targets[key] = create_texture(TextureDescriptor{
				label:  'image_render_target'
				width:  d.width
				height: d.height
				format: d.format
				usage:  TextureUsages{
					render_attachment: true
				}
			}, [])!
		}
		rt := ctx.image_targets[key] or { continue }
		if gi.texture.image.id != rt.image.id {
			if gi.owns_texture {
				gi.texture.destroy()
			}
			store.assets[key] = GpuImage{
				texture:      rt
				sampler:      gi.sampler
				width:        gi.width
				height:       gi.height
				owns_texture: false
				owns_sampler: gi.owns_sampler
			}
		}
		targets := ctx.render_views(views.filter(it.image_key == key), d.width, d.height)!
		mut pass := sg.Pass{}
		pass.attachments.colors[0] = rt.attachment_view
		pass.action.colors[0] = color_action([f32(0), 0, 0, 0]!)
		sg.begin_pass(&pass)
		ctx.composite(targets, d.format.pixel_format(), .none, false, false)!
		sg.end_pass()
	}
}
