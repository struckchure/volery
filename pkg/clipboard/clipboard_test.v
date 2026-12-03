module clipboard

import os
import volery.internal.sdl3
import volery.pkg.image

// Without SDL video: Bevy's in-process fallback. With SDL's dummy video
// driver: SDL's own clipboard store, the same path the OS clipboard takes.

fn test_fallback_text_round_trip() {
	assert !system_available()
	mut c := Clipboard{}
	mut first := c.fetch_text()
	assert (first.poll_result() or { panic('none') }).get() or { panic(err) } == ''
	c.set_text('hello') or { panic(err) }
	mut r := c.fetch_text()
	assert (r.poll_result() or { panic('none') }).get() or { panic(err) } == 'hello'
	assert r.poll_result() == none, 'a read is taken once'
	c.fetch_image() or {
		assert err.msg() == 'no suitable clipboard backend was available'
		return
	}
	assert false
}

fn test_encode_checks_the_format() {
	img := image.Image.new(2, 2, .r8_unorm)
	encode_rgba8_png(&img) or {
		assert (err as ClipboardError).kind == .conversion_failure
		return
	}
	assert false
}

fn test_sdl_clipboard_text_and_image() {
	os.setenv('SDL_VIDEO_DRIVER', 'dummy', true)
	if !sdl3.init(sdl3.init_video) {
		eprintln('skipped: SDL video (dummy) unavailable: ${sdl3.get_error()}')
		return
	}
	defer {
		sdl3.quit()
	}
	assert system_available()
	mut c := Clipboard{}
	c.set_text('from volery') or { panic(err) }
	mut r := c.fetch_text()
	assert (r.poll_result() or { panic('none') }).get() or { panic(err) } == 'from volery'
	mut img := image.Image.new(3, 2, .rgba8_unorm_srgb)
	for i in 0 .. img.data.len {
		img.data[i] = u8(i * 7)
	}
	c.set_image(&img) or { panic(err) }
	got := c.fetch_image() or { panic(err) }
	assert got.width == 3 && got.height == 2
	assert got.data == img.data
}
