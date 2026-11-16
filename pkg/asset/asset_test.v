module asset

import os
import time
import volery.pkg.app

// Asset tests (adapted from Bevy's `bevy_asset` lib.rs and path tests).

struct Text {
pub mut:
	text  string
	extra string
}

struct TextSettings {
	upper bool
}

struct TextLoader {}

fn (l &TextLoader) extensions() []string {
	return ['txt', 'cool.txt']
}

fn (l &TextLoader) load(bytes []u8, s &TextSettings, mut ctx LoadContext) !Text {
	t := bytes.bytestr()
	if t.starts_with('FAIL') {
		return error('bad text')
	}
	ctx.add_labeled_asset[Text]('Upper', Text{
		text: t.to_upper()
	})
	return Text{
		text: if s.upper { t.to_upper() } else { t }
	}
}

fn test_asset_path() {
	p := AssetPath.parse('embedded://a/b/c.scn.ron#Scene0')
	assert p.source == 'embedded'
	assert p.path == 'a/b/c.scn.ron'
	assert p.label == 'Scene0'
	assert p.extension() == 'scn.ron'
	assert p.str() == 'embedded://a/b/c.scn.ron#Scene0'
}

fn test_assets_storage() {
	mut a := Assets.new[Text]()
	h := a.add(Text{
		text: 'x'
	})
	assert a.get_handle(h)?.text == 'x'
	assert a.len() == 1
	a.remove(h.id)?
	assert !a.contains(h.id)
	h2 := a.add(Text{
		text: 'y'
	})
	assert h2.id.index.index == h.id.index.index
	assert h2.id.index.generation == h.id.index.generation + 1
	mut s := a.store
	kinds := s.take_events().map(it.kind)
	assert kinds == [.added, .unused, .removed, .added]
}

fn wait_loaded(mut a app.App, path string) {
	for _ in 0 .. 500 {
		a.update()
		w := a.world()
		if w.resource[AssetServer]().load_state(path) in [.loaded, .failed] {
			return
		}
		time.sleep(2 * time.millisecond)
	}
}

fn test_load_files() {
	dir := os.join_path(os.temp_dir(), 'volery_asset_test')
	os.rmdir_all(dir) or {}
	os.mkdir_all(dir)!
	os.write_file(os.join_path(dir, 'hello.txt'), 'hello')!
	os.write_file(os.join_path(dir, 'bad.txt'), 'FAIL')!
	os.write_file(os.join_path(dir, 'meta.txt'), 'meta')!
	os.write_file(os.join_path(dir, 'meta.txt.meta'), '(meta_format_version: "1.0", asset: Load(loader: "volery::asset::TextLoader", settings: (upper: true)))')!
	mut a := app.App.new()
	a.add_plugins(AssetPlugin{
		file_path: dir
	})
	init_asset[Text](mut a)
	register_loader[TextLoader, Text, TextSettings](mut a, TextLoader{})
	w := a.world()
	server := w.resource[AssetServer]()
	h := server.load[Text]('hello.txt')
	assert server.load[Text]('hello.txt') == h
	hm := server.load[Text]('meta.txt')
	hb := server.load[Text]('bad.txt')
	// Plain locals do not own asynchronous requests or independent labels.
	upper := server.load[Text]('hello.txt#Upper')
	server.pin(h.id)!
	server.pin(hm.id)!
	server.pin(hb.id)!
	server.pin(upper.id)!
	wait_loaded(mut a, 'hello.txt')
	wait_loaded(mut a, 'meta.txt')
	wait_loaded(mut a, 'bad.txt')
	assets := a.world().resource[Assets[Text]]()
	assert assets.get_handle(h)?.text == 'hello'
	assert assets.get_handle(hm)?.text == 'META'
	assert server.load_state('bad.txt') == .failed
	sub := server.get_handle[Text]('hello.txt#Upper')?
	assert assets.get_handle(sub)?.text == 'HELLO'
	// Embedded source.
	server.embed('e.txt', 'embedded!'.bytes())
	he := server.load[Text]('embedded://e.txt')
	server.pin(he.id)!
	wait_loaded(mut a, 'embedded://e.txt')
	assert assets.get_handle(he)?.text == 'embedded!'
}
