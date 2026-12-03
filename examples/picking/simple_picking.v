// simple_picking (Bevy's `examples/picking/simple_picking.rs`): clicking the
// text spawns a cube (stacked), the text turns cyan while hovered, and cubes
// turn when dragged. UI and meshes are picked by their two backends together.
import math as stdmath
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.tailwind
import volery.pkg.ecs
import volery.pkg.environment_render
import volery.pkg.image
import volery.pkg.input
import volery.pkg.light
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.picking
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.text
import volery.pkg.transform
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
	a.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
	a.add_plugins(picking.DefaultPickingPlugins{})
		.add_plugins(picking.MeshPickingPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.startup, ecs.system(SetupScene{}))
		.run()
}

struct TextColorItem {
mut:
	c &text.TextColor
}

// RecolorText sets the target text's colour when event `E` arrives.
struct RecolorText[E] {
	tint color.Color
mut:
	ev ecs.On[E]
	q  ecs.Query[TextColorItem]
}

fn (mut o RecolorText[E]) run() ! {
	mut item := o.q.get_mut(o.ev.entity()) or { return }
	item.c.color = o.tint
}

// OnClickSpawnCube stacks a new cube on each click (Bevy's
// `on_click_spawn_cube`; its `Local<usize>` is the field `num`).
struct OnClickSpawnCube {
mut:
	ev        ecs.On[picking.PointerClick]
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	num       int
}

fn (mut o OnClickSpawnCube) run() ! {
	o.commands.spawn(mesh.Mesh3d{o.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{
		half_size: math.vec3(0.25, 0.25, 0.25)
	}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{o.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb_u8(124, 144, 255)
		})})
		.insert(transform.from_xyz(0, 0.25 + 0.55 * f32(o.num), 0))
		.observe(ecs.observer(OnDragRotate{}))
	o.num++
}

struct TransformItem {
mut:
	tf &transform.Transform
}

// OnDragRotate turns the dragged cube (Bevy's `on_drag_rotate`).
struct OnDragRotate {
mut:
	ev ecs.On[picking.PointerDrag]
	q  ecs.Query[TransformItem]
}

fn (mut o OnDragRotate) run() ! {
	mut item := o.q.get_mut(o.ev.entity()) or { return }
	d := o.ev.event().delta
	item.tf.rotate_y(d.x * 0.02)
	item.tf.rotate_x(d.y * 0.02)
}

struct SetupScene {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s SetupScene) run() ! {
	s.commands.spawn(ui.Text{'Click Me to get a box\nDrag cubes to rotate'})
		.insert(ui.Node{
			position_type: .absolute
			top:           ui.percent(12)
			left:          ui.percent(12)
		})
		.observe(ecs.observer(OnClickSpawnCube{}))
		.observe(ecs.observer(RecolorText[picking.PointerOut]{
			tint: color.color_white
		}))
		.observe(ecs.observer(RecolorText[picking.PointerOver]{
			tint: color.Color(tailwind.cyan_400)
		}))
	// Base
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.circle(shape.Circle{ radius: 4 },
		mesh.CircleMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.color_white
		})})
		.insert(transform.from_rotation(math.quat_from_rotation_x(-f32(stdmath.pi) / 2)))
	// Light
	s.commands.spawn(light.PointLight{
		shadow_maps_enabled: true
	})
		.insert(transform.from_xyz(4, 8, 4))
	// Camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-2.5, 4.5, 9).looking_at(math.Vec3{}, math.vec3_y))
}
