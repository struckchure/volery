// shader_material is Bevy's `examples/shader/shader_material.rs`: a cube
// drawn with a custom material, a colour uniform times a texture, through
// the shader assets/shaders/custom_material.glsl.
//
// Not in Bevy: the texture is Volery's test image instead of Bevy's logo,
// the material shader's compiled variants come from
// `volery.assets.shaders.gen` (built by tools/shaders.vsh), and the
// example exits after a few frames unless run with `VOLERY_INTERACTIVE=1`.
import volery
import volery.app
import volery.asset
import volery.assets.shaders.gen
import volery.camera
import volery.color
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

// CustomMaterial is the data passed to the shader.
@[volery.pbr.Material(fragment: 'shaders/custom_material.glsl', alpha: .blend)]
struct CustomMaterial {
	color         color.LinearRgba           @[material.Uniform: 0]
	color_texture ?asset.Handle[image.Image] @[material.Texture: 1; material.Sampler: 2]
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
		.add_plugins(pbr.MaterialPlugin[CustomMaterial]{})
		.add_systems(app.startup, ecs.system(Setup{}))
		.run()
}

// Setup spawns a cube and a camera.
struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[CustomMaterial]]
	server    ecs.Res[asset.AssetServer]
}

fn (mut s Setup) run() ! {
	cube := s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))
	mat := s.materials.get_mut().add(CustomMaterial{
		color:         color.LinearRgba{0, 0, 1, 1}
		color_texture: s.server.get().load[image.Image]('textures/volery_test.png')
	})
	s.commands.spawn(mesh.Mesh3d{cube}).insert(pbr.MeshMaterial3d[CustomMaterial]{mat}).insert(transform.from_xyz(0,
		0.5, 0))
	s.commands.spawn(camera.Camera3d{}).insert(transform.from_xyz(-2, 2.5, 5).looking_at(math.Vec3{},
		math.Vec3{0, 1, 0}))
}
