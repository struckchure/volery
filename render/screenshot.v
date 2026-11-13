module render

import os
import volery.ecs
import volery.image
import volery.sys.sokol_gfx as sg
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
}

// extract_screenshots takes the pending screenshots out of the main world.
fn extract_screenshots(mut main ecs.World, mut ctx RenderContext) {
	id := ctx.ids.screenshot
	for e in main.entities_with_id(id) {
		p := main.get_by_id(e, id) or { continue }
		ctx.pending_screenshots << unsafe { &Screenshot(p) }.path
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
	ctx.composite(targets, .rgba8, .none, true)!
	sg.end_pass()
	return t
}

// save_screenshots reads `t` back and writes it to every pending path.
fn (mut ctx RenderContext) save_screenshots(t Texture, width int, height int) {
	paths := ctx.pending_screenshots.clone()
	ctx.pending_screenshots.clear()
	defer {
		t.destroy()
	}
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
