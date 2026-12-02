// Clipboard text. Needs the video subsystem.
module sdl3

fn C.SDL_SetClipboardText(text &char) bool
fn C.SDL_GetClipboardText() &char
fn C.SDL_HasClipboardText() bool

// set_clipboard_text replaces the clipboard text.
pub fn set_clipboard_text(text string) bool {
	return C.SDL_SetClipboardText(&char(text.str))
}

// get_clipboard_text returns the clipboard text, or ''.
pub fn get_clipboard_text() string {
	return take_string(C.SDL_GetClipboardText())
}

// has_clipboard_text reports whether the clipboard holds non-empty text.
pub fn has_clipboard_text() bool {
	return C.SDL_HasClipboardText()
}

// Clipboard data by MIME type (SDL 3's clipboard data API), for images.
type ClipboardDataCallback = fn (userdata voidptr, mime_type &char, size &usize) voidptr

type ClipboardCleanupCallback = fn (userdata voidptr)

fn C.SDL_SetClipboardData(callback ClipboardDataCallback, cleanup ClipboardCleanupCallback, userdata voidptr, mime_types &&char, num_mime_types usize) bool
fn C.SDL_GetClipboardData(mime_type &char, size &usize) voidptr
fn C.SDL_HasClipboardData(mime_type &char) bool

// ClipboardPayload is data offered on the clipboard under one MIME type; SDL
// asks for it through `clipboard_data_cb` while it is on the clipboard. The
// bytes live in C memory, owned by SDL until its cleanup callback.
struct ClipboardPayload {
	data voidptr
	size usize
	mime &char
}

fn clipboard_data_cb(userdata voidptr, mime_type &char, size &usize) voidptr {
	p := unsafe { &ClipboardPayload(userdata) }
	if unsafe { C.strcmp(mime_type, p.mime) } != 0 {
		unsafe {
			*size = 0
		}
		return unsafe { nil }
	}
	unsafe {
		*size = p.size
	}
	return p.data
}

fn clipboard_cleanup_cb(userdata voidptr) {
	p := unsafe { &ClipboardPayload(userdata) }
	unsafe {
		C.free(p.data)
		C.free(p.mime)
		C.free(p)
	}
}

// set_clipboard_data offers `data` on the clipboard as `mime` (for example
// "image/png"). It copies `data` into C memory that SDL frees when the
// clipboard changes.
pub fn set_clipboard_data(mime string, data []u8) bool {
	unsafe {
		mut p := &ClipboardPayload(C.malloc(sizeof(ClipboardPayload)))
		p.data = C.malloc(usize(data.len))
		C.memcpy(p.data, data.data, data.len)
		p.size = usize(data.len)
		p.mime = &char(C.malloc(usize(mime.len + 1)))
		C.memcpy(p.mime, mime.str, mime.len + 1)
		types := [p.mime]
		return C.SDL_SetClipboardData(clipboard_data_cb, clipboard_cleanup_cb, p, &types[0],
			1)
	}
}

// get_clipboard_data returns the clipboard data offered as `mime`, or none.
pub fn get_clipboard_data(mime string) ?[]u8 {
	mut size := usize(0)
	ptr := C.SDL_GetClipboardData(&char(mime.str), &size)
	if ptr == unsafe { nil } {
		return none
	}
	defer {
		C.SDL_free(ptr)
	}
	if size == 0 {
		return none
	}
	return unsafe { (&u8(ptr)).vbytes(int(size)) }.clone()
}

// has_clipboard_data reports whether the clipboard offers `mime`.
pub fn has_clipboard_data(mime string) bool {
	return C.SDL_HasClipboardData(&char(mime.str))
}
