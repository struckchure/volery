// mesh_picking (Bevy's `examples/picking/mesh_picking.rs`): 3D shapes that
// change material on pointer over, out, press and release and turn when
// dragged, with the nearest hit and its normal drawn as gizmos. The ground is
// `pickable_ignore`. Bevy's second row of extruded 2D shapes is left out: the
// mesh module has no extrusion builder yet.
import math as stdmath
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.tailwind
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.environment_render
import volery.pkg.gizmos
import volery.pkg.gizmos_render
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
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

const shapes_x_extent = f32(14)
const z_extent = f32(5)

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
		.add_plugins(gizmos_render.GizmoRenderPlugin{})
	a.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
	a.add_plugins(picking.DefaultPickingPlugins{})
		.add_plugins(picking.MeshPickingPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.group([ecs.system(DrawMeshIntersections{}), ecs.system(Rotate{})]))
		.run()
}

// Shape marks the pickable shapes.
struct Shape {}

// UpdateMaterialOn swaps the target's material when event `E` arrives (Bevy's
// `update_material_on::<E>`).
struct UpdateMaterialOn[E] {
	material asset.Handle[pbr.StandardMaterial]
mut:
	ev ecs.On[E]
	q  ecs.Query[MaterialItem]
}

struct MaterialItem {
mut:
	m &pbr.MeshMaterial3d[pbr.StandardMaterial]
}

fn (mut o UpdateMaterialOn[E]) run() ! {
	mut item := o.q.get_mut(o.ev.entity()) or { return }
	item.m.handle = o.material
}

struct TransformItem {
mut:
	tf &transform.Transform
}

// RotateOnDrag turns the dragged shape (Bevy's `rotate_on_drag`).
struct RotateOnDrag {
mut:
	ev ecs.On[picking.PointerDrag]
	q  ecs.Query[TransformItem]
}

fn (mut o RotateOnDrag) run() ! {
	mut item := o.q.get_mut(o.ev.entity()) or { return }
	d := o.ev.event().delta
	item.tf.rotate_y(d.x * 0.02)
	item.tf.rotate_x(d.y * 0.02)
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s Setup) run() ! {
	mut mats := s.materials.get_mut()
	white := mats.add(pbr.StandardMaterial{
		base_color: color.color_white
	})
	ground := mats.add(pbr.StandardMaterial{
		base_color: color.Color(tailwind.gray_300)
	})
	hover := mats.add(pbr.StandardMaterial{
		base_color: color.Color(tailwind.cyan_300)
	})
	pressed := mats.add(pbr.StandardMaterial{
		base_color: color.Color(tailwind.yellow_300)
	})
	shapes := [
		mesh.cuboid(shape.Cuboid{}),
		mesh.tetrahedron(shape.Tetrahedron{}),
		mesh.capsule3d(shape.Capsule3d{}, mesh.Capsule3dMeshOptions{}),
		mesh.torus(shape.Torus{}, mesh.TorusMeshOptions{}),
		mesh.cylinder(shape.Cylinder{}, mesh.CylinderMeshOptions{}),
		mesh.cone(shape.Cone{}, mesh.ConeMeshOptions{}),
		mesh.conical_frustum(shape.ConicalFrustum{}, mesh.ConicalFrustumMeshOptions{}),
		mesh.sphere(shape.Sphere{}, mesh.SphereMeshOptions{}),
	]
	for i, m in shapes {
		x := -shapes_x_extent / 2 + f32(i) / f32(shapes.len - 1) * shapes_x_extent
		s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(m)})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{white})
			.insert(transform.from_xyz(x, 2, z_extent / 2).with_rotation(math.quat_from_rotation_x(-f32(stdmath.pi) / 4)))
			.insert(Shape{})
			.observe(ecs.observer(UpdateMaterialOn[picking.PointerOver]{
				material: hover
			}))
			.observe(ecs.observer(UpdateMaterialOn[picking.PointerOut]{
				material: white
			}))
			.observe(ecs.observer(UpdateMaterialOn[picking.PointerPress]{
				material: pressed
			}))
			.observe(ecs.observer(UpdateMaterialOn[picking.PointerRelease]{
				material: hover
			}))
			.observe(ecs.observer(RotateOnDrag{}))
	}
	// The ground is not pickable.
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{25, 25}
	}, mesh.PlaneMeshOptions{ subdivisions_x: 10, subdivisions_z: 10 }))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{ground})
		.insert(picking.pickable_ignore)
	s.commands.spawn(light.PointLight{
		shadow_maps_enabled: true
		intensity:           10000000
		range:               100
		shadow_depth_bias:   0.2
	})
		.insert(transform.from_xyz(8, 16, 8))
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(0, 7, 14).looking_at(math.Vec3{0, 1, 0}, math.vec3_y))
	s.commands.spawn(ui.Text{'Hover over the shapes to pick them\nDrag to rotate'})
		.insert(ui.Node{
			position_type: .absolute
			top:           ui.px(12)
			left:          ui.px(12)
		})
}

struct InteractionItem {
	pi &picking.PointerInteraction
}

// DrawMeshIntersections draws each pointer's nearest hit and its normal.
struct DrawMeshIntersections {
mut:
	pointers ecs.Query[InteractionItem]
	lines    gizmos.Gizmos
}

fn (mut s DrawMeshIntersections) run() ! {
	for item in s.pointers.iter() {
		nearest := item.pi.get_nearest_hit() or { continue }
		point := nearest.hit.position or { continue }
		normal := nearest.hit.normal or { continue }
		s.lines.sphere(point, shape.Sphere{ radius: 0.05 }, color.Color(tailwind.red_500),
			gizmos.CurveOptions{})
		s.lines.arrow(point, point + normal.normalize().mul_scalar(0.5), 0.1, color.Color(tailwind.pink_100))
	}
}

struct ShapeItem {
mut:
	tf &transform.Transform
	_  ecs.With[Shape]
}

struct Rotate {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q ecs.Query[ShapeItem]
}

fn (mut s Rotate) run() ! {
	dt := s.clock.get().delta_secs()
	for mut item in s.q.iter_mut() {
		item.tf.rotate_y(dt / 2)
	}
}
