// Bounded native workflow probes. These helpers use the canonical renderer;
// they never open passes, submit frames or call a platform graphics API.
module render_workflow

import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.window
import volery.pkg.transform

const capture_dir = 'build/render-workflow'

fn capture_path(workflow string, stage string) string {
	return os.join_path(capture_dir, '${workflow}-${stage}.png')
}

fn fresh_outputs(workflow string, stages []string) ! {
	if sdl.interactive() {
		return error('render workflow probes are bounded; unset VOLERY_INTERACTIVE')
	}
	os.mkdir_all(capture_dir)!
	for stage in stages {
		path := capture_path(workflow, stage)
		if os.exists(path) {
			os.rm(path)!
		}
	}
}

fn probe_window(title string) window.Window {
	return window.Window{
		title:        title
		resolution:   window.WindowResolution.new(320, 240)
		present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
			.immediate
		} else {
			.auto_vsync
		}
	}
}

fn base_app(title string) &app.App {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: none
			exit_condition: .dont_exit
		})
		.add_plugins(input.InputPlugin{})
		.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	mut world := a.world_mut()
	win := world.spawn(probe_window(title))
	world.insert(win, window.PrimaryWindow{}) or { panic(err) }
	return a
}

fn add_camera(mut world ecs.World, target camera.RenderTarget, layer int) !ecs.Entity {
	cam := world.spawn(camera.Camera3d{})
	world.insert(cam, transform.from_xyz(0, 0, 5))!
	world.insert(cam, target)!
	world.insert(cam, camera.RenderLayers.layer(layer))!
	world.insert(cam, camera.Projection.from_orthographic(camera.OrthographicProjection{
		scaling_mode: camera.ScalingMode{ kind: .fixed, a: 4, b: 3 }
	}))!
	world.insert(cam, camera.Camera{
		clear_color: camera.clear_custom(color.linear_rgb(0, 0, 0))
		order:       if target.kind == .image { -1 } else { 0 }
	})!
	world.insert(cam, render.Tonemapping.none)!
	world.insert(cam, render.DebandDither.disabled)!
	world.insert(cam, render.Msaa.off)!
	return cam
}

fn add_quad(mut world ecs.World, handle asset.Handle[mesh.Mesh], material asset.Handle[pbr.StandardMaterial], layer int, y f32) !ecs.Entity {
	entity := world.spawn(mesh.Mesh3d{ handle: handle })
	world.insert(entity, pbr.MeshMaterial3d[pbr.StandardMaterial]{ handle: material })!
	world.insert(entity, camera.RenderLayers.layer(layer))!
	world.insert(entity, transform.from_xyz(0, y, 0))!
	return entity
}

fn assert_native() {
	ctx := render.context()
	assert ctx.device.ready && ctx.device.surface != none
	assert ctx.device.backend != .dummy, 'requires a native Metal/GL/D3D11 build, not dummy'
	assert ctx.windows.len == 1
}

fn assert_live_material(material asset.Handle[pbr.StandardMaterial], image_key string) {
	prepared := render.render_assets[pbr.MaterialAsset[pbr.StandardMaterial]]().get(material.id) or {
		panic('canonical StandardMaterial was not prepared')
	}
	assert prepared.prepared.image_bindings.any(it.image_key == image_key), 'probe must use canonical MaterialImageBinding live asset keys'
}

fn check_patch(captured &image.Image, x_fraction f32, y_fraction f32, linear math.Vec3) {
	expected := color.linear_rgb(linear.x, linear.y, linear.z).to_srgba()
	rgb := [int(expected.red * 255 + 0.5), int(expected.green * 255 + 0.5),
		int(expected.blue * 255 + 0.5)]
	x := int(f32(captured.width) * x_fraction)
	y := int(f32(captured.height) * y_fraction)
	for dy in -2 .. 3 {
		for dx in -2 .. 3 {
			pixel := captured.pixel_rgba8(u32(x + dx), u32(y + dy))
			for channel in 0 .. 3 {
				delta := int(pixel[channel]) - rgb[channel]
				assert delta >= -4 && delta <= 4, 'linear/output-transfer or orientation mismatch at ${x + dx},${y + dy}: got ${pixel}, expected ${rgb}'
			}
			assert pixel[3] == 255
		}
	}
}

fn read_capture(workflow string, stage string) !image.Image {
	path := capture_path(workflow, stage)
	bytes := os.read_bytes(path) or { return error('missing fresh native capture ${path}: ${err}') }
	captured := image.decode(bytes, .png, false)!
	assert captured.width >= 320 && captured.height >= 240
	assert captured.width * 3 == captured.height * 4
	return captured
}
