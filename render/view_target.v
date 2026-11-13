module render

import volery.shader
import volery.sys.sokol_gfx as sg

// View targets and the camera driver (Bevy's `ViewTarget`,
// `prepare_view_targets`, `camera_driver` and `upscaling`, T13b). Each
// view draws into a main texture: rgba8 sRGB, or rgba16 float for `Hdr`
// cameras, multisampled per `Msaa` and resolved. Views on the same window
// with the same HDR and MSAA settings share one main texture, which is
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
}

// sampled returns the texture the upscaling pass samples.
fn (t &ViewTextures) sampled() Texture {
	if r := t.resolve {
		return r
	}
	return t.color
}

fn view_textures(mut cache TextureCache, width int, height int, f ViewTargetFormat) !ViewTextures {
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
			texture_binding:   false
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
	shader    ?sg.Shader
	pipelines map[int]sg.Pipeline
}

fn (mut b BlitPipelines) get(mut ctx RenderContext, color sg.PixelFormat, depth sg.PixelFormat) !sg.Pipeline {
	key := int(color) * 1000 + int(depth)
	if p := b.pipelines[key] {
		return p
	}
	shaders := ctx.shaders or { return error('render: no shaders for backend ${ctx.device.backend}') }
	mut shd := sg.Shader{}
	if s := b.shader {
		shd = s
	} else {
		shd = shaders.make_shader('core_pipeline::blit', [shader.def_bool('OUTPUT_SRGB', true)])!
		b.shader = shd
	}
	mut desc := sg.PipelineDesc{
		shader:         shd
		primitive_type: .triangles
		color_count:    1
		sample_count:   1
		label:          c'upscaling'
	}
	desc.colors[0] = C.sg_color_target_state{
		pixel_format: color
		blend:        C.sg_blend_state{
			enabled:          true
			src_factor_rgb:   .src_alpha
			dst_factor_rgb:   .one_minus_src_alpha
			src_factor_alpha: .one
			dst_factor_alpha: .one_minus_src_alpha
		}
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

fn color_action(c [4]f32) C.sg_color_attachment_action {
	return C.sg_color_attachment_action{
		load_action: .clear
		clear_value: sg.Color{c[0], c[1], c[2], c[3]}
	}
}

// draw_window renders every view targeting window `w` into its main
// texture, then composites the main textures onto the swapchain (Bevy's
// `camera_driver` followed by `upscaling`).
fn (mut ctx RenderContext) draw_window(w ExtractedWindow) ! {
	mut dev := &ctx.device
	views := ctx.views_of(w.entity)
	swap_color := color_format(w.handles)
	// Main textures used this frame, in first-use order.
	mut targets := []ViewTextures{}
	for view in views {
		mut v := view
		v.format = ViewTargetFormat{
			color:        if v.hdr { TextureFormat.rgba16_float } else { .rgba8_unorm_srgb }
			sample_count: v.msaa
			hdr:          v.hdr
		}
		mut ti := -1
		for i, t in targets {
			if t.format == v.format {
				ti = i
				break
			}
		}
		if ti < 0 {
			targets << view_textures(mut ctx.texture_cache, w.width, w.height, v.format)!
			ti = targets.len - 1
		}
		mut t := unsafe { &targets[ti] }
		mut pass := sg.Pass{}
		pass.attachments.colors[0] = t.color.attachment_view
		if r := t.resolve {
			pass.attachments.resolves[0] = r.attachment_view
		}
		pass.attachments.depth_stencil = t.depth.attachment_view
		if !t.cleared {
			// Bevy's first-use clear; a camera that does not clear still
			// starts from the default colour rather than garbage.
			pass.action.colors[0] = color_action(v.clear or { ctx.clear_linear })
			t.cleared = true
		} else if c := v.clear {
			pass.action.colors[0] = color_action(c)
		} else {
			pass.action.colors[0] = C.sg_color_attachment_action{
				load_action: .load
			}
		}
		pass.action.depth = C.sg_depth_attachment_action{
			load_action: .clear
			clear_value: 0 // reverse-Z: far is 0
		}
		sg.begin_pass(&pass)
		vp := v.viewport
		sg.apply_viewport(vp[0], vp[1], vp[2], vp[3], true)
		for h in ctx.view_hooks {
			h(&v, mut ctx)
		}
		sg.end_pass()
	}
	// Upscaling: composite the main textures onto the window.
	sc, pool := dev.swapchain()
	mut pass := sg.Pass{
		swapchain: sc
	}
	pass.action.colors[0] = color_action(ctx.clear_color)
	sg.begin_pass(&pass)
	ctx.composite(targets, swap_color, .depth_stencil)!
	sg.end_pass()
	mut shot := ?Texture(none)
	if ctx.pending_screenshots.len > 0 {
		shot = ctx.capture(targets, w.width, w.height)!
	}
	sg.commit()
	if t := shot {
		ctx.save_screenshots(t, w.width, w.height)
	}
	dev.present(pool)
}

// composite blits every main texture into the current pass (Bevy's
// `upscaling`).
fn (mut ctx RenderContext) composite(targets []ViewTextures, color sg.PixelFormat, depth sg.PixelFormat) ! {
	if targets.len == 0 {
		return
	}
	pip := ctx.blit.get(mut ctx, color, depth)!
	sampler := ctx.default_sampler()!
	sg.apply_pipeline(pip)
	for t in targets {
		mut b := sg.Bindings{}
		b.views[0] = t.sampled().view
		b.samplers[0] = sampler.handle
		sg.apply_bindings(&b)
		sg.draw(0, 3, 1)
	}
}
