// 3d testbed: two white-furnace tests in HDR, a solid cube and a four-mip
// cube-array environment; a lit object should vanish into the background.
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.environment
import volery.pkg.environment_render
import volery.pkg.dev_tools.furnace
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

const capture_path = 'build/two-furnaces.png'

fn main() {
	run_testbed() or {
		eprintln(err)
		exit(1)
	}
}

fn run_testbed() ! {
	os.mkdir_all('build')!
	os.rm(capture_path) or {}
	mut a := app.App.new()
	// DefaultPlugins is intentionally the headless foundation, not a renderer.
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'Canonical HDR furnaces: solid / mip-chain'
				resolution:   window.WindowResolution.new(704, 192)
				present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
					.immediate
				} else {
					.auto_vsync
				}
			}
		})
		.add_plugins(input.InputPlugin{})
		.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	mut w := a.world_mut()
	w.insert_resource(light.GlobalAmbientLight{ brightness: 0 })
	mut maps := asset.Assets[environment.EnvironmentMap]{ store: w.resource[asset.Assets[environment.EnvironmentMap]]().store }
	mut meshes := asset.Assets[mesh.Mesh]{ store: w.resource[asset.Assets[mesh.Mesh]]().store }
	mut materials := asset.Assets[pbr.StandardMaterial]{ store: w.resource[asset.Assets[pbr.StandardMaterial]]().store }
	sphere := meshes.add(mesh.sphere(shape.Sphere{ radius: 0.4 }, sectors: 32, stacks: 18))
	for row in 0 .. 5 {
		for column in 0 .. 11 {
			e := w.spawn(mesh.Mesh3d{ handle: sphere })
			w.insert(e, transform.from_xyz(f32(column) - 5, 2 - f32(row), 0))!
			w.insert(e, pbr.MeshMaterial3d[pbr.StandardMaterial]{
				handle: materials.add(pbr.StandardMaterial{
					base_color:           color.linear_rgb(1, 1, 1)
					metallic:             f32(column) / 10
					perceptual_roughness: f32(row) / 4
				})
			})!
		}
	}
	// A clear-only / skybox-only frame must not satisfy the numerical check.
	e := w.spawn(mesh.Mesh3d{ handle: meshes.add(mesh.sphere(shape.Sphere{ radius: 0.18 })) })
	w.insert(e, transform.from_xyz(0, -2.75, 0))!
	w.insert(e, pbr.MeshMaterial3d[pbr.StandardMaterial]{
		handle: materials.add(pbr.StandardMaterial{
			base_color: color.linear_rgb(0, 0, 0)
			unlit:      true
		})
	})!
	for scene in 0 .. 2 {
		environment_map := maps.add(furnace.environment_map(scene == 1))
		cam := w.spawn(camera.Camera3d{})
		w.insert(cam, camera.Camera{
			order:    scene
			viewport: camera.Viewport{
				physical_position: math.UVec2{u32(scene * 352), 0}
				physical_size:     math.UVec2{352, 192}
			}
		})!
		w.insert(cam, transform.from_xyz(0, 0, 100))!
		w.insert(cam, camera.Projection.from_orthographic(camera.OrthographicProjection{
			near:         0.1
			far:          200
			scaling_mode: camera.ScalingMode{ kind: .fixed_vertical, a: 6 }
		}))!
		w.insert(cam, camera.Exposure{})!
		w.insert(cam, render.Hdr{})!
		w.insert(cam, render.Tonemapping.none)!
		w.insert(cam, render.DebandDither.disabled)!
		w.insert(cam, render.Msaa.off)!
		w.insert(cam, environment.EnvironmentMapLight{ environment_map: environment_map })!
		w.insert(cam, environment.Skybox{ image: environment_map })!
	}
	a.add_systems(app.update, ecs.system(ResizeViews{}), ecs.system(CaptureFurnaces{}))
	if a.run().is_error() { return error('furnaces: application exited with error') }
	bytes := os.read_bytes(capture_path) or { return error('furnaces: no fresh native screenshot: ${err}') }
	captured := image.decode(bytes, .png, false)!
	if os.args.len > 1 { os.write_bytes(os.args[1], bytes)! }
	verify_capture(&captured)!
	println('TWO_FURNACES_PASS: 110 material patches, two skies, two black raster sentinels')
}

struct ResizeViews {
mut:
	world ecs.WorldAccess
}

fn (mut s ResizeViews) run() ! {
	mut w := s.world.get_mut()
	win_id := w.register_component[window.PrimaryWindow]()
	cam_id := w.register_component[camera.Camera]()
	for entity in w.entities_with_id(win_id) {
		win := w.get[window.Window](entity) or { continue }
		for cam_entity in w.entities_with_id(cam_id) {
			mut cam := *(w.get[camera.Camera](cam_entity) or { continue })
			cam.viewport = camera.Viewport{
				physical_position: math.UVec2{u32(cam.order) * win.physical_width() / 2, 0}
				physical_size:     math.UVec2{win.physical_width() / 2, win.physical_height()}
			}
			w.insert(cam_entity, cam)!
		}
	}
}

struct CaptureFurnaces {
mut:
	commands ecs.Commands
	frame    ecs.Res[app.FrameCount]
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s CaptureFurnaces) run() ! {
	if s.frame.get().count == 8 {
		ctx := render.context()
		assert ctx.views.len == 2, 'two canonical extracted views required'
		for view in ctx.views {
			assert view.format.hdr && view.tonemapping == .none && !view.deband
			assert view.exposure == camera.Exposure{}.exposure()
			state := pbr.mesh_material_state()
			phase := render.render_phases().binned_phase(state.opaque_id)
				.get(render.ViewKey(view.entity.to_bits())) or { panic('furnace opaque phase absent') }
			assert phase.entity_count() == 56, '55 spheres plus raster sentinel required'
		}
		s.commands.spawn(render.Screenshot{ path: capture_path })
	}
	if s.frame.get().count >= 14 { s.exit.write(app.AppExit.success()) }
}

fn verify_capture(captured &image.Image) ! {
	if captured.width < 704 || captured.height < 192 || captured.width * 6 != captured.height * 22 {
		return error('furnaces: expected 22:6 backing-pixel capture, got ${captured.width}x${captured.height}')
	}
	unit := captured.height / 6
	half := captured.width / 2
	exposure := camera.Exposure{}
	mut failures := []string{}
	for scene in 0 .. 2 {
		name := if scene == 0 { 'solid' } else { 'authored-mips' }
		pixel := captured.pixel_rgba8(u32(scene) * half + half / 2, unit * 23 / 4)
		if pixel[0] > 2 || pixel[1] > 2 || pixel[2] > 2 || pixel[3] != 255 {
			failures << '${name}: black raster sentinel missing: ${pixel}'
		}
		furnace.accept(furnace.mean_radiance(captured, u32(scene) * half, 0, 4, exposure)!, exposure) or {
			failures << '${name} sky: ${err}'
		}
		for row in 0 .. 5 {
			for column in 0 .. 11 {
				mean := furnace.mean_radiance(captured, u32(scene) * half + u32(column) * unit + unit * 3 / 8,
					u32(row) * unit + unit * 7 / 8, unit / 4, exposure)!
				furnace.accept(mean, exposure) or {
					failures << '${name} metal=${f32(column) / 10} rough=${f32(row) / 4}: ${err}'
				}
			}
		}
	}
	if failures.len > 0 { return error(failures.join('\n')) }
}
