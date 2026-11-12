// SDL3 + sokol_gfx spike (T13, T14). The window side (window_side.v, future
// `volery.pkg.sdl`) owns SDL3; the render side (render_side.v, future
// `volery.pkg.render`) owns sokol. They meet only at `SurfaceHandles` (spec §3.8).
//
//   v run tools/shaders.vsh                               # once: shaders/gen/
//   v run spikes/sdl3_sokol -- --frames 120               # Metal on macOS
//   v run spikes/sdl3_sokol -- --frames 120 --resize-test # resizes twice, checks sizes
//   v run spikes/sdl3_sokol -- --frames 3 --readback out.png
//       draws a four-quadrant pattern offscreen, blits it, reads it back
//       and checks the quadrant centres; --break-pattern must make it fail
//
// Without --frames it runs until the window is closed.
module main

import os
import stbi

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
	frames        int // 0: until closed
	resize_test   bool
	readback      string // PNG path; empty: no readback
	break_pattern bool   // draw a wrong colour, so the check must fail
}

// The readback pattern: RGBA8 colours of the top-left, top-right,
// bottom-left and bottom-right quadrants.
const pattern = [[u8(255), 0, 0, 255], [u8(0), 255, 0, 255], [u8(0), 0, 255, 255],
	[u8(255), 255, 255, 255]]
const pattern_size = 64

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
			'--readback' {
				i++
				o = Options{
					...o
					readback: args[i]
				}
			}
			'--break-pattern' {
				o = Options{
					...o
					break_pattern: true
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
	mut drawn := [][]u8{}
	if opts.readback != '' {
		drawn = pattern.clone()
		if opts.break_pattern {
			drawn[3] = [u8(255), 255, 0, 255] // yellow instead of white
		}
	}
	mut r := Renderer.new(win.surface(), w, h, drawn, pattern_size)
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
	mut failed := false
	if opts.readback != '' {
		failed = !check_readback(r.read_back() or {
			eprintln('readback: ${err}')
			exit(1)
		}, opts.readback)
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
	if failed {
		exit(1)
	}
}

// check_readback writes the PNG and compares each quadrant's centre pixel
// with `pattern` exactly.
fn check_readback(pixels []u8, path string) bool {
	n := pattern_size
	stbi.stbi_write_png(path, n, n, 4, pixels.data, n * 4) or {
		eprintln('readback: ${err}')
		return false
	}
	centres := [[n / 4, n / 4], [3 * n / 4, n / 4], [n / 4, 3 * n / 4], [3 * n / 4, 3 * n / 4]]
	names := ['top-left', 'top-right', 'bottom-left', 'bottom-right']
	mut ok := true
	for i, c in centres {
		at := (c[1] * n + c[0]) * 4
		got := pixels[at..at + 4]
		if got != pattern[i] {
			eprintln('readback: ${names[i]} centre (${c[0]}, ${c[1]}) is ${got}, want ${pattern[i]}')
			ok = false
		}
	}
	println('readback: ${if ok { 'ok' } else { 'MISMATCH' }}, wrote ${path} (${n}x${n})')
	return ok
}
