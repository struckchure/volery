// fallback_image (Bevy's `examples/shader/fallback_image.rs`): it tests that
// `FallbackImage` covers every texture dimension.
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.assets.shaders.gen
import volery.pkg.camera
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

// FallbackTestMaterial has an image of every dimension, all none.
@[volery.pbr.Material(fragment: 'shaders/fallback_image_test.glsl')]
struct FallbackTestMaterial {
	image_1d         ?asset.Handle[image.Image] @[material.Texture: 0; material.Sampler: 0; material.Dimension: '1d']
	image_2d         ?asset.Handle[image.Image] @[material.Texture: 1; material.Sampler: 1; material.Dimension: '2d']
	image_2d_array   ?asset.Handle[image.Image] @[material.Texture: 2; material.Sampler: 2; material.Dimension: '2d_array']
	image_cube       ?asset.Handle[image.Image] @[material.Texture: 3; material.Sampler: 3; material.Dimension: 'cube']
	image_cube_array ?asset.Handle[image.Image] @[material.Texture: 4; material.Sampler: 4; material.Dimension: 'cube_array']
	image_3d         ?asset.Handle[image.Image] @[material.Texture: 5; material.Sampler: 5; material.Dimension: '3d']
}

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
		.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	// Two chains: one longer chain of generic calls exhausts the pinned V's
	// memory (spikes/v_capabilities).
	a.add_plugins(render.ShaderVariantsPlugin{
		table: gen.table()
	})
		.add_plugins(ci_testing.CiTestingPlugin{})
		.add_plugins(sdl.SdlPlugin{
			script: sdl.ScriptedInput{
				exit_after: 5
			}
		})
		.add_plugins(pbr.MaterialPlugin[FallbackTestMaterial]{})
		.add_systems(app.startup, ecs.system(Setup{}))
		.run()
}

// Setup spawns a cube with the test material and a camera.
struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[FallbackTestMaterial]]
}

fn (mut s Setup) run() ! {
	cube := s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))
	mat := s.materials.get_mut().add(FallbackTestMaterial{})
	s.commands.spawn(mesh.Mesh3d{cube}).insert(pbr.MeshMaterial3d[FallbackTestMaterial]{mat})
	s.commands.spawn(camera.Camera3d{}).insert(transform.from_xyz(5, 5, 5).looking_at(math.Vec3{1.5, 0, 0},
		math.Vec3{0, 1, 0}))
}
