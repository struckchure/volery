// custom_asset_reader (Bevy's `examples/asset/custom_asset_reader.rs`): the
// default asset source replaced by a reader that logs every read and hands
// it to the usual file reader.
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.log as vlog
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.sprite
import volery.pkg.sprite_render
import volery.pkg.window

const log = vlog.target('custom_asset_reader')

// CustomAssetReader logs and forwards to another reader.
struct CustomAssetReader {
	inner asset.AssetReader
}

fn (r CustomAssetReader) read(path string) ![]u8 {
	log.info('Reading ${path}')
	return r.inner.read(path)!
}

fn (r CustomAssetReader) read_meta(path string) ![]u8 {
	return r.inner.read_meta(path)!
}

fn (r CustomAssetReader) read_directory(path string) ![]string {
	return r.inner.read_directory(path)!
}

fn (r CustomAssetReader) is_directory(path string) bool {
	return r.inner.is_directory(path)
}

// CustomAssetReaderPlugin installs the reader as the default source.
struct CustomAssetReaderPlugin {}

fn (p CustomAssetReaderPlugin) build(mut a app.App) {
	asset.register_asset_source(mut a, '', asset.AssetSourceBuilder{
		reader: fn () asset.AssetReader {
			return CustomAssetReader{
				inner: asset.default_reader('assets')()
			}
		}
	})
}

fn main() {
	mut a := app.App.new()
	a.add_plugins(CustomAssetReaderPlugin{})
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
	s.commands.spawn(sprite.Sprite{
		image: s.server.get().load[image.Image]('textures/volery_test.png')
	})
}
