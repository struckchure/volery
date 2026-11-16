// custom_asset: Bevy's `examples/asset/custom_asset.rs`, adapted to run
// headless: a RON-based custom asset with a custom loader.
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.reflect

struct CustomAsset {
	value int
	name  string
}

struct CustomAssetLoader {}

struct NoSettings {}

fn (l &CustomAssetLoader) extensions() []string {
	return ['custom']
}

fn (l &CustomAssetLoader) load(bytes []u8, _ &NoSettings, mut _ asset.LoadContext) !CustomAsset {
	return reflect.from_value[CustomAsset](reflect.parse_ron(bytes.bytestr())!)!
}

struct State {
	handle asset.Handle[CustomAsset]
mut:
	printed bool
}

struct Setup {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
}

fn (mut s Setup) run() ! {
	s.commands.insert_resource(State{
		handle: s.server.get().load[CustomAsset]('data/asset.custom')
	})
}

struct PrintOnLoad {
mut:
	state  ecs.ResMut[State]
	assets ecs.Res[asset.Assets[CustomAsset]]
	exits  ecs.MessageWriter[app.AppExit]
}

fn (mut s PrintOnLoad) run() ! {
	mut st := s.state.get_mut()
	if st.printed {
		return
	}
	if a := s.assets.get().get_handle(st.handle) {
		println('Custom asset loaded: ${a.name} = ${a.value}')
		st.printed = true
		s.exits.write(app.AppExit.success())
	}
}

fn main() {
	mut a := app.App.new()
	a.add_plugins(app.TaskPoolPlugin{})
		.add_plugins(asset.AssetPlugin{})
	asset.init_asset[CustomAsset](mut a)
	asset.register_loader[CustomAssetLoader, CustomAsset, NoSettings](mut a, CustomAssetLoader{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(PrintOnLoad{}))
	for _ in 0 .. 2000 {
		a.update()
		if a.should_exit() != none {
			break
		}
	}
}
