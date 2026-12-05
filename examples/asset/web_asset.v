// web_asset (Bevy's `examples/asset/web_asset.rs`): loads an image from a
// URL through the `https` asset source.
//
// Build with `-d volery_https` (Bevy's `https` feature), and optionally
// `-d volery_web_asset_cache` for a download cache that never invalidates:
//
//	v -d volery_https run examples/asset/web_asset.v
//
// Not in Bevy: built without the flag it says so and exits, where Bevy's
// example needs the feature to compile.
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.asset.web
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
	$if !volery_https ? {
		eprintln('web_asset needs the `https` source: run it with `v -d volery_https run examples/asset/web_asset.v`')
		exit(1)
	}
	mut a := app.App.new()
	a.add_plugins(web.WebAssetPlugin{
		silence_startup_warning: true
	})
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
	url := 'https://raw.githubusercontent.com/bevyengine/bevy/refs/heads/main/assets/branding/bevy_bird_dark.png'
	// A URL goes where an asset folder relative path would.
	s.commands.spawn(sprite.Sprite{
		image: s.server.get().load[image.Image](url)
	})
}
