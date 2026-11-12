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
