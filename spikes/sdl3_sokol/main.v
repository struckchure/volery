// SDL3 + sokol_gfx spike (T13, T14). The window side (window_side.v, future
// `volery.sdl`) owns SDL3; the render side (render_side.v, future
// `volery.render`) owns sokol. They meet only at `SurfaceHandles` (spec §3.8).
//
//   v run tools/shaders.vsh                               # once: shaders/gen/
//   v run spikes/sdl3_sokol -- --frames 120               # Metal on macOS
//   v run spikes/sdl3_sokol -- --frames 120 --resize-test # resizes twice, checks sizes
//
// Without --frames it runs until the window is closed.
module main

import os

// SurfaceHandles is everything the render side gets from the window side:
// plain native handles, no SDL types.
pub type SurfaceHandles = MetalSurface | D3d11Surface | GlSurface

// MetalSurface carries the window's CAMetalLayer (SDL_Metal_GetLayer).
pub struct MetalSurface {
	layer voidptr
}

// D3d11Surface carries the window's HWND (T13c).
pub struct D3d11Surface {
	hwnd voidptr
}

// GlSurface presents through the window side's GL context (T13b).
pub struct GlSurface {
	swap fn () @[required]
}

struct Options {
	frames      int // 0: until closed
	resize_test bool
}

fn parse_options() Options {
	mut o := Options{}
	args := os.args[1..].filter(it != '--')
	for i := 0; i < args.len; i++ {
		match args[i] {
			'--frames' {
				i++
				o = Options{
					...o
					frames: args[i].int()
				}
			}
			'--resize-test' {
				o = Options{
					...o
					resize_test: true
				}
			}
			else {
				eprintln('unknown option ${args[i]}')
				exit(2)
			}
		}
	}
	return o
}

fn main() {
	opts := parse_options()
	mut win := WindowSide.open('volery sdl3 + sokol', 640, 480) or {
		eprintln('window: ${err}')
		exit(1)
	}
	w, h := win.pixel_size()
	mut r := Renderer.new(win.surface(), w, h)
	// Window sizes for --resize-test, applied at frames 20 and 40.
	resizes := {
		20: [800, 500]
		40: [400, 300]
	}
	mut sizes_seen := []string{}
	mut frame := 0
	for opts.frames == 0 || frame < opts.frames {
		ev := win.poll()
		if ev.quit {
			break
		}
		if ev.resized {
			r.resize(ev.width, ev.height)
			sizes_seen << '${ev.width}x${ev.height}'
		}
		r.frame()
		frame++
		if opts.resize_test {
			if s := resizes[frame] {
				win.set_size(s[0], s[1])
			}
		}
	}
	r.shutdown()
	win.close()
	println('frames: ${frame}; backend: ${r.backend}; final size: ${r.width}x${r.height}')
	if opts.resize_test {
		println('resizes seen: ${sizes_seen}')
		if sizes_seen.len < 2 {
			eprintln('resize test: expected two size changes')
			exit(1)
		}
	}
}
