// extra_source (Bevy's `examples/asset/extra_source.rs`): an asset source
// named `example_files` next to the default one; `example_files://…` paths
// read from it. Not in Bevy: the source is `assets/textures` and the image
// Volery's test texture.
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.sprite
import volery.pkg.sprite_render
import volery.pkg.window

fn main() {
	mut a := app.App.new()
	// Asset sources are registered before the asset plugin builds, as in
	// Bevy.
	asset.register_asset_source(mut a, 'example_files', asset.AssetSourceBuilder.platform_default('assets/textures',
		none))
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_plugins(sprite_render.SpriteRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.run()
}

struct Setup {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{})
	path := asset.AssetPath{
		source: 'example_files'
		path:   'volery_test.png'
	}
	assert path.str() == 'example_files://volery_test.png'
	s.commands.spawn(sprite.Sprite{
		image: s.server.get().load[image.Image](path.str())
	})
}
