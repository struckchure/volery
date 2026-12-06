// A Volery game: a cube you move around a ground plane, seen from behind by
// a third-person camera. No assets: built-in meshes and materials only.
//
//   WASD or arrows   move (relative to the camera)
//   Shift            run
//   mouse drag, Q/E  turn the camera around the cube
//
// Run it with `volery run`, or `v run src` from the project root (with the
// project's patched V; see README.md).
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
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.shape
import volery.pkg.transform
import volery.pkg.window

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:                'Volery game'
				resolution:           window.WindowResolution.new(1280, 720)
				fit_canvas_to_parent: true
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(sdl.SdlPlugin{})
		.add_plugins(
		// Scripted runs (screenshots, exit) from CI_TESTING_CONFIG; idle without it.
		ci_testing.CiTestingPlugin{})
	a.insert_resource(camera.ClearColor{ color: color.srgb_u8(135, 180, 225) })
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Move{}))
	if a.run().is_error() {
		eprintln('the game exited with an application error')
		exit(1)
	}
}

struct Setup {
mut:
	commands  ecs.Commands
	meshes    ecs.ResMut[asset.Assets[mesh.Mesh]]
	materials ecs.ResMut[asset.Assets[pbr.StandardMaterial]]
}

fn (mut s Setup) run() ! {
	mut meshes := s.meshes.get_mut()
	mut materials := s.materials.get_mut()
	// ground
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.plane(shape.Plane3d{
		half_size: math.Vec2{25, 25}
	}, mesh.PlaneMeshOptions{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.srgb_u8(96, 128, 80)
		})})
		.insert(transform.from_xyz(0, 0, 0))
	// a few posts to see the cube move against
	post := meshes.add(mesh.cuboid(shape.Cuboid{
		half_size: math.Vec3{0.3, 1, 0.3}
	}))
	stone := materials.add(pbr.StandardMaterial{
		base_color: color.srgb_u8(180, 170, 160)
	})
	for i in 0 .. 8 {
		angle := f32(i) * f32(stdmath.pi) / 4
		s.commands.spawn(mesh.Mesh3d{post})
			.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{stone})
			.insert(transform.from_xyz(f32(stdmath.cos(angle)) * 10, 1, f32(stdmath.sin(angle)) * 10))
	}
	// the player's cube
	s.commands.spawn(mesh.Mesh3d{meshes.add(mesh.cuboid(shape.Cuboid{}))})
		.insert(pbr.MeshMaterial3d[pbr.StandardMaterial]{materials.add(pbr.StandardMaterial{
			base_color: color.srgb_u8(124, 144, 255)
		})})
		.insert(transform.from_xyz(0, 0.5, 0))
		.insert(Player{})
	// sun
	s.commands.spawn(light.DirectionalLight{
		illuminance:         8000
		shadow_maps_enabled: true
	})
		.insert(transform.from_xyz(4, 10, 6).looking_at(math.Vec3{}, math.vec3_y))
	// camera
	s.commands.spawn(camera.Camera3d{})
		.insert(transform.from_xyz(0, camera_height, camera_distance).looking_at(math.Vec3{},
			math.vec3_y))
		.insert(Follow{})
}
