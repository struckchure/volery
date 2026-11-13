// custom_vertex_attribute is Bevy's
// `examples/shader_advanced/custom_vertex_attribute.rs`: a shader that
// reads a mesh's custom vertex attribute. The cube gets a red `BlendColor`
// per vertex; the material's `specialize` method lays out the position at
// shader location 0 and the blend colour at 1, and the shader
// (assets/shaders/custom_vertex_attribute.glsl) multiplies it by the
// material's white colour.
//
// Not in Bevy: `specialize` sets `MaterialSpecialization.vertex_attributes`
// instead of replacing the descriptor's vertex buffers, the material
// shader's compiled variants come from `volery.assets.shaders.gen` (built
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
import volery.shape
import volery.transform
import volery.window

// A "high" random id should be used for custom attributes to ensure
// consistent sorting and avoid collisions with other attributes (see
// `mesh.MeshVertexAttribute`).
const attribute_blend_color = mesh.MeshVertexAttribute.new('BlendColor', 988540917, .float32x4)

// CustomMaterial is the data passed to the shader.
@[volery.pbr.Material(fragment: 'shaders/custom_vertex_attribute.glsl')]
struct CustomMaterial {
	color color.LinearRgba @[material.Uniform: 0]
}

// specialize reads the position at shader location 0 and the blend colour
// at 1 (Bevy's `Material::specialize` with `layout.0.get_layout`).
fn (m &CustomMaterial) specialize(mut d pbr.MaterialSpecialization) {
	d.vertex_attributes = [
		mesh.attribute_position.at_shader_location(0),
		attribute_blend_color.at_shader_location(1),
	]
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

// Setup spawns the cube with its blend colours and a camera.
struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[CustomMaterial]]
}

fn (mut s Setup) run() ! {
	// The cube mesh has 24 vertices (6 faces, 4 vertices per face), so we
	// insert one BlendColor for each.
	red := [f32(1), 0, 0, 1]!
	m := mesh.cuboid(shape.Cuboid{}).with_inserted_attribute(attribute_blend_color, mesh.float32x4([][4]f32{len: 24, init: red}))
	cube := s.meshes.get_mut().add(m)
	mat := s.materials.get_mut().add(CustomMaterial{
		color: color.LinearRgba{1, 1, 1, 1}
	})
	s.commands.spawn(mesh.Mesh3d{cube}).insert(pbr.MeshMaterial3d[CustomMaterial]{mat}).insert(transform.from_xyz(0,
		0.5, 0))
	s.commands.spawn(camera.Camera3d{}).insert(transform.from_xyz(-2, 2.5, 5).looking_at(math.Vec3{},
		math.Vec3{0, 1, 0}))
}
