// load_gltf: loads a Khronos sample glTF as a world asset and spawns it.
// VOLERY_GLTF_FIXTURE=Triangle (default) or SimpleTexture.
import math as stdmath
import os
import time
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.environment_render
import volery.pkg.gltf_scene
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.transform
import volery.pkg.window
import volery.pkg.world_serialization

const capture_path = 'build/pending-gltf.png'

fn main() {
	run_gltf() or {
		eprintln(err)
		exit(1)
	}
}

fn run_gltf() ! {
	selection := os.getenv('VOLERY_GLTF_FIXTURE')
	fixture := if selection == '' { 'Triangle' } else { selection }
	if fixture !in ['Triangle', 'SimpleTexture'] {
		return error('VOLERY_GLTF_FIXTURE must be Triangle or SimpleTexture')
	}
	path := os.real_path(os.join_path(os.dir(@FILE), '..', '..', 'assets', 'fixtures',
		'khronos', fixture, '${fixture}.gltf'))
	if !os.is_file(path) { return error('local Khronos fixture missing: ${path}') }
	os.mkdir_all('build')!
	os.rm(capture_path) or {}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:        'Canonical pending WorldAsset: ${fixture}'
				resolution:   window.WindowResolution.new(192, 192)
				present_mode: if os.getenv('VOLERY_PROBE_NO_VSYNC') == '1' {
					.immediate
				} else {
					.auto_vsync
				}
			}
		})
		.add_plugins(input.InputPlugin{})
		.add_plugins(asset.AssetPlugin{ file_path: os.dir(path) })
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(gltf_scene.GltfScenePlugin{})
		.add_plugins(sdl.SdlPlugin{})
	server := a.world().resource[asset.AssetServer]()
	asset_path := os.base(path)
	// No retain(), parent component or preloading update: Scene0 must start pending.
	parent := server.load[gltf_scene.GltfSceneAsset](asset_path)
	scene := server.load[world_serialization.WorldAsset]('${asset_path}#Scene0')
	mut w := a.world_mut()
	w.insert_resource(light.GlobalAmbientLight{ brightness: 0 })
	root := w.spawn(world_serialization.WorldAssetRoot{scene})
	if w.resource[asset.Assets[world_serialization.WorldAsset]]().contains(scene.id) {
		return error('acceptance must begin with a pending Scene0 label')
	}
	cam := w.spawn(camera.Camera3d{})
	centre := if fixture == 'Triangle' { f32(0.25) } else { f32(0.5) }
	w.insert(cam, transform.from_xyz(centre, centre, 4))!
	w.insert(cam, camera.Camera{ clear_color: camera.clear_custom(color.linear_rgb(0, 0, 0)) })!
	w.insert(cam, camera.Projection.from_orthographic(camera.OrthographicProjection{
		near:         0.1
		far:          20
		scaling_mode: camera.ScalingMode{ kind: .fixed_vertical, a: 3 }
	}))!
	w.insert(cam, camera.Exposure{ ev100: 0 })!
	w.insert(cam, render.Hdr{})!
	w.insert(cam, render.Tonemapping.none)!
	w.insert(cam, render.DebandDither.disabled)!
	w.insert(cam, render.Msaa.off)!
	w.spawn(light.DirectionalLight{ illuminance: 1 })
	a.add_systems(app.update, ecs.system(CapturePending{
		root:     root
		deadline: time.now().unix_milli() + 15000
	}))
	if a.run().is_error() { return error('glTF: pending/native acceptance exited before capture') }
	bytes := os.read_bytes(capture_path) or { return error('glTF: fresh native screenshot missing: ${err}') }
	captured := image.decode(bytes, .png, false)!
	if os.args.len > 1 { os.write_bytes(os.args[1], bytes)! }
	instance := w.get[world_serialization.WorldInstance](root) or { return error('glTF: no WorldInstance') }
	if instance.entities.len != 1 { return error('glTF: expected one instantiated scene root') }
	instance_parent := w.parent(instance.entities[0]) or { return error('glTF: scene hierarchy missing') }
	if instance_parent != root { return error('glTF: scene root not parented to WorldAssetRoot') }
	if w.resource[asset.Assets[gltf_scene.GltfSceneAsset]]().contains(parent.id) {
		return error('glTF: unretained parent was not reclaimed')
	}
	scenes := w.resource[asset.Assets[world_serialization.WorldAsset]]()
	if !scenes.contains(scene.id) || scenes.reference_count(scene.id) != 1 {
		return error('glTF: Scene0 must survive with exactly its WorldAssetRoot owner')
	}
	mesh_handle := server.get_handle[mesh.Mesh]('${asset_path}#Mesh0/Primitive0') or {
		return error('glTF: reachable mesh label was reclaimed with parent')
	}
	material_label := if fixture == 'Triangle' { 'PbrDefaultMaterial' } else { 'PbrMaterial0' }
	material_handle := server.get_handle[pbr.StandardMaterial]('${asset_path}#${material_label}') or {
		return error('glTF: reachable material label was reclaimed with parent')
	}
	prepared := w.resource[asset.Assets[mesh.Mesh]]().get_handle(mesh_handle) or { return error('glTF: mesh reclaimed') }
	material := w.resource[asset.Assets[pbr.StandardMaterial]]().get_handle(material_handle) or { return error('glTF: material reclaimed') }
	if material.unlit || !prepared.contains_attribute(mesh.attribute_normal.id) {
		return error('glTF: expected a lit mesh with prepared normals, not an unlit fallback')
	}
	id := w.register_component[mesh.Mesh3d]()
	drawables := w.entities_with_id(id)
	if drawables.len != 1 { return error('glTF: expected one real drawable') }
	draw_mesh := w.get[mesh.Mesh3d](drawables[0]) or { return error('glTF: mesh component missing') }
	draw_material := w.get[pbr.MeshMaterial3d[pbr.StandardMaterial]](drawables[0]) or {
		return error('glTF: material component missing')
	}
	if draw_mesh.handle != mesh_handle || draw_material.handle != material_handle {
		return error('glTF: spawning did not preserve labelled dependency handles')
	}
	mut texture := image.Image{}
	if fixture == 'SimpleTexture' {
		handle := server.get_handle[image.Image]('${asset_path}#Texture0/sRGB') or { return error('glTF: texture label lost') }
		texture = *(w.resource[asset.Assets[image.Image]]().get_handle(handle) or { return error('glTF: texture reclaimed') })
		base_texture := material.base_color_texture or { return error('glTF: base texture missing') }
		if base_texture.handle != handle || material.metallic != 0 || material.perceptual_roughness != 1 {
			return error('SimpleTexture: authored material not preserved')
		}
	} else if material.metallic != 1 || material.perceptual_roughness != 1 {
		return error('Triangle: glTF implicit material defaults changed')
	}
	verify_capture(&captured, fixture, &texture)!
	w.despawn(root)
	println('PENDING_GLTF_PASS: ${fixture} real Scene0 hierarchy, parent reclamation, dependencies, silhouette and lit pixels')
}

struct CapturePending {
	root     ecs.Entity
	deadline i64
mut:
	world        ecs.WorldAccess
	ready_frames int
}

fn (mut s CapturePending) run() ! {
	mut w := s.world.get_mut()
	if time.now().unix_milli() > s.deadline {
		eprintln('glTF: timed out waiting for WorldInstance/native capture')
		w.write_message(app.AppExit.error())
		return
	}
	if _ := w.get[world_serialization.WorldInstance](s.root) {
		s.ready_frames++
		if s.ready_frames == 6 {
			ctx := render.context()
			assert ctx.views.len == 1
			state := pbr.mesh_material_state()
			phase := render.render_phases().binned_phase(state.opaque_id)
				.get(render.ViewKey(ctx.views[0].entity.to_bits())) or { panic('glTF opaque phase missing') }
			assert phase.entity_count() == 1, 'loaded lit material must enter canonical phase; unsupported textures are a blocker'
			w.spawn(render.Screenshot{ path: capture_path })
		}
		if s.ready_frames >= 10 { w.write_message(app.AppExit.success()) }
	}
}

fn verify_capture(captured &image.Image, fixture string, texture &image.Image) ! {
	if captured.width < 192 || captured.width != captured.height {
		return error('${fixture}: expected square native capture')
	}
	black := [u8(0), 0, 0, 255]!
	if captured.pixel_rgba8(captured.width / 24, captured.height / 24) != black {
		return error('${fixture}: background must stay opaque black')
	}
	mut covered := 0
	for y in 0 .. captured.height {
		for x in 0 .. captured.width {
			pixel := captured.pixel_rgba8(x, y)
			if pixel[3] != 255 { return error('${fixture}: unexpected output alpha') }
			if pixel != black { covered++ }
		}
	}
	// Official unit triangle area 1/2, quad area 1; ortho viewport area 9.
	want := if fixture == 'Triangle' { f64(1) / 18 } else { f64(1) / 9 }
	coverage := f64(covered) / f64(captured.width * captured.height)
	if stdmath.abs(coverage - want) > 0.003 {
		return error('${fixture}: silhouette coverage ${coverage}, expected ${want} +/- .003')
	}
	if fixture == 'Triangle' {
		verify_reference_pixel(captured.pixel_rgba8(captured.width / 2, captured.height / 2),
			math.Vec3{1, 1, 1}, 1, 'Triangle implicit metallic material')!
		if captured.pixel_rgba8(captured.width * 2 / 3, captured.height / 3) != black {
			return error('Triangle: pixel beyond indexed hypotenuse must be black')
		}
		return
	}
	if texture.width != 256 || texture.height != 256 || texture.format != .rgba8_unorm_srgb {
		return error('SimpleTexture: expected official 256x256 sRGB gradient')
	}
	for y in [u32(64), 192] {
		for x in [u32(64), 192] {
			if texture.pixel_rgba8(x, y) != [u8(x), u8(y), 0, 255]! {
				return error('SimpleTexture: official red-U/green-V texels changed')
			}
		}
	}
	for y in [captured.height * 5 / 12, captured.height * 7 / 12] {
		for x in [captured.width * 5 / 12, captured.width * 7 / 12] {
			u := 0.5 + ((f64(x) + 0.5) / f64(captured.width) - 0.5) * 3
			v := 0.5 + ((f64(y) + 0.5) / f64(captured.height) - 0.5) * 3
			base := math.Vec3{f32(srgb_decode((u * 256 - 0.5) / 255)), f32(srgb_decode((v * 256 - 0.5) / 255)), 0}
			verify_reference_pixel(captured.pixel_rgba8(x, y), base, 0, 'SimpleTexture gradient ${x},${y}')!
		}
	}
}

fn srgb_decode(value f64) f64 {
	return if value <= 0.04045 { value / 12.92 } else { stdmath.pow((value + 0.055) / 1.055, 2.4) }
}

fn verify_reference_pixel(pixel [4]u8, base math.Vec3, metallic f32, label string) ! {
	n := math.Vec3{0, 0, 1}
	expected := pbr.lighting_direct_brdf(n, n, n, base, metallic, 1, 0.5, math.Vec3{}, 0)
	for c, linear in [expected.x, expected.y, expected.z] {
		value := linear * camera.Exposure{ ev100: 0 }.exposure()
		srgb := if value <= 0.0031308 {
			12.92 * value
		} else {
			1.055 * stdmath.pow(value, 1.0 / 2.4) - 0.055
		}
		if stdmath.abs(f64(pixel[c]) - srgb * 255) > 2 {
			return error('${label} channel ${c}: GPU ${pixel[c]}, CPU BRDF ${srgb * 255} (2-code budget)')
		}
	}
}
