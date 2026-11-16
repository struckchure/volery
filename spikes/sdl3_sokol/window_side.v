// Window side: the only file that talks to SDL3.
module main

import volery.internal.sdl3

struct WindowSide {
mut:
	win        &sdl3.Window = unsafe { nil }
	metal_view voidptr
	gl_context voidptr
}

// use_gl mirrors the render side's compile-time backend choice.
const use_gl = $if volery_gl ?|| linux { true } $else { false }

struct WindowEvents {
	quit    bool
	resized bool
	width   int
	height  int
}

fn WindowSide.open(title string, w int, h int) !WindowSide {
	if !sdl3.init(sdl3.init_video) {
		return error(sdl3.get_error())
	}
	mut flags := sdl3.window_resizable | sdl3.window_high_pixel_density
	if use_gl {
		// GL 4.1 core is the newest macOS offers; elsewhere 4.3 core.
		minor := $if macos { 1 } $else { 3 }
		sdl3.gl_set_attribute(.context_major_version, 4)
		sdl3.gl_set_attribute(.context_minor_version, minor)
		sdl3.gl_set_attribute(.context_profile_mask, sdl3.gl_context_profile_core)
		sdl3.gl_set_attribute(.context_flags, sdl3.gl_context_forward_compatible_flag)
		sdl3.gl_set_attribute(.doublebuffer, 1)
		sdl3.gl_set_attribute(.depth_size, 24)
		sdl3.gl_set_attribute(.stencil_size, 8)
		flags |= sdl3.window_opengl
	} else {
		$if macos {
			flags |= sdl3.window_metal
		}
	}
	win := sdl3.create_window(title, w, h, flags)
	if win == unsafe { nil } {
		return error(sdl3.get_error())
	}
	mut side := WindowSide{
		win: win
	}
	if use_gl {
		side.gl_context = sdl3.gl_create_context(win)
		if side.gl_context == unsafe { nil } {
			return error(sdl3.get_error())
		}
		sdl3.gl_make_current(win, side.gl_context)
		sdl3.gl_set_swap_interval(1)
	} else {
		$if macos {
			side.metal_view = sdl3.metal_create_view(win)
			if side.metal_view == unsafe { nil } {
				return error(sdl3.get_error())
			}
		}
	}
	return side
}

fn (w &WindowSide) surface() SurfaceHandles {
	if use_gl {
		win := w.win
		return GlSurface{
			swap: fn [win] () {
				sdl3.gl_swap_window(win)
			}
		}
	}
	$if windows {
		props := sdl3.get_window_properties(w.win)
		return D3d11Surface{
			hwnd: sdl3.get_pointer_property(props, sdl3.prop_window_win32_hwnd_pointer)
		}
	}
	return MetalSurface{
		layer: sdl3.metal_get_layer(w.metal_view)
	}
}

fn (w &WindowSide) pixel_size() (int, int) {
	return sdl3.get_window_size_in_pixels(w.win)
}

fn (w &WindowSide) set_size(width int, height int) {
	sdl3.set_window_size(w.win, width, height)
	sdl3.sync_window(w.win)
}

// poll drains SDL's queue: quit on close, and the last drawable size if it
// changed.
fn (mut w WindowSide) poll() WindowEvents {
	mut quit := false
	mut resized := false
	mut ev := sdl3.Event{}
	for sdl3.poll_event(mut ev) {
		t := unsafe { ev.type }
		if t == sdl3.event_quit || t == sdl3.event_window_close_requested {
			quit = true
		} else if t == sdl3.event_window_pixel_size_changed {
			resized = true
		}
	}
	width, height := w.pixel_size()
	return WindowEvents{
		quit:    quit
		resized: resized
		width:   width
		height:  height
	}
}

fn (mut w WindowSide) close() {
	if w.metal_view != unsafe { nil } {
		sdl3.metal_destroy_view(w.metal_view)
	}
	if w.gl_context != unsafe { nil } {
		sdl3.gl_destroy_context(w.gl_context)
	}
	sdl3.destroy_window(w.win)
	sdl3.quit()
}
