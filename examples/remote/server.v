// server (Bevy's `examples/remote/server.rs`): a 3D scene that serves the
// remote protocol on http://127.0.0.1:15702 (the render world on 15703).
// Query it with `remote/client.v`; Space removes the cube's `Cube` marker.
//
// Not in Bevy: the types the client reads are registered for reflection
// here (Bevy's plugins register Transform, ChildOf and Name themselves).
import math as stdmath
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
import volery.pkg.remote
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.time as vtime
import volery.pkg.transform
import volery.pkg.window

// TestResource is a reflected resource clients can read and change.
@[volery.reflect.TypePath: 'server::TestResource']
pub struct TestResource {
pub mut:
	foo math.Vec2
	bar bool
}

// Cube marks the moving cube.
@[volery.reflect.TypePath: 'server::Cube']
struct Cube {
	size f32
}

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
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_plugins(remote.RemotePlugin{})
		.add_plugins(remote.RemoteHttpPlugin{})
	mut w := a.world_mut()
	w.register_reflect[transform.Transform]()
	w.register_reflect[transform.GlobalTransform]()
	w.register_reflect[ecs.ChildOf]()
	w.register_reflect[ecs.Name]()
	w.register_reflect[Cube]()
	w.register_reflect_resource[TestResource]()
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(RemoveCube{}))
		.add_systems(app.update, ecs.system(MoveCube{}))
		.run()
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s Setup) run() ! {
	// circular base
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.circle(shape.Circle{ radius: 4 },
		mesh.CircleMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.color_white
		})})
		.insert(transform.from_rotation(math.quat_from_rotation_x(-f32(stdmath.pi / 2))))
	// cube
	s.commands.spawn(mesh.Mesh3d{s.meshes.get_mut().add(mesh.cuboid(shape.Cuboid{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{s.materials.get_mut().add(pbr.StandardMaterial{
			base_color: color.srgb_u8(124, 144, 255)
		})})
		.insert(transform.from_xyz(0, 0.5, 0))
		.insert(Cube{1.0})
	// test resource
	s.commands.insert_resource(TestResource{
		foo: math.vec2(1.0, -1.0)
		bar: false
	})
	// light
	s.commands.spawn(light.PointLight{ shadow_maps_enabled: true })
		.insert(transform.from_xyz(4, 8, 4))
	// camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(-2.5, 4.5, 9).looking_at(math.Vec3{}, math.vec3_y))
}

struct CubeRow {
	tf ecs.Mut[transform.Transform]
	_  ecs.With[Cube]
}

struct MoveCube {
	time ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q ecs.Query[CubeRow]
}

fn (mut s MoveCube) run() ! {
	t := s.time.get().elapsed_secs()
	for mut row in s.q.iter_mut() {
		mut tf := row.tf.get_mut()
		tf.translation.y = -f32(stdmath.cos(t)) + 1.5
	}
}

struct CubeEntity {
	e ecs.Entity
	_ ecs.With[Cube]
}

struct RemoveCube {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	commands ecs.Commands
	q        ecs.Query[CubeEntity]
}

fn (mut s RemoveCube) run() ! {
	if !s.keys.get().just_pressed(.space) {
		return
	}
	c := s.q.single() or { return }
	s.commands.entity(c.e).remove[Cube]()
}
