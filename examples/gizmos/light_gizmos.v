// light_gizmos: gizmos outlining lights' shapes and ranges, on an HDR 4x MSAA
// target with high render-layer bits; no PBR plugin.
module main

import math as stdmath
import os
import volery
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.gizmos
import volery.pkg.gizmos_render
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.light_gizmos
import volery.pkg.math
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.transform
import volery.pkg.window

struct CaptureLights {
mut:
	frame    int
	commands ecs.Commands
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s CaptureLights) run() ! {
	s.frame++
	if s.frame == 8 {
		s.commands.spawn(render.Screenshot{ path: output_path() })
	}
	if s.frame == 12 {
		s.exit.write(app.AppExit.success())
	}
}

fn output_path() string {
	return if os.args.len > 1 { os.args[1] } else { 'build/light-gizmos.png' }
}

fn main() {
	run_demo() or { panic(err) }
}

fn run_demo() ! {
	os.mkdir_all(os.dir(output_path()))!
	os.rm(output_path()) or {} // A missing screenshot must not pass on stale output.
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
	a.add_plugins(window.WindowPlugin{
		primary_window: window.Window{
			title:        'Standalone light gizmos HDR/MSAA4'
			resolution:   window.WindowResolution.new(384, 256)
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
	// Renderer first deliberately checks explicit drawing/capture ordering.
	a.add_plugins(gizmos_render.GizmoRenderPlugin{})
	a.add_plugins(light_gizmos.LightGizmoPlugin{})
	a.add_plugins(sdl.SdlPlugin{})
	mut w := a.world_mut()
	cam := w.spawn(camera.Camera3d{})
	w.insert(cam, transform.from_xyz(0, 0, 8))!
	w.insert(cam, camera.RenderLayers.layer(130))!
	w.insert(cam, camera.Projection.from_orthographic(camera.OrthographicProjection{
		near:         0.1
		far:          20
		scaling_mode: camera.ScalingMode{ kind: .fixed_vertical, a: 5 }
	}))!
	w.insert(cam, camera.Camera{ clear_color: camera.clear_custom(color.linear_rgb(0, 0, 0)) })!
	w.insert(cam, render.Hdr{})!
	w.insert(cam, render.Msaa.sample4)!
	w.insert(cam, render.Tonemapping.none)!
	w.insert(cam, render.DebandDither.disabled)!
	mut configs := w.resource_mut[gizmos.GizmoConfigStore]()
	configs.get_mut().set('light', gizmos.GizmoConfig{ line_width: 4 })
	configs.get_mut().set('disabled', gizmos.GizmoConfig{ enabled: false })
	directional := w.spawn(light_gizmos.LightGizmo{})
	w.insert(directional, light.DirectionalLight{ color: color.srgb(1, 0, 0) })!
	w.insert(directional, transform.Transform{
		translation: math.Vec3{-1.5, 0.7, 0}
		rotation:    math.quat_from_rotation_y(f32(stdmath.pi / 2))
		scale:       math.Vec3{2, 3, 4}
	})!
	w.insert(directional, camera.RenderLayers.layer(130))!
	point := w.spawn(light_gizmos.LightGizmo{})
	w.insert(point, light.PointLight{ color: color.srgb(0, 1, 0), range: 0.65, radius: 0.2 })!
	w.insert(point, transform.from_xyz(0, 0.7, 0))!
	w.insert(point, camera.RenderLayers.layer(130))!
	spot := w.spawn(light_gizmos.LightGizmo{})
	w.insert(spot, light.SpotLight{
		color:       color.srgb(0, 0, 1)
		range:       1.2
		radius:      0.1
		inner_angle: 0.2
		outer_angle: 0.5
	})!
	w.insert(spot, transform.Transform{
		translation: math.Vec3{2, 1.2, 0}
		rotation:    math.quat_from_rotation_x(f32(-stdmath.pi / 2))
	})!
	w.insert(spot, camera.RenderLayers.from_layers([4, 130, 260]))!
	for i in 0 .. 5 {
		e := w.spawn(light.PointLight{ color: color.srgb(1, 1, 0), range: 0.25 })
		w.insert(e, transform.from_xyz(f32(i) - 2, -1.6, 0))!
		w.insert(e, camera.RenderLayers.layer(130))!
		match i {
			0 {
				w.insert(e, light_gizmos.LightGizmo{})!
				w.insert(e, camera.Visibility.hidden)!
			}
			1 { w.insert(e, light_gizmos.LightGizmo{ enabled: false })! }
			2 { w.insert(e, light_gizmos.LightGizmo{ config_group: 'disabled' })! }
			3 {
				w.insert(e, light_gizmos.LightGizmo{})!
				w.insert(e, camera.RenderLayers.layer(2))!
			}
			else {} // unmarked light must not draw
		}
	}
	a.add_systems(app.update, ecs.system(CaptureLights{}))
	a.run()
	bytes := os.read_bytes(output_path())!
	img := image.decode(bytes, .png, false)!
	mut counts := [0, 0, 0]
	mut leaked := 0
	for y in 0 .. int(img.height) {
		for x in 0 .. int(img.width) {
			offset := (y * int(img.width) + x) * 4
			p := img.data[offset..offset + 4]
			if y < int(img.height) / 2 {
				for channel in 0 .. 3 {
					if p[channel] > 150 && p[(channel + 1) % 3] < 80 && p[(channel + 2) % 3] < 80 {
						counts[channel]++
					}
				}
			} else if y > int(img.height) * 7 / 10 && p[0] > 150 && p[1] > 150 && p[2] < 80 {
				leaked++
			}
		}
	}
	assert counts.all(it >= 40), 'missing directional/point/spot geometry: ${counts}'
	assert leaked == 0, 'visibility/style/layer/opt-in leaked: ${leaked}'
	println('LIGHT_GIZMOS_PASS: HDR/MSAA4 RGB ${counts}, forbidden ${leaked}')
}
