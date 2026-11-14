// Phase 6 T2: canonical primitive gallery, three real 2D alpha phases, and
// numerical silhouette/color checks. Bounded normal SDL, not ScriptedInput.
// VOLERY_PROBE_NO_VSYNC=1 explicitly opts into immediate presentation.
import os
import volery
import volery.app
import volery.asset
import volery.camera
import volery.color
import volery.dev_tools.ci_testing
import volery.dev_tools.mesh2d_probe
import volery.ecs
import volery.image
import volery.input
import volery.math
import volery.mesh
import volery.render
import volery.sdl
import volery.shape
import volery.sprite_render
import volery.transform
import volery.window

const capture_path = 'build/mesh2d-probe/2d_shapes.png'

fn main() {
	run_probe() or {
		eprintln(err)
		exit(1)
	}
}

fn run_probe() ! {
	mesh2d_probe.fresh_path(capture_path)!
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'Mesh2d primitive and alpha-phase gallery'
				resolution:   window.WindowResolution.new(640, 360)
				present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
					.immediate
				} else {
					.auto_vsync
				}
			}
		})
		.add_plugins(input.InputPlugin{})
	// Keep generic plugin chains short on the pinned compiler.
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(sprite_render.ColorMaterialPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
		.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Capture{}))
	status := a.run()
	if status.is_error() {
		return error('native Mesh2d gallery exited with an application error')
	}
	capture := mesh2d_probe.read_capture(capture_path)!
	mesh2d_probe.check_gallery(&capture)!
	println('MESH2D_SHAPES_PASS: rectangle/circle/ellipse, opaque/mask/blend, numeric RGB and silhouettes')
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	images    ecs.ResMut[asset.Assets[image.Image]]
	materials ecs.ResMut[asset.Assets[sprite_render.ColorMaterial]]
}

fn (mut s Setup) run() ! {
	geometry := [
		s.meshes.get_mut().add(mesh.rectangle(shape.Rectangle{ half_size: math.Vec2{0.7, 0.4} })),
		s.meshes.get_mut().add(mesh.circle(shape.Circle{ radius: 0.4 }, resolution: 64)),
		s.meshes.get_mut().add(mesh.ellipse(shape.Ellipse{ half_size: math.Vec2{0.7, 0.4} },
			resolution: 64
		)),
	]
	mask_image := s.images.get_mut().add(image.Image{
		width:  2
		height: 1
		format: .rgba8_unorm
		// The left half is transparent white, the right half opaque white.
		data:   [u8(255), 255, 255, 0, 255, 255, 255, 255]
	})
	t := mesh2d_probe.gallery_tint
	// Opaque must force output alpha to one despite its authored 0.25 tint.
	opaque := s.materials.get_mut().add(sprite_render.ColorMaterial{
		color:      color.linear_rgba(t[0], t[1], t[2], 0.25)
		alpha_mode: .opaque
	})
	masked := s.materials.get_mut().add(sprite_render.ColorMaterial{
		color:        color.linear_rgb(t[0], t[1], t[2])
		texture:      mask_image
		alpha_mode:   .mask
		alpha_cutoff: 0.5
	})
	blended := s.materials.get_mut().add(sprite_render.ColorMaterial{
		color:      color.linear_rgba(t[0], t[1], t[2], 0.25)
		alpha_mode: .blend
	})
	rows := [opaque, masked, blended]
	for row, mat in rows {
		for column, geometry_handle in geometry {
			center := mesh2d_probe.gallery_center(column, row)
			s.commands.spawn(mesh.Mesh2d{geometry_handle})
				.insert(sprite_render.MeshMaterial2d{mat})
				.insert(transform.Transform{ translation: math.Vec3{center.x, center.y, 0} })
		}
	}
	cam := s.commands.spawn(camera.Camera2d{})
	cam.insert(camera.Projection.from_orthographic(camera.OrthographicProjection{
		near:         -1000
		scaling_mode: camera.ScalingMode{ kind: .fixed, a: 8, b: 4.5 }
	}))
	cam.insert(camera.Camera{ clear_color: camera.clear_custom(color.linear_rgb(0, 0, 0)) })
	cam.insert(render.Tonemapping.none)
	cam.insert(render.DebandDither.disabled)
	cam.insert(render.Msaa.off)
}

struct Capture {
mut:
	commands ecs.Commands
	frames   ecs.Res[app.FrameCount]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	frame := s.frames.get().count
	if frame == 10 {
		mesh2d_probe.assert_phases(3, 3, 3)
		s.commands.spawn(render.Screenshot{ path: capture_path })
	}
	if frame >= 16 {
		s.exit.write(app.AppExit.success())
	}
}
