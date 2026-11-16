// animate_shader (Bevy's `examples/shader/animate_shader.rs`): a shader that
// uses dynamic data like the time since startup.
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

// CustomMaterial has no data: the shader reads only the globals.
@[volery.pbr.Material(fragment: 'shaders/animate_shader.glsl')]
struct CustomMaterial {}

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
}

fn (mut s Setup) run() ! {
	cube := s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))
	mat := s.materials.get_mut().add(CustomMaterial{})
	s.commands.spawn(mesh.Mesh3d{cube}).insert(pbr.MeshMaterial3d[CustomMaterial]{mat}).insert(transform.from_xyz(0,
		0.5, 0))
	s.commands.spawn(camera.Camera3d{}).insert(transform.from_xyz(-2, 2.5, 5).looking_at(math.Vec3{},
		math.Vec3{0, 1, 0}))
}
