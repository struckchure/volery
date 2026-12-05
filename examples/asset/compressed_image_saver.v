// compressed_image_saver (Bevy's `examples/asset/compressed_image_saver.rs`):
// the GroundSand005 textures are downloaded with their `.meta` files, which
// process them with Bevy's `LoadTransformAndSave<ImageLoader,
// IdentityAssetTransformer<Image>, CompressedImageSaver>`: BC7 (BC5 for the
// normal map) with mipmaps in KTX2 + zstd, under `imported_assets/`. A
// parallax-mapped sphere wears them. The first run processes them, which
// takes a while; later runs reuse the processed files.
//
// Build with the encoders (Bevy's `compressed_image_saver` feature):
//
//	v run tools/deps.vsh --texcomp
//	v -d volery_compressed_image_saver run examples/asset/compressed_image_saver.v
//
// Set VOLERY_COMPRESSED_IMAGE_SAVER_ASTC=4x4 for ASTC instead of BC.
//
// Not in Bevy: no environment map (Volery's `EnvironmentMap` is not built
// from Bevy's two KTX2 cube maps), a brighter ambient light instead; a UV
// sphere; a 2048 shadow map (Volery's portable limit) for Bevy's 4096; built
// without the flag it says how to run it.
import math as stdmath
import net.http
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.environment_render
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

const asset_files = ['GroundSand005_COL_2K.jpg', 'GroundSand005_COL_2K.jpg.meta',
	'GroundSand005_NRM_2K.jpg', 'GroundSand005_NRM_2K.jpg.meta', 'GroundSand005_DISP_2K.jpg',
	'GroundSand005_DISP_2K.jpg.meta', 'GroundSand005_ORM_2K.png', 'GroundSand005_ORM_2K.png.meta']

fn main() {
	$if !volery_compressed_image_saver ? {
		eprintln('compressed_image_saver needs the encoders: `v run tools/deps.vsh --texcomp`, then `v -d volery_compressed_image_saver run examples/asset/compressed_image_saver.v`')
		exit(1)
	}
	download_assets() or {
		eprintln('failed to download GroundSand005 textures: ${err}')
		exit(1)
	}
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{
		mode: .processed
	})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.insert_resource(light.DirectionalLightShadowMap{
		size: 2048
	})
	a.insert_resource(light.GlobalAmbientLight{
		brightness: 600
	})
	a.add_systems(app.startup, ecs.system(SpawnScene{}))
		.add_systems(app.update, ecs.system(Rotate{}))
		.run()
}

// download_assets fetches the textures and their `.meta` files from Bevy's
// asset repository once.
fn download_assets() ! {
	dir := os.join_path('assets', 'textures', 'GroundSand005')
	os.mkdir_all(dir)!
	for file in asset_files {
		dest := os.join_path(dir, file)
		if os.exists(dest) {
			continue
		}
		url := 'https://github.com/bevyengine/bevy_asset_files/raw/main/GroundSand005/${file}'
		println('Downloading ${url}')
		resp := http.get(url)!
		if resp.status_code != 200 {
			return error('${url}: HTTP ${resp.status_code}')
		}
		os.write_file(dest, resp.body)!
	}
}

// Rotating marks the sphere.
struct Rotating {}

struct SpawnScene {
mut:
	commands  ecs.Commands
	server    ecs.Res[asset.AssetServer]
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn texture(server &asset.AssetServer, path string) pbr.MaterialTexture {
	return pbr.MaterialTexture{
		handle: server.load[image.Image](path)
	}
}

fn (mut s SpawnScene) run() ! {
	server := s.server.get()
	orm := texture(server, 'textures/GroundSand005/GroundSand005_ORM_2K.png')
	mut materials := s.materials.get_mut()
	mut meshes := s.meshes.get_mut()
	sphere_material := materials.add(pbr.StandardMaterial{
		base_color_texture:          texture(server, 'textures/GroundSand005/GroundSand005_COL_2K.jpg')
		perceptual_roughness:        1
		metallic_roughness_texture:  orm
		normal_map_texture:          texture(server, 'textures/GroundSand005/GroundSand005_NRM_2K.jpg')
		occlusion_texture:           orm
		parallax_mapping_method:     .relief
		relief_mapping_search_steps: 4
		depth_map:                   texture(server, 'textures/GroundSand005/GroundSand005_DISP_2K.jpg')
	})
	mut sphere := mesh.sphere(shape.Sphere{ radius: 1 }, mesh.SphereMeshOptions{
		sectors: 128
		stacks:  64
	})
	sphere.generate_tangents()!
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.circle(shape.Circle{ radius: 4 }, mesh.CircleMeshOptions{
		resolution: 128
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial.from_color(color.color_white))})
		.insert(transform.from_rotation(math.quat_from_rotation_x(-f32(stdmath.pi / 2))))
	s.commands.spawn(mesh.Mesh3d{meshes.add(sphere)})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{sphere_material})
		.insert(transform.from_xyz(0, 1, 0))
		.insert(Rotating{})
	s.commands.spawn(light.DirectionalLight{
		illuminance:         7300
		shadow_maps_enabled: true
	})
		.insert(transform.from_xyz(4, 8, 4).looking_at(math.Vec3{}, math.vec3_y))
	s.commands.spawn(camera.Camera3d{})
		.insert(render.Hdr{})
		.insert(transform.from_xyz(-2.5, 4.5, 9).looking_at(math.Vec3{}, math.vec3_y))
}

struct RotatingRow {
	_ ecs.With[Rotating]
mut:
	tf ecs.Mut[transform.Transform]
}

struct Rotate {
mut:
	time ecs.Res[vtime.Time[vtime.Empty]]
	rows ecs.Query[RotatingRow]
}

fn (mut s Rotate) run() ! {
	dt := s.time.get().delta_secs()
	for mut row in s.rows.iter_mut() {
		mut tf := row.tf.get_mut()
		tf.rotate_y(dt * 0.5)
	}
}
