// 2d_gizmos: the 2D gizmo shapes (after Bevy's gizmos/2d_gizmos): line,
// ray, rectangle, rounded rectangle, circle, ellipse, arc, arrow, AABB,
// grid and a closed linestrip, each in its own colour and place. Bounded
// run: it checks that every shape drew inside its own box.
module main

import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.gizmos
import volery.pkg.gizmos_render
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.window

const capture = 'build/2d_gizmos.png'

// Probe is one shape's colour and the world box (x0, y0, x1, y1) it must
// draw in.
struct Probe {
	name string
	rgb  [3]u8
	box  [4]f32
}

const probes = [
	Probe{'line', [u8(255), 0, 0]!, [f32(-300), 120, -180, 220]!},
	Probe{'ray', [u8(0), 255, 0]!, [f32(-160), 120, -40, 220]!},
	Probe{'rect', [u8(0), 0, 255]!, [f32(-20), 120, 100, 220]!},
	Probe{'rounded rect', [u8(255), 255, 0]!, [f32(120), 120, 240, 220]!},
	Probe{'circle', [u8(255), 0, 255]!, [f32(-300), -10, -180, 90]!},
	Probe{'ellipse', [u8(0), 255, 255]!, [f32(-160), -10, -40, 90]!},
	Probe{'arc', [u8(255), 128, 0]!, [f32(-20), -10, 100, 90]!},
	Probe{'arrow', [u8(255), 255, 255]!, [f32(120), -10, 240, 90]!},
	Probe{'aabb', [u8(128), 0, 255]!, [f32(-300), -200, -180, -100]!},
	Probe{'grid', [u8(0), 128, 255]!, [f32(-160), -200, -40, -100]!},
	Probe{'linestrip', [u8(255), 0, 128]!, [f32(-20), -200, 100, -100]!},
]

fn tint(i int) color.Color {
	c := probes[i].rgb
	return color.srgb(f32(c[0]) / 255, f32(c[1]) / 255, f32(c[2]) / 255)
}

struct Draw {
mut:
	g        gizmos.Gizmos
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Draw) run() ! {
	s.g.line_2d(math.Vec2{-290, 130}, math.Vec2{-190, 210}, tint(0))
	s.g.ray_2d(math.Vec2{-150, 170}, math.Vec2{100, 0}, tint(1))
	s.g.rect_2d(math.Vec2{40, 170}, shape.Rectangle{ half_size: math.Vec2{45, 35} }, tint(2))
	s.g.rounded_rect_2d(math.Vec2{180, 170}, shape.Rectangle{ half_size: math.Vec2{45, 35} },
		12, tint(3), gizmos.CurveOptions{})
	s.g.circle_2d(math.Vec2{-240, 40}, 40, tint(4), gizmos.CurveOptions{})
	s.g.ellipse_2d(math.Vec2{-100, 40}, shape.Ellipse{ half_size: math.Vec2{50, 30} }, tint(5),
		gizmos.CurveOptions{})
	s.g.arc_2d(math.Vec2{40, 40}, 40, 0, f32(stdmath.pi), tint(6), gizmos.CurveOptions{})
	s.g.arrow_2d(math.Vec2{130, 0}, math.Vec2{230, 80}, 20, tint(7))
	s.g.aabb_2d(shape.Aabb2d{ min: math.Vec2{-290, -190}, max: math.Vec2{-190, -110} }, tint(8))
	s.g.grid_2d(math.Vec2{-100, -150}, math.UVec2{4, 3}, math.Vec2{25, 25}, tint(9))
	s.g.linestrip_2d([math.Vec2{-10, -190}, math.Vec2{40, -110}, math.Vec2{90, -190}], tint(10),
		true)
	if sdl.interactive() {
		return
	}
	n := s.frames.get().count
	if n == 8 {
		s.commands.spawn(render.Screenshot{ path: capture })
	}
	if n >= 12 {
		s.exit.write(app.AppExit.success())
	}
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
	a.add_plugins(window.WindowPlugin{
		primary_window: window.Window{
			title:        '2d_gizmos'
			resolution:   window.WindowResolution.new(640, 480)
			present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
				.immediate
			} else {
				.auto_vsync
			}
		}
	})
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(camera.CameraPlugin{})
	a.add_plugins(render.RenderPlugin{})
	a.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(gizmos_render.GizmoRenderPlugin{})
	a.add_plugins(sdl.SdlPlugin{})
	mut w := a.world_mut()
	cam := w.spawn(camera.Camera2d{})
	w.insert(cam, camera.Camera{ clear_color: camera.clear_custom(color.srgb(0.1, 0.1, 0.1)) }) or {
		panic(err)
	}
	w.insert(cam, render.Tonemapping.none) or { panic(err) }
	w.insert(cam, render.DebandDither.disabled) or { panic(err) }
	mut configs := w.resource_mut[gizmos.GizmoConfigStore]()
	configs.get_mut().set(gizmos.default_group, gizmos.GizmoConfig{ line_width: 4 })
	a.add_systems(app.update, ecs.system(Draw{}))
	if a.run().is_error() {
		eprintln('2d_gizmos exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('2d_gizmos: ${err}')
		exit(1)
	}
	println('2D_GIZMOS_PASS: ${probes.len} shapes')
}

// check counts each shape's colour inside its box (and nowhere else would
// be a stray draw, but neighbouring boxes are what the counts guard).
fn check() ! {
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	sx := f32(img.width) / 640
	sy := f32(img.height) / 480
	for p in probes {
		x0 := int((p.box[0] + 320) * sx)
		x1 := int((p.box[2] + 320) * sx)
		y0 := int((240 - p.box[3]) * sy)
		y1 := int((240 - p.box[1]) * sy)
		mut n := 0
		for y in y0 .. y1 {
			for x in x0 .. x1 {
				px := img.pixel_rgba8(u32(x), u32(y))
				mut d := 0
				for c in 0 .. 3 {
					d += stdmath.abs(int(px[c]) - int(p.rgb[c]))
				}
				if d < 60 {
					n++
				}
			}
		}
		if n < int(20 * sx) {
			return error('${p.name} drew ${n} pixels in its box')
		}
	}
}
