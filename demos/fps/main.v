// fps: a first-person zombie shooter demo. You walk a low-poly town and shoot
// the zombies that come for you, in waves. Models and sounds are CC0 (Kenney,
// Quaternius; assets/CREDITS.md).
//
//     v run demos/fps                   play (click to grab the mouse; needs
//                                       the patched V that vvm provides)
//     FPS_AUTOPILOT=1 v run demos/fps   a bot plays, saves screenshots, exits
import os
import volery
import volery.pkg.animation
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.audio
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.environment_render
import volery.pkg.gltf_scene
import volery.pkg.image
import volery.pkg.input
import volery.pkg.mesh
import volery.pkg.pbr
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

fn main() {
	// On the desktop the assets are beside the sources; a web, iOS or
	// Android build ships them as `assets/` at the asset root
	// (tools/platform.vsh), where the default relative path finds them.
	source_assets := os.join_path(os.dir(@FILE), 'assets')
	assets_dir := if os.is_dir(source_assets) { os.real_path(source_assets) } else { 'assets' }
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:                'Volery FPS: zombie town'
				resolution:           window.WindowResolution.new(1280, 720)
				// On the web the canvas fills the page (phones, tablets).
				fit_canvas_to_parent: true
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{ file_path: assets_dir })
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(environment_render.EnvironmentPlugin{})
		.add_plugins(pbr.PbrPlugin{})
		.add_plugins(animation.AnimationPlugin{})
		.add_plugins(gltf_scene.GltfScenePlugin{})
	a.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
	a.add_plugins(audio.AudioPlugin{ backend: .device })
		.add_plugins(sdl.SdlPlugin{})
	a.insert_resource(Game.new(os.getenv('FPS_AUTOPILOT') == '1'))
	a.add_systems(app.startup, ecs.system(SetupLevel{}))
	a.add_systems(app.startup, ecs.system(SetupHud{}))
	a.add_systems(app.update, ecs.system(GameLoop{}))
	a.add_systems(app.update, ecs.system(UpdateHud{}))
	if a.run().is_error() {
		eprintln('fps exited with an application error')
		exit(1)
	}
}
