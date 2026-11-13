// hot_asset_reloading is Bevy's `examples/asset/hot_asset_reloading.rs`,
// headless: a text asset is loaded with the watcher on; the example edits
// the file and prints the reloaded text. Also build with `v -live` to
// reload `@[live]` system code (V's built-in hot reload).
import os
import time
import volery.app
import volery.asset
import volery.ecs

struct Text {
	text string
}

struct TextLoader {}

struct NoSettings {}

fn (l &TextLoader) extensions() []string {
	return ['txt']
}

fn (l &TextLoader) load(bytes []u8, _ &NoSettings, mut _ asset.LoadContext) !Text {
	return Text{bytes.bytestr().trim_space()}
}

struct Watch {
	handle asset.Handle[Text]
mut:
	assets ecs.Res[asset.Assets[Text]]
	reader ecs.MessageReader[asset.AssetEvent[Text]]
}

@[live]
fn (mut s Watch) run() ! {
	for ev in s.reader.read() {
		if ev.kind in [.added, .modified] {
			t := s.assets.get().get(ev.id) or { continue }
			println('${ev.kind}: ${t.text}')
		}
	}
}

fn main() {
	dir := os.join_path(os.temp_dir(), 'volery_hot_reload_example')
	os.mkdir_all(dir)!
	path := os.join_path(dir, 'note.txt')
	os.write_file(path, 'first version')!
	mut a := app.App.new()
	a.add_plugins(app.TaskPoolPlugin{})
		.add_plugins(asset.AssetPlugin{
			file_path:         dir
			watch_for_changes: true
		})
	asset.init_asset[Text](mut a)
	asset.register_loader[TextLoader, Text, NoSettings](mut a, TextLoader{})
	server := a.world().resource[asset.AssetServer]()
	h := server.load[Text]('note.txt')
	a.add_systems(app.update, ecs.system(Watch{
		handle: h
	}))
	for _ in 0 .. 200 {
		a.update()
		time.sleep(5 * time.millisecond)
	}
	time.sleep(1100 * time.millisecond) // file systems with 1 s mtime resolution
	os.write_file(path, 'second version')!
	for _ in 0 .. 200 {
		a.update()
		time.sleep(5 * time.millisecond)
	}
}
