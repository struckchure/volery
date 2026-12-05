// array_texture (Bevy's `examples/shader/array_texture.rs`): an image
// loaded as a four-layer array texture (`ImageLoaderSettings.array_layout`)
// and sampled through `texture2DArray` in a custom material
// (assets/shaders/array_texture.glsl); each cube's `MeshTag` picks its
// layer, and the tags cycle every 1.5 seconds.
//
// Not in Bevy: the texture is Volery's own (four checkered layers, each
// with a white stripe in a different direction).
import volery
import volery.assets.shaders.gen
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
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

// This example uses a shader source file from the assets subdirectory.
const shader_asset_path = 'shaders/array_texture.glsl'

// Corresponds to the number of layers in the array texture.
const texture_count = u32(4)

@[volery.pbr.Material(fragment: 'shaders/array_texture.glsl')]
struct ArrayTextureMaterial {
	array_texture ?asset.Handle[image.Image] @[material.Texture: 0; material.Sampler: 1; material.Dimension: '2d_array']
}

fn main() {
	_ = shader_asset_path
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_plugins(render.ShaderVariantsPlugin{
		table: gen.table()
	})
		.add_plugins(pbr.MaterialPlugin[ArrayTextureMaterial]{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(UpdateMeshTags{
			timer: vtime.timer_from_seconds(1.5, .repeating)
		}))
		.run()
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[ArrayTextureMaterial]]
	server    ecs.Res[asset.AssetServer]
}

fn (mut s Setup) run() ! {
	// Load the texture.
	array_texture := s.server.get().load_with_settings[image.Image, image.ImageLoaderSettings]('textures/array_texture.png',
		set_array_layout)
	// light
	s.commands.spawn(light.DirectionalLight{})
		.insert(transform.from_xyz(3, 2, 1).looking_at(math.Vec3{}, math.vec3_y))
	// camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(5, 5, 5).looking_at(math.Vec3{1.5, 0, 0}, math.vec3_y))
	// Spawn some cubes using the array texture.
	mesh_handle := s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))
	material_handle := s.materials.get_mut().add(ArrayTextureMaterial{
		array_texture: array_texture
	})
	for x in -5 .. 6 {
		s.commands.spawn(mesh.Mesh3d{mesh_handle})
			.insert(pbr.MeshMaterial3d[ArrayTextureMaterial]{material_handle})
			.insert(
			// Pass a different mesh tag to allow selecting different layers of
			// the array texture in the shader.
			mesh.MeshTag{u32(x) % texture_count})
			.insert(transform.from_xyz(f32(x) + 0.5, 0, 0))
	}
}

// set_array_layout reads the image as `texture_count` stacked layers. Bevy
// passes a closure; a named function here, because on the pinned V an
// anonymous function in this system made every `Mesh3d` spawn of the
// program vanish (it shifts the compiler's anonymous-function numbering).
fn set_array_layout(mut settings image.ImageLoaderSettings) {
	settings.array_layout = image.ImageArrayLayout{
		kind: .row_count
		rows: texture_count
	}
}

struct TagRow {
mut:
	tag ecs.Mut[mesh.MeshTag]
}

struct UpdateMeshTags {
mut:
	timer vtime.Timer
	time  ecs.Res[vtime.Time[vtime.Empty]]
	tags  ecs.Query[TagRow]
}

fn (mut s UpdateMeshTags) run() ! {
	if s.timer.tick(s.time.get().delta()).just_finished() {
		for mut row in s.tags.iter_mut() {
			// Cycle through the texture layers to demonstrate that we can
			// select different layers of the array texture at runtime.
			mut tag := row.tag.get_mut()
			unsafe {
				*tag = mesh.MeshTag{(tag.value + 1) % texture_count}
			}
		}
	}
}
