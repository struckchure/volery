// Displays (monitors) and fullscreen modes.
module sdl3

@[typedef]
pub struct C.SDL_Rect {
pub mut:
	x i32
	y i32
	w i32
	h i32
}

@[typedef]
pub struct C.SDL_DisplayMode {
pub mut:
	displayID                u32
	format                   u32
	w                        i32
	h                        i32
	pixel_density            f32
	refresh_rate             f32
	refresh_rate_numerator   i32
	refresh_rate_denominator i32
	internal                 voidptr
}

// DisplayMode is one of a display's modes; sizes are in screen
// coordinates, `pixel_density` converts them to pixels.
pub type DisplayMode = C.SDL_DisplayMode

fn C.SDL_GetDisplays(count &i32) &u32
fn C.SDL_GetPrimaryDisplay() u32
fn C.SDL_GetDisplayName(id u32) &char
fn C.SDL_GetDisplayBounds(id u32, rect &C.SDL_Rect) bool
fn C.SDL_GetDisplayContentScale(id u32) f32
fn C.SDL_GetCurrentDisplayMode(id u32) &C.SDL_DisplayMode
fn C.SDL_GetDesktopDisplayMode(id u32) &C.SDL_DisplayMode
fn C.SDL_GetFullscreenDisplayModes(id u32, count &i32) &&C.SDL_DisplayMode
fn C.SDL_GetDisplayForWindow(window &C.SDL_Window) u32
fn C.SDL_SetWindowFullscreenMode(window &C.SDL_Window, mode &C.SDL_DisplayMode) bool

// get_displays returns the ids of the connected displays.
pub fn get_displays() []u32 {
	mut count := i32(0)
	ids := C.SDL_GetDisplays(&count)
	if ids == unsafe { nil } {
		return []
	}
	mut out := []u32{cap: int(count)}
	for i in 0 .. int(count) {
		out << unsafe { ids[i] }
	}
	C.SDL_free(ids)
	return out
}

// get_primary_display returns the primary display's id; 0 if none.
pub fn get_primary_display() u32 {
	return C.SDL_GetPrimaryDisplay()
}

// get_display_name returns a display's name; none if SDL has none.
pub fn get_display_name(id u32) ?string {
	n := C.SDL_GetDisplayName(id)
	if n == unsafe { nil } {
		return none
	}
	return unsafe { cstring_to_vstring(n) }
}

// get_display_bounds returns a display's position and size in screen
// coordinates.
pub fn get_display_bounds(id u32) ?(int, int, int, int) {
	r := C.SDL_Rect{}
	if !C.SDL_GetDisplayBounds(id, &r) {
		return none
	}
	return int(r.x), int(r.y), int(r.w), int(r.h)
}

// get_display_content_scale returns a display's content scale (the UI
// scale factor); 0 on failure.
pub fn get_display_content_scale(id u32) f32 {
	return C.SDL_GetDisplayContentScale(id)
}

// get_current_display_mode returns a display's current mode.
pub fn get_current_display_mode(id u32) ?DisplayMode {
	m := C.SDL_GetCurrentDisplayMode(id)
	if m == unsafe { nil } {
		return none
	}
	return *m
}

// get_desktop_display_mode returns a display's desktop mode.
pub fn get_desktop_display_mode(id u32) ?DisplayMode {
	m := C.SDL_GetDesktopDisplayMode(id)
	if m == unsafe { nil } {
		return none
	}
	return *m
}

// get_fullscreen_display_modes returns the exclusive fullscreen modes of a
// display, largest first.
pub fn get_fullscreen_display_modes(id u32) []DisplayMode {
	mut count := i32(0)
	modes := C.SDL_GetFullscreenDisplayModes(id, &count)
	if modes == unsafe { nil } {
		return []
	}
	mut out := []DisplayMode{cap: int(count)}
	for i in 0 .. int(count) {
		out << *unsafe { modes[i] }
	}
	C.SDL_free(modes)
	return out
}

// get_display_for_window returns the display a window is mostly on; 0 if
// unknown.
pub fn get_display_for_window(window &Window) u32 {
	return C.SDL_GetDisplayForWindow(window)
}

// set_window_fullscreen_mode sets the exclusive fullscreen mode a window
// uses when fullscreen; none selects borderless desktop fullscreen.
pub fn set_window_fullscreen_mode(window &Window, mode ?DisplayMode) bool {
	if m := mode {
		return C.SDL_SetWindowFullscreenMode(window, &m)
	}
	return C.SDL_SetWindowFullscreenMode(window, unsafe { nil })
}

// windowpos_centered_display is `SDL_WINDOWPOS_CENTERED_DISPLAY(id)`.
pub fn windowpos_centered_display(id u32) int {
	return int(u32(0x2FFF0000) | id)
}

// bits_per_pixel is `SDL_BITSPERPIXEL(format)`.
pub fn bits_per_pixel(format u32) u16 {
	return u16((format >> 8) & 0xFF)
}

// refresh_millihertz is a mode's refresh rate in mHz (0 if unspecified),
// from the exact fraction when SDL has one.
pub fn (m &DisplayMode) refresh_millihertz() u32 {
	if m.refresh_rate_denominator > 0 {
		return u32(i64(m.refresh_rate_numerator) * 1000 / i64(m.refresh_rate_denominator))
	}
	return u32(m.refresh_rate * 1000 + 0.5)
}
