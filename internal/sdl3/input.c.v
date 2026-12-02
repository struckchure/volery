// Mouse, text, touch, drop and window-state events, cursors and window
// setters used by `volery.sdl` (Phase 5).
module sdl3

@[typedef]
pub struct C.SDL_MouseMotionEvent {
pub mut:
	type      u32
	timestamp u64
	windowID  u32
	which     u32
	state     u32
	x         f32
	y         f32
	xrel      f32
	yrel      f32
}

@[typedef]
pub struct C.SDL_MouseButtonEvent {
pub mut:
	type      u32
	timestamp u64
	windowID  u32
	which     u32
	button    u8
	down      bool
	clicks    u8
	x         f32
	y         f32
}

@[typedef]
pub struct C.SDL_MouseWheelEvent {
pub mut:
	type      u32
	timestamp u64
	windowID  u32
	which     u32
	x         f32
	y         f32
	direction u32
	mouse_x   f32
	mouse_y   f32
}

@[typedef]
pub struct C.SDL_TextInputEvent {
pub mut:
	type      u32
	timestamp u64
	windowID  u32
	text      &char
}

@[typedef]
pub struct C.SDL_TouchFingerEvent {
pub mut:
	type      u32
	timestamp u64
	touchID   u64
	fingerID  u64
	x         f32
	y         f32
	dx        f32
	dy        f32
	pressure  f32
	windowID  u32
}

@[typedef]
pub struct C.SDL_DropEvent {
pub mut:
	type      u32
	timestamp u64
	windowID  u32
	x         f32
	y         f32
	source    &char
	data      &char
}

@[typedef]
pub struct C.SDL_UserEvent {
pub mut:
	type      u32
	timestamp u64
	windowID  u32
	code      i32
	data1     voidptr
	data2     voidptr
}

pub const event_mouse_motion = u32(C.SDL_EVENT_MOUSE_MOTION)
pub const event_mouse_button_down = u32(C.SDL_EVENT_MOUSE_BUTTON_DOWN)
pub const event_mouse_button_up = u32(C.SDL_EVENT_MOUSE_BUTTON_UP)
pub const event_mouse_wheel = u32(C.SDL_EVENT_MOUSE_WHEEL)
pub const event_text_input = u32(C.SDL_EVENT_TEXT_INPUT)
pub const event_finger_down = u32(C.SDL_EVENT_FINGER_DOWN)
pub const event_finger_up = u32(C.SDL_EVENT_FINGER_UP)
pub const event_finger_motion = u32(C.SDL_EVENT_FINGER_MOTION)
pub const event_finger_canceled = u32(C.SDL_EVENT_FINGER_CANCELED)
pub const event_drop_file = u32(C.SDL_EVENT_DROP_FILE)
pub const event_drop_begin = u32(C.SDL_EVENT_DROP_BEGIN)
pub const event_drop_complete = u32(C.SDL_EVENT_DROP_COMPLETE)
pub const event_drop_position = u32(C.SDL_EVENT_DROP_POSITION)
pub const event_user = u32(C.SDL_EVENT_USER)
pub const event_window_shown = u32(C.SDL_EVENT_WINDOW_SHOWN)
pub const event_window_hidden = u32(C.SDL_EVENT_WINDOW_HIDDEN)
pub const event_window_exposed = u32(C.SDL_EVENT_WINDOW_EXPOSED)
pub const event_window_moved = u32(C.SDL_EVENT_WINDOW_MOVED)
pub const event_window_resized = u32(C.SDL_EVENT_WINDOW_RESIZED)
pub const event_window_minimized = u32(C.SDL_EVENT_WINDOW_MINIMIZED)
pub const event_window_maximized = u32(C.SDL_EVENT_WINDOW_MAXIMIZED)
pub const event_window_restored = u32(C.SDL_EVENT_WINDOW_RESTORED)
pub const event_window_mouse_enter = u32(C.SDL_EVENT_WINDOW_MOUSE_ENTER)
pub const event_window_mouse_leave = u32(C.SDL_EVENT_WINDOW_MOUSE_LEAVE)
pub const event_window_focus_gained = u32(C.SDL_EVENT_WINDOW_FOCUS_GAINED)
pub const event_window_focus_lost = u32(C.SDL_EVENT_WINDOW_FOCUS_LOST)
pub const event_window_display_scale_changed = u32(C.SDL_EVENT_WINDOW_DISPLAY_SCALE_CHANGED)
pub const event_window_occluded = u32(C.SDL_EVENT_WINDOW_OCCLUDED)
pub const event_window_destroyed = u32(C.SDL_EVENT_WINDOW_DESTROYED)
pub const event_window_enter_fullscreen = u32(C.SDL_EVENT_WINDOW_ENTER_FULLSCREEN)
pub const event_window_leave_fullscreen = u32(C.SDL_EVENT_WINDOW_LEAVE_FULLSCREEN)
pub const mouse_wheel_flipped = u32(C.SDL_MOUSEWHEEL_FLIPPED)

pub const window_fullscreen = u64(C.SDL_WINDOW_FULLSCREEN)
pub const window_borderless = u64(C.SDL_WINDOW_BORDERLESS)
pub const window_transparent = u64(C.SDL_WINDOW_TRANSPARENT)
pub const window_always_on_top = u64(C.SDL_WINDOW_ALWAYS_ON_TOP)
pub const window_maximized = u64(C.SDL_WINDOW_MAXIMIZED)
pub const window_minimized = u64(C.SDL_WINDOW_MINIMIZED)
pub const windowpos_undefined = i32(C.SDL_WINDOWPOS_UNDEFINED)
pub const windowpos_centered = i32(C.SDL_WINDOWPOS_CENTERED)

pub const kmod_lshift = u16(C.SDL_KMOD_LSHIFT)
pub const kmod_rshift = u16(C.SDL_KMOD_RSHIFT)
pub const kmod_lctrl = u16(C.SDL_KMOD_LCTRL)
pub const kmod_rctrl = u16(C.SDL_KMOD_RCTRL)
pub const kmod_lalt = u16(C.SDL_KMOD_LALT)
pub const kmod_ralt = u16(C.SDL_KMOD_RALT)
pub const kmod_lgui = u16(C.SDL_KMOD_LGUI)
pub const kmod_rgui = u16(C.SDL_KMOD_RGUI)

@[typedef]
pub struct C.SDL_Cursor {}

// Cursor is an SDL cursor.
pub type Cursor = C.SDL_Cursor

fn C.SDL_SetWindowTitle(window &C.SDL_Window, title &char) bool
fn C.SDL_SetWindowResizable(window &C.SDL_Window, resizable bool) bool
fn C.SDL_SetWindowBordered(window &C.SDL_Window, bordered bool) bool
fn C.SDL_SetWindowAlwaysOnTop(window &C.SDL_Window, on_top bool) bool
fn C.SDL_SetWindowPosition(window &C.SDL_Window, x i32, y i32) bool
fn C.SDL_SetWindowFullscreen(window &C.SDL_Window, fullscreen bool) bool
fn C.SDL_SetWindowMinimumSize(window &C.SDL_Window, w i32, h i32) bool
fn C.SDL_SetWindowMaximumSize(window &C.SDL_Window, w i32, h i32) bool
fn C.SDL_HideWindow(window &C.SDL_Window) bool
fn C.SDL_MaximizeWindow(window &C.SDL_Window) bool
fn C.SDL_MinimizeWindow(window &C.SDL_Window) bool
fn C.SDL_RestoreWindow(window &C.SDL_Window) bool
fn C.SDL_RaiseWindow(window &C.SDL_Window) bool
fn C.SDL_GetWindowDisplayScale(window &C.SDL_Window) f32
fn C.SDL_GetWindowPixelDensity(window &C.SDL_Window) f32
fn C.SDL_GetWindowPosition(window &C.SDL_Window, x &i32, y &i32) bool
fn C.SDL_SetWindowRelativeMouseMode(window &C.SDL_Window, enabled bool) bool
fn C.SDL_SetWindowMouseGrab(window &C.SDL_Window, grabbed bool) bool
fn C.SDL_ShowCursor() bool
fn C.SDL_HideCursor() bool
fn C.SDL_CreateSystemCursor(id i32) &C.SDL_Cursor
fn C.SDL_SetCursor(cursor &C.SDL_Cursor) bool
fn C.SDL_DestroyCursor(cursor &C.SDL_Cursor)
fn C.SDL_CreateSurfaceFrom(width i32, height i32, format u32, pixels voidptr, pitch i32) voidptr
fn C.SDL_DestroySurface(surface voidptr)
fn C.SDL_CreateColorCursor(surface voidptr, hot_x i32, hot_y i32) &C.SDL_Cursor
fn C.SDL_StartTextInput(window &C.SDL_Window) bool
fn C.SDL_StopTextInput(window &C.SDL_Window) bool
fn C.SDL_GetModState() u16
fn C.SDL_WaitEventTimeout(event &C.SDL_Event, timeout_ms i32) bool

// set_window_title sets a window's title.
pub fn set_window_title(window &Window, title string) bool {
	return C.SDL_SetWindowTitle(window, &char(title.str))
}

// set_window_resizable allows or forbids resizing by the user.
pub fn set_window_resizable(window &Window, resizable bool) bool {
	return C.SDL_SetWindowResizable(window, resizable)
}

// set_window_bordered shows or hides the decorations.
pub fn set_window_bordered(window &Window, bordered bool) bool {
	return C.SDL_SetWindowBordered(window, bordered)
}

// set_window_always_on_top keeps a window above others.
pub fn set_window_always_on_top(window &Window, on_top bool) bool {
	return C.SDL_SetWindowAlwaysOnTop(window, on_top)
}

// set_window_position moves a window (`windowpos_centered` centres it).
pub fn set_window_position(window &Window, x int, y int) bool {
	return C.SDL_SetWindowPosition(window, i32(x), i32(y))
}

// set_window_fullscreen enters or leaves fullscreen.
pub fn set_window_fullscreen(window &Window, fullscreen bool) bool {
	return C.SDL_SetWindowFullscreen(window, fullscreen)
}

// set_window_minimum_size bounds the size from below (window coordinates).
pub fn set_window_minimum_size(window &Window, w int, h int) bool {
	return C.SDL_SetWindowMinimumSize(window, i32(w), i32(h))
}

// set_window_maximum_size bounds the size from above; 0 for no bound.
pub fn set_window_maximum_size(window &Window, w int, h int) bool {
	return C.SDL_SetWindowMaximumSize(window, i32(w), i32(h))
}

// hide_window hides a window.
pub fn hide_window(window &Window) bool {
	return C.SDL_HideWindow(window)
}

// maximize_window maximizes a window.
pub fn maximize_window(window &Window) bool {
	return C.SDL_MaximizeWindow(window)
}

// minimize_window minimizes a window.
pub fn minimize_window(window &Window) bool {
	return C.SDL_MinimizeWindow(window)
}

// restore_window restores a maximized or minimized window.
pub fn restore_window(window &Window) bool {
	return C.SDL_RestoreWindow(window)
}

// raise_window raises a window and asks for focus.
pub fn raise_window(window &Window) bool {
	return C.SDL_RaiseWindow(window)
}

// get_window_display_scale returns the content scale (pixel density times
// the display's scale), 0 on failure.
pub fn get_window_display_scale(window &Window) f32 {
	return C.SDL_GetWindowDisplayScale(window)
}

// get_window_pixel_density returns pixels per window coordinate.
pub fn get_window_pixel_density(window &Window) f32 {
	return C.SDL_GetWindowPixelDensity(window)
}

// get_window_position returns a window's position.
pub fn get_window_position(window &Window) (int, int) {
	mut x := i32(0)
	mut y := i32(0)
	C.SDL_GetWindowPosition(window, &x, &y)
	return int(x), int(y)
}

// set_window_relative_mouse_mode hides the cursor and reports only
// relative motion.
pub fn set_window_relative_mouse_mode(window &Window, enabled bool) bool {
	return C.SDL_SetWindowRelativeMouseMode(window, enabled)
}

// set_window_mouse_grab confines the mouse to a window.
pub fn set_window_mouse_grab(window &Window, grabbed bool) bool {
	return C.SDL_SetWindowMouseGrab(window, grabbed)
}

// show_cursor shows the cursor.
pub fn show_cursor() bool {
	return C.SDL_ShowCursor()
}

// hide_cursor hides the cursor.
pub fn hide_cursor() bool {
	return C.SDL_HideCursor()
}

// create_system_cursor creates a cursor from an `SDL_SystemCursor` value;
// nil on failure.
pub fn create_system_cursor(id int) &Cursor {
	return C.SDL_CreateSystemCursor(i32(id))
}

// set_cursor makes a cursor active.
pub fn set_cursor(cursor &Cursor) bool {
	return C.SDL_SetCursor(cursor)
}

// create_color_cursor creates a cursor from RGBA8 pixels (`width` x
// `height`, rows top to bottom) with its hotspot; nil on failure.
pub fn create_color_cursor(width int, height int, rgba []u8, hot_x int, hot_y int) &Cursor {
	surface := C.SDL_CreateSurfaceFrom(i32(width), i32(height), u32(C.SDL_PIXELFORMAT_RGBA32),
		rgba.data, i32(width * 4))
	if surface == unsafe { nil } {
		return unsafe { nil }
	}
	defer {
		C.SDL_DestroySurface(surface)
	}
	return C.SDL_CreateColorCursor(surface, i32(hot_x), i32(hot_y))
}

// destroy_cursor frees a cursor.
pub fn destroy_cursor(cursor &Cursor) {
	C.SDL_DestroyCursor(cursor)
}

// start_text_input turns on text and IME events for a window.
pub fn start_text_input(window &Window) bool {
	return C.SDL_StartTextInput(window)
}

// stop_text_input turns off text and IME events for a window.
pub fn stop_text_input(window &Window) bool {
	return C.SDL_StopTextInput(window)
}

// get_mod_state returns the held modifiers (`kmod_*` bits).
pub fn get_mod_state() u16 {
	return C.SDL_GetModState()
}

// wait_event_timeout waits up to `timeout_ms` for an event; false on
// timeout.
pub fn wait_event_timeout(mut event Event, timeout_ms int) bool {
	return C.SDL_WaitEventTimeout(&event, i32(timeout_ms))
}
