// A Volery game: a cube you move around a ground plane, seen from behind by
// a third-person camera. No assets: built-in meshes and materials only.
//
//   WASD or arrows   move (relative to the camera)
//   Shift            run
//   mouse drag, Q/E  turn the camera around the cube
//
// Run it with `volery run`, or `v run src` from the project root (with the
// project's patched V; see README.md).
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
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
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
	a.add_systems(app.startup, ecs.system(SpawnScene{}))
		.add_systems(app.update, ecs.system(Move{}))
	if a.run().is_error() {
		eprintln('the game exited with an application error')
		exit(1)
	}
}
