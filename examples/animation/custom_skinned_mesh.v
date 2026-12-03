// custom_skinned_mesh: ten strips of a hand-built two-joint skinned mesh,
// each with its second joint moved, turned or scaled over time (Bevy's
// animation/custom_skinned_mesh). The mesh's culling box follows the
// joints (Bevy's `DynamicSkinnedMeshBounds`, always on here). Bevy
// textures the strips with `uv_checker_bw.png`, which is not in the
// repository, and draws gizmo axes per joint; this port uses plain
// colours and no gizmos.
import math as stdmath
import rand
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
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

fn main() {
	mut a := app.App.new()
	add_plugins(mut a, 'custom_skinned_mesh')
	a.insert_resource(light.GlobalAmbientLight{
		brightness: 3000
	})
	a.add_systems(app.startup, ecs.system(Setup{}))
	a.add_systems(app.update, ecs.system(JointAnimation{}))
	a.run()
}

// add_plugins adds Bevy's `DefaultPlugins` as far as Volery has them:
// the headless group, then the window, rendering and animation plugins.
fn add_plugins(mut a app.App, title string) {
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      title
				resolution: window.WindowResolution.new(1280, 720)
			}
		})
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
}

struct AnimatedJoint {
	index int
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
	bindposes ecs.ResMut[asset.Assets[mesh.SkinnedMeshInverseBindposes]]
}

fn strip_mesh() mesh.Mesh {
	// Bevy keeps this mesh in the render world only; the joint-following
	// culling box reads it in the main world, so both keep it here.
	mut m := mesh.Mesh.new(.triangle_list, image.RenderAssetUsages{})
	mut pos := [][3]f32{}
	mut uv := [][2]f32{}
	for row in 0 .. 5 {
		y := f32(row) * 0.5
		pos << [f32(0), y, 0]!
		pos << [f32(1), y, 0]!
		uv << [f32(0), y / 2]!
		uv << [f32(0.5), y / 2]!
	}
	m.insert_attribute(mesh.attribute_position, mesh.float32x3(pos))
	m.insert_attribute(mesh.attribute_uv_0, mesh.float32x2(uv))
	m.insert_attribute(mesh.attribute_normal, mesh.float32x3([][3]f32{len: 10, init: [
		f32(0),
		0,
		1,
	]!}))
	m.insert_attribute(mesh.attribute_joint_index, mesh.uint16x4([[u16(0), 0, 0, 0]!,
		[u16(0), 0, 0, 0]!, [u16(0), 1, 0, 0]!, [u16(0), 1, 0, 0]!, [u16(0), 1, 0, 0]!,
		[u16(0), 1, 0, 0]!, [u16(0), 1, 0, 0]!, [u16(0), 1, 0, 0]!, [u16(0), 1, 0, 0]!,
		[u16(0), 1, 0, 0]!]))
	m.insert_attribute(mesh.attribute_joint_weight, mesh.float32x4([
		[f32(1), 0, 0, 0]!,
		[f32(1), 0, 0, 0]!,
		[f32(0.75), 0.25, 0, 0]!,
		[f32(0.75), 0.25, 0, 0]!,
		[f32(0.5), 0.5, 0, 0]!,
		[f32(0.5), 0.5, 0, 0]!,
		[f32(0.25), 0.75, 0, 0]!,
		[f32(0.25), 0.75, 0, 0]!,
		[f32(0), 1, 0, 0]!,
		[f32(0), 1, 0, 0]!,
	]))
	m.insert_indices(mesh.indices_u16([u16(0), 1, 3, 0, 3, 2, 2, 3, 5, 2, 5, 4, 4, 5, 7, 4, 7,
		6, 6, 7, 9, 6, 9, 8]))
	return m
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(2.5, 2.5, 9.0).looking_at(math.Vec3{}, math.vec3_y))
	bind := math.mat4_from_translation(math.vec3(-0.5, -1.0, 0.0))
	inverse_bindposes := s.bindposes.get_mut().add(mesh.SkinnedMeshInverseBindposes{[
		bind,
		bind,
	]})
	strip := s.meshes.get_mut().add(strip_mesh())
	// A fixed seed, as Bevy's ChaCha8Rng::seed_from_u64(42) (other colours).
	rand.seed([u32(42), 0])
	for i in -5 .. 5 {
		joint_0 := s.commands.spawn(transform.from_xyz(f32(i) * 1.5, 0.0, -stdmath.abs(f32(i) * 0.01))).id()
		joint_1 := s.commands.spawn(AnimatedJoint{i})
			.insert(transform.Transform{})
			.insert(ecs.ChildOf{joint_0})
			.id()
		s.commands.spawn(mesh.Mesh3d{strip})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
				base_color: color.srgb(rand.f32(), rand.f32(), rand.f32())
			})})
			.insert(mesh.SkinnedMesh{inverse_bindposes, [joint_0, joint_1]})
			.insert(transform.Transform{})
	}
}

struct JointItem {
mut:
	tr    ecs.Mut[transform.Transform]
	joint &AnimatedJoint
}

struct JointAnimation {
	time ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q ecs.Query[JointItem]
}

fn (mut s JointAnimation) run() ! {
	t := s.time.get().elapsed_secs()
	sin := f32(stdmath.sin(t))
	cos := f32(stdmath.cos(t))
	half_pi := f32(stdmath.pi / 2)
	for mut item in s.q.iter_mut() {
		mut tr := item.tr.get_mut()
		match item.joint.index {
			-5 { tr.rotation = math.quat_from_rotation_x(half_pi * sin) }
			-4 { tr.rotation = math.quat_from_rotation_y(half_pi * sin) }
			-3 { tr.rotation = math.quat_from_rotation_z(half_pi * sin) }
			-2 { tr.scale.x = sin + 1.0 }
			-1 { tr.scale.y = sin + 1.0 }
			0 {
				tr.translation.x = 0.5 * sin
				tr.translation.y = cos
			}
			1 {
				tr.translation.y = sin
				tr.translation.z = cos
			}
			2 { tr.translation.x = sin }
			3 {
				tr.translation.y = sin
				tr.scale.x = sin + 1.0
			}
			else {}
		}
	}
}
