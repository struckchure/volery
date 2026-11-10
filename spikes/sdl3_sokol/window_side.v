// Window side: the only file that talks to SDL3.
module main

import volery.sys.sdl3

struct WindowSide {
mut:
	win        &sdl3.Window = unsafe { nil }
	metal_view voidptr
}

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
	flags := sdl3.window_resizable | sdl3.window_high_pixel_density | sdl3.window_metal
	win := sdl3.create_window(title, w, h, flags)
	if win == unsafe { nil } {
		return error(sdl3.get_error())
	}
	view := sdl3.metal_create_view(win)
	if view == unsafe { nil } {
		return error(sdl3.get_error())
	}
	return WindowSide{
		win:        win
		metal_view: view
	}
}

fn (w &WindowSide) surface() SurfaceHandles {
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
	sdl3.destroy_window(w.win)
	sdl3.quit()
}
