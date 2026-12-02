module clipboard

import volery.internal.sdl3
import volery.pkg.app
import volery.pkg.image
import volery.pkg.log

// The clipboard, ported from Bevy 0.20 `bevy_clipboard` (decision D2: the OS
// clipboard through SDL3, where Bevy uses arboard). SDL's clipboard needs the
// video subsystem; without it (headless apps, tests) the resource keeps text in
// an in-process buffer, as Bevy does without its `system_clipboard` feature.
// Images go through the clipboard as PNG.

// ClipboardPlugin adds the `Clipboard` resource (Bevy's `ClipboardPlugin`).
pub struct ClipboardPlugin {}

// build adds the resource.
pub fn (p ClipboardPlugin) build(mut a app.App) {
	a.init_resource[Clipboard]()
}

// ClipboardErrorKind is why a clipboard operation failed (Bevy's
// `ClipboardError` variants).
pub enum ClipboardErrorKind {
	content_not_available
	clipboard_not_supported
	clipboard_occupied
	conversion_failure
	unknown
}

// ClipboardError is a failed clipboard operation (Bevy's `ClipboardError`).
pub struct ClipboardError {
	Error
pub:
	kind        ClipboardErrorKind
	description string
}

// msg prints Bevy's messages.
pub fn (e ClipboardError) msg() string {
	return match e.kind {
		.content_not_available {
			'clipboard contents were unavailable or not in the expected format'
		}
		.clipboard_not_supported { 'no suitable clipboard backend was available' }
		.clipboard_occupied {
			'clipboard access is temporarily locked by another process or thread'
		}
		.conversion_failure { 'data could not be converted to or from the required format' }
		.unknown { 'unknown clipboard error: ${e.description}' }
	}
}

fn clip_error(kind ClipboardErrorKind) IError {
	return ClipboardError{
		kind: kind
	}
}

// ClipboardReadState is the state of a `ClipboardRead`.
pub enum ClipboardReadState {
	ready
	pending
	taken
}

// ClipboardRead is the result of `fetch_text` (Bevy's `ClipboardRead`). On the
// desktop it is ready at once; `pending` is for backends that answer later
// (Bevy's web clipboard), which Volery does not have.
pub struct ClipboardRead {
mut:
	state ClipboardReadState
	text  string
	err   ?IError
}

// ReadResult is a finished read: the text, or the error (Bevy's
// `Result<String, ClipboardError>` inside `poll_result`'s option).
pub struct ReadResult {
pub:
	text string
	err  ?IError
}

// get returns the text or the error.
pub fn (r ReadResult) get() !string {
	if e := r.err {
		return e
	}
	return r.text
}

// poll_result returns the result once, then none (Bevy's
// `ClipboardRead::poll_result`; V has no option of a result, so the result is
// a `ReadResult`).
pub fn (mut r ClipboardRead) poll_result() ?ReadResult {
	if r.state != .ready {
		return none
	}
	r.state = .taken
	return ReadResult{r.text, r.err}
}

// Clipboard reads and writes the clipboard (Bevy's `Clipboard` resource).
pub struct Clipboard {
mut:
	text string // the in-process buffer, without the OS clipboard
}

// system_available reports whether the OS clipboard can be used.
pub fn system_available() bool {
	return sdl3.was_init(sdl3.init_video) != 0
}

fn warn_fallback(op string) {
	log.target('volery_clipboard').warn_once('Clipboard ${op} used an in-process fallback buffer rather than the OS clipboard: the SDL video subsystem is not running.')
}

// fetch_text reads the clipboard's text (Bevy's `fetch_text`).
pub fn (mut c Clipboard) fetch_text() ClipboardRead {
	if system_available() {
		if !sdl3.has_clipboard_text() {
			return ClipboardRead{
				err: clip_error(.content_not_available)
			}
		}
		return ClipboardRead{
			text: sdl3.get_clipboard_text()
		}
	}
	warn_fallback('read')
	return ClipboardRead{
		text: c.text
	}
}

// set_text replaces the clipboard's text (Bevy's `set_text`).
pub fn (mut c Clipboard) set_text(text string) ! {
	if system_available() {
		if !sdl3.set_clipboard_text(text) {
			return ClipboardError{
				kind:        .unknown
				description: sdl3.get_error()
			}
		}
		return
	}
	warn_fallback('write')
	c.text = text
}

// fetch_image reads an image from the clipboard (Bevy's `fetch_image`): PNG
// data, decoded to RGBA8 sRGB.
pub fn (mut c Clipboard) fetch_image() !image.Image {
	if !system_available() {
		return clip_error(.clipboard_not_supported)
	}
	data := sdl3.get_clipboard_data('image/png') or {
		return clip_error(.content_not_available)
	}
	return image.decode(data, .png, true) or { return clip_error(.conversion_failure) }
}

// set_image puts an RGBA8 image on the clipboard as PNG (Bevy's `set_image`).
pub fn (mut c Clipboard) set_image(img &image.Image) ! {
	if !system_available() {
		return clip_error(.clipboard_not_supported)
	}
	png := encode_rgba8_png(img)!
	if !sdl3.set_clipboard_data('image/png', png) {
		return ClipboardError{
			kind:        .unknown
			description: sdl3.get_error()
		}
	}
}

// encode_rgba8_png checks the image as Bevy's `try_imagedata_from_image`
// does (RGBA8 only, data matching the size) and encodes it.
pub fn encode_rgba8_png(img &image.Image) ![]u8 {
	if img.format != .rgba8_unorm && img.format != .rgba8_unorm_srgb {
		return clip_error(.conversion_failure)
	}
	if img.data.len != int(img.width) * int(img.height) * 4 {
		return clip_error(.conversion_failure)
	}
	return image.encode_png(img) or { return clip_error(.conversion_failure) }
}
