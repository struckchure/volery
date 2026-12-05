// 3d_gizmos: the 3D gizmo shapes (after Bevy's gizmos/3d_gizmos and
// gizmos/axes) through a perspective camera with depth, HDR off and MSAA 4:
// cuboid, sphere, AABB, circle, arrow, a 3D grid and coordinate axes.
// Bounded run: it checks that every shape's colour appears, and that the
// axes draw red, green and blue.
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
import volery.pkg.transform
import volery.pkg.window

const capture = 'build/3d_gizmos.png'

struct Probe {
	name string
	rgb  [3]u8
}

// The axes use the gizmo axis colours; every other shape avoids them.
const probes = [
	Probe{'cuboid', [u8(255), 255, 0]!},
	Probe{'sphere', [u8(255), 0, 255]!},
	Probe{'aabb', [u8(0), 255, 255]!},
	Probe{'circle', [u8(255), 128, 0]!},
	Probe{'arrow', [u8(255), 255, 255]!},
	Probe{'grid', [u8(128), 0, 255]!},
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
	s.g.cuboid(math.Vec3{-2.5, 0.5, 0}, shape.Cuboid{}, tint(0))
	s.g.sphere(math.Vec3{-0.8, 0.6, 0}, shape.Sphere{ radius: 0.6 }, tint(1), gizmos.CurveOptions{})
	s.g.aabb(shape.Aabb3d{
		min: math.Vec3A{0.6, 0, -0.5, 0}
		max: math.Vec3A{1.6, 1.2, 0.5, 0}
	}, tint(2))
	s.g.circle(math.Vec3{2.8, 0.7, 0}, 0.6, tint(3), gizmos.CurveOptions{})
	s.g.arrow(math.Vec3{-2, 2, 0}, math.Vec3{2, 2.4, 0}, 0.3, tint(4))
	s.g.grid_3d(math.Vec3{0, 0, 0}, math.UVec3{8, 0, 4}, math.Vec3{1, 1, 1}, tint(5),
		gizmos.GridOptions{}.all_outer_edges())
	s.g.axes(math.Vec3{0, 0, 2.2}, 1.2)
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
			title:        '3d_gizmos'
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
	cam := w.spawn(camera.Camera3d{})
	w.insert(cam, transform.from_xyz(0, 4, 8).looking_at(math.Vec3{0, 0.5, 0}, math.vec3_y)) or {
		panic(err)
	}
	w.insert(cam, camera.Camera{ clear_color: camera.clear_custom(color.srgb(0.1, 0.1, 0.1)) }) or {
		panic(err)
	}
	w.insert(cam, render.Tonemapping.none) or { panic(err) }
	w.insert(cam, render.DebandDither.disabled) or { panic(err) }
	mut configs := w.resource_mut[gizmos.GizmoConfigStore]()
	configs.get_mut().set(gizmos.default_group, gizmos.GizmoConfig{ line_width: 4 })
	a.add_systems(app.update, ecs.system(Draw{}))
	if a.run().is_error() {
		eprintln('3d_gizmos exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('3d_gizmos: ${err}')
		exit(1)
	}
	println('3D_GIZMOS_PASS: ${probes.len} shapes and axes')
}

fn count(img &image.Image, rgb [3]u8) int {
	mut n := 0
	for y in 0 .. img.height {
		for x in 0 .. img.width {
			px := img.pixel_rgba8(u32(x), u32(y))
			mut d := 0
			for c in 0 .. 3 {
				d += stdmath.abs(int(px[c]) - int(rgb[c]))
			}
			if d < 60 {
				n++
			}
		}
	}
	return n
}

fn check() ! {
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	min := int(40 * f32(img.width) / 640)
	for p in probes {
		n := count(&img, p.rgb)
		if n < min {
			return error('${p.name} drew ${n} pixels')
		}
	}
	for i, name in ['x', 'y', 'z'] {
		mut rgb := [u8(0), 0, 0]!
		rgb[i] = 255
		n := count(&img, rgb)
		if n < min / 2 {
			return error('the ${name} axis drew ${n} pixels of ${rgb}')
		}
	}
}
