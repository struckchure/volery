// Windows, window properties, Metal views and GL contexts.
module sdl3

@[typedef]
pub struct C.SDL_Window {}

// Window is an SDL window.
pub type Window = C.SDL_Window

pub const window_opengl = u64(C.SDL_WINDOW_OPENGL)
pub const window_hidden = u64(C.SDL_WINDOW_HIDDEN)
pub const window_resizable = u64(C.SDL_WINDOW_RESIZABLE)
pub const window_high_pixel_density = u64(C.SDL_WINDOW_HIGH_PIXEL_DENSITY)
pub const window_metal = u64(C.SDL_WINDOW_METAL)

// Native handles in a window's properties (`get_window_properties`).
pub const prop_window_cocoa_window_pointer = 'SDL.window.cocoa.window'
pub const prop_window_win32_hwnd_pointer = 'SDL.window.win32.hwnd'
pub const prop_window_wayland_surface_pointer = 'SDL.window.wayland.surface'
pub const prop_window_x11_window_number = 'SDL.window.x11.window'

fn C.SDL_GetCurrentVideoDriver() &char
fn C.SDL_CreateWindow(title &char, w i32, h i32, flags u64) &C.SDL_Window
fn C.SDL_SetWindowFillDocument(window &C.SDL_Window, fill bool) bool
fn C.SDL_DestroyWindow(window &C.SDL_Window)
fn C.SDL_ShowWindow(window &C.SDL_Window) bool
fn C.SDL_SetWindowSize(window &C.SDL_Window, w i32, h i32) bool
fn C.SDL_SyncWindow(window &C.SDL_Window) bool
fn C.SDL_GetWindowID(window &C.SDL_Window) u32
fn C.SDL_GetWindowSizeInPixels(window &C.SDL_Window, w &i32, h &i32) bool
fn C.SDL_GetWindowProperties(window &C.SDL_Window) u32
fn C.SDL_GetPointerProperty(props u32, name &char, default_value voidptr) voidptr
fn C.SDL_GetNumberProperty(props u32, name &char, default_value i64) i64

fn C.SDL_Metal_CreateView(window &C.SDL_Window) voidptr
fn C.SDL_Metal_DestroyView(view voidptr)
fn C.SDL_Metal_GetLayer(view voidptr) voidptr

fn C.SDL_GL_SetAttribute(attr i32, value i32) bool
fn C.SDL_GL_CreateContext(window &C.SDL_Window) voidptr
fn C.SDL_GL_DestroyContext(context voidptr) bool
fn C.SDL_GL_MakeCurrent(window &C.SDL_Window, context voidptr) bool
fn C.SDL_GL_SwapWindow(window &C.SDL_Window) bool
fn C.SDL_GL_SetSwapInterval(interval i32) bool
fn C.SDL_GL_GetProcAddress(name &char) voidptr

// get_current_video_driver returns the video driver in use (`cocoa`, …).
pub fn get_current_video_driver() string {
	d := C.SDL_GetCurrentVideoDriver()
	return if d == unsafe { nil } { '' } else { unsafe { cstring_to_vstring(d) } }
}

// create_window opens a window; nil on failure (see `get_error`).
pub fn create_window(title string, w int, h int, flags u64) &Window {
	return C.SDL_CreateWindow(&char(title.str), i32(w), i32(h), flags)
}

// destroy_window closes a window.
pub fn destroy_window(window &Window) {
	C.SDL_DestroyWindow(window)
}

// show_window makes a hidden window visible.
pub fn show_window(window &Window) bool {
	return C.SDL_ShowWindow(window)
}

// set_window_size resizes a window (in window coordinates, not pixels).
pub fn set_window_size(window &Window, w int, h int) bool {
	return C.SDL_SetWindowSize(window, i32(w), i32(h))
}

// sync_window waits until pending window changes (size, position) are applied.
pub fn sync_window(window &Window) bool {
	return C.SDL_SyncWindow(window)
}

// get_window_id returns the id carried by the window's events.
pub fn get_window_id(window &Window) u32 {
	return C.SDL_GetWindowID(window)
}

// get_window_size_in_pixels returns the drawable size, which differs from
// the window size on high-density displays.
pub fn get_window_size_in_pixels(window &Window) (int, int) {
	mut w := i32(0)
	mut h := i32(0)
	C.SDL_GetWindowSizeInPixels(window, &w, &h)
	return int(w), int(h)
}

// get_window_properties returns the window's property set (native handles).
pub fn get_window_properties(window &Window) u32 {
	return C.SDL_GetWindowProperties(window)
}

// get_pointer_property reads a pointer property, or nil.
pub fn get_pointer_property(props u32, name string) voidptr {
	return C.SDL_GetPointerProperty(props, &char(name.str), unsafe { nil })
}

// get_number_property reads a number property, or `default_value`.
pub fn get_number_property(props u32, name string, default_value i64) i64 {
	return C.SDL_GetNumberProperty(props, &char(name.str), default_value)
}

// metal_create_view attaches a Metal view to a `window_metal` window.
pub fn metal_create_view(window &Window) voidptr {
	return C.SDL_Metal_CreateView(window)
}

// metal_destroy_view removes a Metal view; call it before destroying the window.
pub fn metal_destroy_view(view voidptr) {
	C.SDL_Metal_DestroyView(view)
}

// metal_get_layer returns the view's `CAMetalLayer`.
pub fn metal_get_layer(view voidptr) voidptr {
	return C.SDL_Metal_GetLayer(view)
}

// GlAttr mirrors the SDL_GLAttr values the glue sets.
pub enum GlAttr {
	red_size                 = C.SDL_GL_RED_SIZE
	green_size               = C.SDL_GL_GREEN_SIZE
	blue_size                = C.SDL_GL_BLUE_SIZE
	alpha_size               = C.SDL_GL_ALPHA_SIZE
	depth_size               = C.SDL_GL_DEPTH_SIZE
	stencil_size             = C.SDL_GL_STENCIL_SIZE
	doublebuffer             = C.SDL_GL_DOUBLEBUFFER
	multisamplebuffers       = C.SDL_GL_MULTISAMPLEBUFFERS
	multisamplesamples       = C.SDL_GL_MULTISAMPLESAMPLES
	context_major_version    = C.SDL_GL_CONTEXT_MAJOR_VERSION
	context_minor_version    = C.SDL_GL_CONTEXT_MINOR_VERSION
	context_flags            = C.SDL_GL_CONTEXT_FLAGS
	context_profile_mask     = C.SDL_GL_CONTEXT_PROFILE_MASK
	framebuffer_srgb_capable = C.SDL_GL_FRAMEBUFFER_SRGB_CAPABLE
}

pub const gl_context_profile_core = i32(C.SDL_GL_CONTEXT_PROFILE_CORE)
pub const gl_context_profile_es = i32(C.SDL_GL_CONTEXT_PROFILE_ES)
pub const gl_context_forward_compatible_flag = i32(C.SDL_GL_CONTEXT_FORWARD_COMPATIBLE_FLAG)

// gl_set_attribute sets a GL attribute before the context is created.
pub fn gl_set_attribute(attr GlAttr, value int) bool {
	return C.SDL_GL_SetAttribute(i32(attr), i32(value))
}

// gl_create_context creates a GL context for an `window_opengl` window and
// makes it current; nil on failure.
pub fn gl_create_context(window &Window) voidptr {
	return C.SDL_GL_CreateContext(window)
}

// gl_destroy_context deletes a GL context.
pub fn gl_destroy_context(context voidptr) bool {
	return C.SDL_GL_DestroyContext(context)
}

// gl_make_current binds a context to a window on this thread.
pub fn gl_make_current(window &Window, context voidptr) bool {
	return C.SDL_GL_MakeCurrent(window, context)
}

// gl_swap_window presents the window's back buffer.
pub fn gl_swap_window(window &Window) bool {
	return C.SDL_GL_SwapWindow(window)
}

// gl_set_swap_interval sets vsync: 0 off, 1 on, -1 adaptive.
pub fn gl_set_swap_interval(interval int) bool {
	return C.SDL_GL_SetSwapInterval(i32(interval))
}

// gl_get_proc_address looks up a GL function; nil when missing.
pub fn gl_get_proc_address(name string) voidptr {
	return C.SDL_GL_GetProcAddress(&char(name.str))
}

// set_window_fill_document makes an emscripten canvas fill the page and
// resize with it (SDL 3.4; no effect elsewhere).
pub fn set_window_fill_document(window &Window, fill bool) bool {
	return C.SDL_SetWindowFillDocument(window, fill)
}
