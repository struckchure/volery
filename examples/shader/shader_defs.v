// shader_defs is Bevy's `examples/shader/shader_defs.rs`: one material
// shader, two variants. The material's `is_red` key field makes its
// `specialize` method add the `IS_RED` shader def, which overrides the
// colour; the blue cube uses the variant without it.
//
// Not in Bevy: the variants come from `volery.assets.shaders.gen` (built
// by tools/shaders.vsh), and the example exits after a few frames unless
// run with `VOLERY_INTERACTIVE=1`.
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
import volery.shader
import volery.shape
import volery.transform
import volery.window

// CustomMaterial is the data passed to the shader; `is_red` is part of the
// pipeline key (Bevy's `#[bind_group_data]` key).
@[volery.pbr.Material(fragment: 'shaders/shader_defs.glsl')]
struct CustomMaterial {
	color  color.LinearRgba @[material.Uniform: 0]
	is_red bool             @[material.Key]
}

// specialize adds `IS_RED` for red materials (Bevy's
// `Material::specialize`).
fn (m &CustomMaterial) specialize(mut d pbr.MaterialSpecialization) {
	if m.is_red {
		d.shader_defs << shader.def_bool('IS_RED', true)
	}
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

// Setup spawns a blue cube, a red one and a camera.
struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[CustomMaterial]]
}

fn (mut s Setup) run() ! {
	blue := s.materials.get_mut().add(CustomMaterial{
		color: color.LinearRgba{0, 0, 1, 1}
	})
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))}).insert(pbr.MeshMaterial3d[CustomMaterial]{blue}).insert(transform.from_xyz(-1,
		0.5, 0))
	// The green colour is overridden by the IS_RED shader def.
	red := s.materials.get_mut().add(CustomMaterial{
		color:  color.LinearRgba{0, 1, 0, 1}
		is_red: true
	})
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))}).insert(pbr.MeshMaterial3d[CustomMaterial]{red}).insert(transform.from_xyz(1,
		0.5, 0))
	s.commands.spawn(camera.Camera3d{}).insert(transform.from_xyz(-2, 2.5, 5).looking_at(math.Vec3{},
		math.Vec3{0, 1, 0}))
}
