// gltf_materials: loads assets/fixtures/materials/Materials.gltf, an
// original fixture with three materials (a normal map with no authored
// tangents, base-colour and metallic-roughness textures, an emissive blend),
// a node hierarchy and a KHR_lights_punctual sun, and renders it. Bounded
// run: it checks the loaded materials, the generated tangents, and the
// pixels: the normal map lights the half facing the sun, the checker
// texture shows both colours, and the emissive quad glows orange.
import os
import time
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.environment_render
import volery.pkg.gltf_scene
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.transform
import volery.pkg.window
import volery.pkg.world_serialization

const capture = 'build/gltf_materials.png'

const fixture = 'Materials.gltf'

fn main() {
	run() or {
		eprintln('gltf_materials: ${err}')
		exit(1)
	}
}

fn run() ! {
	dir := os.real_path(os.join_path(os.dir(@FILE), '..', '..', 'assets', 'fixtures', 'materials'))
	os.mkdir_all('build')!
	os.rm(capture) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'gltf_materials'
				resolution:   window.WindowResolution.new(480, 160)
				present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
					.immediate
				} else {
					.auto_vsync
				}
			}
		})
		.add_plugins(input.InputPlugin{})
		.add_plugins(asset.AssetPlugin{ file_path: dir })
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
		.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(gltf_scene.GltfScenePlugin{})
		.add_plugins(sdl.SdlPlugin{})
	server := a.world().resource[asset.AssetServer]()
	scene := server.load[world_serialization.WorldAsset]('${fixture}#Scene0')
	mut w := a.world_mut()
	w.insert_resource(light.GlobalAmbientLight{ brightness: 0 })
	root := w.spawn(world_serialization.WorldAssetRoot{scene})
	cam := w.spawn(camera.Camera3d{})
	w.insert(cam, transform.from_xyz(0, 0, 4))!
	w.insert(cam, camera.Projection.from_orthographic(camera.OrthographicProjection{
		near:         0.1
		far:          20
		scaling_mode: camera.ScalingMode{ kind: .fixed_vertical, a: 1.2 }
	}))!
	w.insert(cam, camera.Camera{ clear_color: camera.clear_custom(color.linear_rgb(0, 0, 0)) })!
	w.insert(cam, camera.Exposure{ ev100: 0 })!
	w.insert(cam, render.Tonemapping.none)!
	w.insert(cam, render.DebandDither.disabled)!
	w.insert(cam, render.Msaa.off)!
	a.add_systems(app.update, ecs.system(CaptureReady{
		root:     root
		deadline: time.now().unix_milli() + 15000
	}))
	if a.run().is_error() {
		return error('the app exited with an error')
	}
	if sdl.interactive() {
		return
	}
	check_assets(w, server)!
	check_pixels()!
	println('GLTF_MATERIALS_PASS: three materials, generated tangents, normal-mapped, textured and emissive pixels')
}

struct CaptureReady {
	root     ecs.Entity
	deadline i64
mut:
	world ecs.WorldAccess
	ready int
}

fn (mut s CaptureReady) run() ! {
	mut w := s.world.get_mut()
	if sdl.interactive() {
		return
	}
	if time.now().unix_milli() > s.deadline {
		eprintln('gltf_materials: timed out waiting for the scene')
		w.write_message(app.AppExit.error())
		return
	}
	if _ := w.get[world_serialization.WorldInstance](s.root) {
		s.ready++
		if s.ready == 6 {
			w.spawn(render.Screenshot{ path: capture })
		}
		if s.ready >= 10 {
			w.write_message(app.AppExit.success())
		}
	}
}

fn material(w &ecs.World, server &asset.AssetServer, i int) !&pbr.StandardMaterial {
	h := server.get_handle[pbr.StandardMaterial]('${fixture}#PbrMaterial${i}') or {
		return error('material ${i} has no handle')
	}
	return w.resource[asset.Assets[pbr.StandardMaterial]]().get_handle(h) or {
		error('material ${i} is not loaded')
	}
}

fn check_assets(w &ecs.World, server &asset.AssetServer) ! {
	normal_mapped := material(w, server, 0)!
	if normal_mapped.normal_map_texture == none {
		return error('NormalMapped lost its normal map')
	}
	textured := material(w, server, 1)!
	if textured.base_color_texture == none || textured.metallic_roughness_texture == none {
		return error('TexturedMetalRough lost a texture')
	}
	emissive := material(w, server, 2)!
	if emissive.alpha_mode != .blend {
		return error('EmissiveBlend is ${emissive.alpha_mode}, want blend')
	}
	h := server.get_handle[mesh.Mesh]('${fixture}#Mesh0/Primitive0') or {
		return error('mesh 0 has no handle')
	}
	m := w.resource[asset.Assets[mesh.Mesh]]().get_handle(h) or { return error('mesh 0 not loaded') }
	if !m.contains_attribute(mesh.attribute_tangent.id) {
		return error('the normal-mapped mesh got no generated tangents')
	}
}

fn luma(p [4]u8) int {
	return (int(p[0]) * 3 + int(p[1]) * 6 + int(p[2])) / 10
}

fn check_pixels() ! {
	img := image.decode(os.read_bytes(capture)!, .png, false)!
	// The view is 3.6 x 1.2 world units over 480 x 160 logical pixels.
	px := fn [img] (x f32, y f32) [4]u8 {
		return img.pixel_rgba8(u32((x / 3.6 + 0.5) * f32(img.width)), u32((0.5 - y / 1.2) * f32(img.height)))
	}
	// Normal map: the left half of the first quad faces the sun (+x, +z).
	towards := px(-1.2 - 0.25, 0)
	away := px(-1.2 + 0.25, 0)
	if luma(towards) < luma(away) + 40 {
		return error('normal map: the half facing the sun ${towards} is not brighter than the other ${away}')
	}
	// Checker: red and white cells (4 texels of 16 = 0.25 units).
	a := px(-0.375, 0.375)
	b := px(-0.125, 0.375)
	if !(int(a[0]) > int(a[1]) + 60 && luma(b) > luma(a) + 30) {
		return error('checker: cells ${a} and ${b}, want red and white')
	}
	glow := px(1.2, 0)
	if int(glow[0]) < int(glow[2]) + 60 || int(glow[1]) < int(glow[2]) + 20 {
		return error('emissive quad is ${glow}, want orange')
	}
}
