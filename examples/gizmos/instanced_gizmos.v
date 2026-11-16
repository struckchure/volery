// instanced_gizmos: lines and shapes drawn as gizmos, with no material plugin.
// VOLERY_GIZMOS_3D=1 uses a 3D camera; VOLERY_PROBE_HDR=1 and
// VOLERY_PROBE_MSAA=4 change the target.
module main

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
import volery.pkg.transform
import volery.pkg.window

struct DrawLines {
mut:
	lines    gizmos.Gizmos
	commands ecs.Commands
	exit     ecs.MessageWriter[app.AppExit]
	frame    int
}

fn (mut s DrawLines) run() ! {
	for i, name in ['none', 'bevel', 'miter', 'round'] {
		y := f32(72 - 48 * i)
		mut lines := s.lines.with_group(name)
		lines.linestrip([math.Vec3{-80, y, 0}, math.Vec3{0, y, 0}, math.Vec3{0, y + 24, 0}], color.srgb(1, 0, 0), false)
		lines.line(math.Vec3{40, y, 0}, math.Vec3{96, y, 0}, color.srgb(0, 1, 0))
	}
	// Should never leak through a camera that uses layer zero.
	mut hidden := s.lines.with_group('other-layer')
	hidden.line(math.Vec3{-80, -112, 0}, math.Vec3{80, -112, 0}, color.srgb(0, 0, 1))
	s.frame++
	if s.frame == 8 {
		s.commands.spawn(render.Screenshot{ path: output_path() })
	}
	if s.frame == 12 {
		s.exit.write(app.AppExit.success())
	}
}

fn output_path() string {
	return if os.args.len > 1 { os.args[1] } else { 'build/instanced-gizmos.png' }
}

fn main() {
	os.mkdir_all(os.dir(output_path())) or { panic(err) }
	os.rm(output_path()) or {} // A missing screenshot must not pass on stale output.
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
	a.add_plugins(window.WindowPlugin{
		primary_window: window.Window{
			title:        'Instanced gizmos, all joints'
			resolution:   window.WindowResolution.new(256, 256)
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
	cam := if os.getenv('VOLERY_GIZMOS_3D') == '1' {
		w.spawn(camera.Camera3d{})
	} else {
		w.spawn(camera.Camera2d{})
	}
	w.insert(cam, transform.from_xyz(0, 0, 4)) or { panic(err) }
	w.insert(cam, camera.Projection.from_orthographic(camera.OrthographicProjection{
		near:         0.1
		far:          20
		scaling_mode: camera.ScalingMode{ kind: .fixed_vertical, a: 256 }
	})) or { panic(err) }
	w.insert(cam, camera.Camera{ clear_color: camera.clear_custom(color.linear_rgb(0, 0, 0)) }) or { panic(err) }
	w.insert(cam, render.Tonemapping.none) or { panic(err) }
	w.insert(cam, render.DebandDither.disabled) or { panic(err) }
	w.insert(cam, if os.getenv('VOLERY_PROBE_MSAA') == '4' {
		render.Msaa.sample4
	} else {
		render.Msaa.off
	}) or { panic(err) }
	if os.getenv('VOLERY_PROBE_HDR') == '1' {
		w.insert(cam, render.Hdr{}) or { panic(err) }
	}
	mut configs := w.resource_mut[gizmos.GizmoConfigStore]()
	for i, style in [gizmos.GizmoLineJoints.none, .bevel, .miter, .round] {
		configs.get_mut().set(['none', 'bevel', 'miter', 'round'][i],
			gizmos.GizmoConfig{ line_width: 16, joints: style })
	}
	configs.get_mut().set('other-layer', gizmos.GizmoConfig{
		line_width:    16
		render_layers: camera.RenderLayers.layer(130)
	})
	a.add_systems(app.update, ecs.system(DrawLines{}))
	if a.run().is_error() {
		eprintln('instanced gizmo probe exited with an application error')
		exit(1)
	}
	bytes := os.read_bytes(output_path()) or { panic(err) }
	img := image.decode(bytes, .png, false) or { panic(err) }
	cx, cy := int(img.width) / 2, int(img.height) / 2
	for i in 0 .. 4 {
		y := cy - int(f32(72 - 48 * i) * f32(img.height) / 256)
		x := cx - int(f32(40) * f32(img.width) / 256)
		require_channel(&img, x, y, 0, true)
		require_channel(&img, x, y + 7, 0, true)
		require_channel(&img, x, y + 9, 0, false)
		require_channel(&img, cx + 2, y + 2, 0, i > 0)
		require_channel(&img, cx + 5, y + 5, 0, i >= 2)
		require_channel(&img, cx + 6, y + 6, 0, i == 2)
	}
	require_channel(&img, cx, cy + int(f32(112) * f32(img.height) / 256), 2, false)
	println('INSTANCED_GIZMOS_PASS: physical width, all joint styles, layer exclusion')
}

fn require_channel(img &image.Image, x int, y int, channel int, present bool) {
	offset := (y * int(img.width) + x) * 4
	colored := img.data[offset + channel] > 150 && img.data[offset + (channel + 1) % 3] < 100
	assert colored == present, 'pixel ${x},${y}: channel ${channel}, expected ${present}'
}
