module render

import os
import volery.pkg.ecs
import volery.pkg.image
import volery.internal.sokol_gfx as sg
import log

// Screenshots (Bevy's `Screenshot` with `save_to_disk`): spawn
// `Screenshot{path: 'out.png'}` in the main world and the primary window's
// next frame is saved there as PNG; the entity is despawned once taken.
// The upscaling pass is drawn a second time into an RGBA8 texture that is
// read back after the frame is submitted, so the file holds exactly what
// the window shows.
pub struct Screenshot {
pub:
	path string @[required]
	// window is the window to capture; none is the primary window (Bevy's
	// `Screenshot::primary_window` and `Screenshot::window`).
	window ?ecs.Entity
}

struct TextureScreenshot {
	texture Texture
	path    string
}

// request_texture_screenshot queues a raw numeric RGBA8 capture at the shared
// frame's commit boundary. No tone, exposure, transfer or extra submit is
// applied. The caller must retain the texture through that commit (the
// canonical texture cache and per-view prepass state satisfy this contract).
pub fn (mut ctx RenderContext) request_texture_screenshot(texture Texture, path string) ! {
	d := texture.descriptor
	if path == '' || d.width <= 0 || d.height <= 0 || d.sample_count != 1
		|| d.format != .rgba8_unorm {
		return error('render: raw screenshots require a path and single-sampled RGBA8 numeric texture')
	}
	ctx.pending_texture_screenshots << TextureScreenshot{texture, path}
}

// extract_screenshots takes the pending screenshots out of the main world.
fn extract_screenshots(mut main ecs.World, mut ctx RenderContext) {
	id := ctx.ids.screenshot
	for e in main.entities_with_id(id) {
		p := main.get_by_id(e, id) or { continue }
		shot := unsafe { &Screenshot(p) }
		if target := shot.window {
			ctx.pending_window_screenshots[target.to_bits()] << shot.path
		} else {
			ctx.pending_screenshots << shot.path
		}
		main.despawn(e)
	}
}

// capture draws the composited window into a readable texture. It returns
// the texture to read once the frame is committed.
fn (mut ctx RenderContext) capture(targets []ViewTextures, width int, height int) !Texture {
	t := create_texture(TextureDescriptor{
		label:  'screenshot'
		width:  width
		height: height
		format: .rgba8_unorm
		usage:  TextureUsages{
			render_attachment: true
		}
	}, [])!
	mut pass := sg.Pass{}
	pass.attachments.colors[0] = t.attachment_view
	pass.action.colors[0] = color_action(ctx.clear_color)
	sg.begin_pass(&pass)
	ctx.composite(targets, .rgba8, .none, true, false)!
	sg.end_pass()
	return t
}

// take_screenshot_paths returns and clears the screenshots requested for
// window `e`; the primary window also takes those without a window.
fn (mut ctx RenderContext) take_screenshot_paths(e ecs.Entity, primary bool) []string {
	mut paths := []string{}
	if primary {
		paths << ctx.pending_screenshots
		ctx.pending_screenshots.clear()
	}
	key := e.to_bits()
	if more := ctx.pending_window_screenshots[key] {
		paths << more
		ctx.pending_window_screenshots.delete(key)
	}
	return paths
}

// save_screenshots reads `t` back and writes it to `paths`.
fn (mut ctx RenderContext) save_screenshots(t Texture, paths []string, width int, height int) {
	defer {
		t.destroy()
	}
	write_screenshot(t, paths, width, height)
}

fn (mut ctx RenderContext) save_texture_screenshots() {
	requests := ctx.pending_texture_screenshots.clone()
	ctx.pending_texture_screenshots.clear()
	for request in requests {
		d := request.texture.descriptor
		write_screenshot(request.texture, [request.path], d.width, d.height)
	}
}

fn write_screenshot(t Texture, paths []string, width int, height int) {
	pixels := sg.read_image(t.image, width, height) or {
		log.error('screenshot failed: ${err}')
		return
	}
	img := image.Image{
		width:  u32(width)
		height: u32(height)
		format: .rgba8_unorm
		data:   pixels
	}
	bytes := image.encode_png(&img) or {
		log.error('screenshot failed: ${err}')
		return
	}
	for p in paths {
		os.write_bytes(p, bytes) or {
			log.error('screenshot: writing ${p} failed: ${err}')
			continue
		}
		log.info('Screenshot saved to ${p}')
	}
}
