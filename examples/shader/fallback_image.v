// fallback_image is Bevy's `examples/shader/fallback_image.rs`: it tests
// that `FallbackImage` covers every texture dimension. The material's
// image handles are all none, so each texture binding gets the fallback
// image of its dimension. The test material shades nothing: the window
// shows only the clear colour, and the example passes if the images are
// created and bound without a panic or a sokol validation error.
//
// Not in Bevy: sokol has no 1D textures and no cube arrays (D14), so the
// 1D binding is a 2D image of height 1 and the cube array a 2D array.
// Textures and samplers are numbered per sokol slot kind (sokol has 12
// sampler slots, so Bevy's interleaved bindings 0-11 do not fit the
// material's six sampler slots). The shader samples every texture before
// discarding (assets/shaders/fallback_image_test.glsl), so reflection keeps
// the bindings. The compiled variants come from `volery.assets.shaders.gen`
// (built by tools/shaders.vsh), and the example exits after a few frames
// unless run with `VOLERY_INTERACTIVE=1`.
import volery
import volery.app
import volery.asset
import volery.assets.shaders.gen
import volery.camera
import volery.dev_tools.ci_testing
import volery.ecs
import volery.image
import volery.input
import volery.math
import volery.mesh
import volery.pbr
import volery.render
import volery.sdl
import volery.shape
import volery.transform
import volery.window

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
		variants: gen.variants()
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
