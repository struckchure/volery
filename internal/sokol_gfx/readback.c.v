// Readback (spec §3.9): copy an RGBA8 image to the CPU through the native
// handles, as Bevy's screenshots do. Top-left origin on every backend.
// Synchronous. Vulkan has no route for offscreen images upstream
// (spikes/sdl3_sokol/README.md).
module sokol_gfx

fn C.volery_mtl_read_image(texture voidptr, width i32, height i32, out &u8) bool
fn C.volery_gl_read_image(texture u32, target u32, width i32, height i32, out &u8) bool
fn C.volery_d3d11_read_image(texture voidptr, width i32, height i32, out &u8) bool
fn C.sg_reset_state_cache()

// read_image returns the pixels of an RGBA8 image (`width` × `height`) as
// tightly packed rows, top row first. Call it after `commit`.
pub fn read_image(img Image, width int, height int) ![]u8 {
	mut out := []u8{len: width * height * 4}
	$if test || volery_sokol_dummy ? {
		return error('read_image: the dummy backend has no pixels')
	} $else $if volery_gl ?|| linux || android || wasm32_emscripten {
		info := C.sg_gl_query_image_info(img)
		tex := info.tex[info.active_slot]
		ok := C.volery_gl_read_image(tex, info.tex_target, i32(width), i32(height), out.data)
		// The glue changed GL bindings behind sokol's back.
		C.sg_reset_state_cache()
		if !ok {
			return error('read_image: GL framebuffer or glReadPixels failed')
		}
	} $else $if macos {
		info := C.sg_mtl_query_image_info(img)
		if !C.volery_mtl_read_image(info.tex[info.active_slot], i32(width), i32(height), out.data) {
			return error('read_image: Metal blit failed (image must be RGBA8)')
		}
	} $else $if windows {
		info := C.sg_d3d11_query_image_info(img)
		if !C.volery_d3d11_read_image(info.tex2d, i32(width), i32(height), out.data) {
			return error('read_image: D3D11 staging copy failed (image must be RGBA8)')
		}
	} $else {
		return error('read_image: not available on this backend')
	}
	return out
}
