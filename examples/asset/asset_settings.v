// asset_settings (Bevy's `examples/asset/asset_settings.rs`): the same
// image three times: with the default (linear) sampler, with a nearest
// sampler from its `.meta` file, and with a nearest sampler set in code
// through `load_with_settings`. Not in Bevy: the images are a 16×12 pixel-art
// stand-in for Bevy's `bevy_pixel_dark.png`, in `assets/asset_settings`.
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.sprite
import volery.pkg.sprite_render
import volery.pkg.transform
import volery.pkg.window

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
	// This just tells the asset server to look in the right examples folder
	a.add_plugins(asset.AssetPlugin{
		file_path: 'assets/asset_settings'
	})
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
	server := s.server.get()
	// Without any .meta file, the default sampler (linear) applies.
	s.commands.spawn(sprite.Sprite{
		image:       server.load[image.Image]('volery_pixel.png')
		custom_size: math.vec2(160, 120)
	})
		.insert(transform.from_xyz(-100, 0, 0))
	// The .meta file next to this image asks for a nearest sampler.
	s.commands.spawn(sprite.Sprite{
		image:       server.load[image.Image]('volery_pixel_with_meta.png')
		custom_size: math.vec2(160, 120)
	})
		.insert(transform.from_xyz(100, 0, 0))
	// The settings can also be changed in code for one load.
	s.commands.spawn(sprite.Sprite{
		image:       server.load_with_settings[image.Image, image.ImageLoaderSettings]('volery_pixel_with_settings.png',
			fn (mut settings image.ImageLoaderSettings) {
				settings.sampler = image.ImageSampler{
					is_default: false
				}
			})
		custom_size: math.vec2(160, 120)
	})
		.insert(transform.from_xyz(0, 150, 0))
	s.commands.spawn(camera.Camera2d{})
}
