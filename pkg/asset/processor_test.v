module asset

import os
import time
import volery.pkg.app
import volery.pkg.reflect

// Bevy's `examples/asset/processing`, as a test: text assets, a "cool text"
// RON format whose loader reads other assets directly, a transformer that
// appends text and a saver that writes plain text.

struct PText {
pub mut:
	text string
}

struct PTextSettings {
pub mut:
	text_override ?string
}

struct PTextLoader {}

fn (l &PTextLoader) extensions() []string {
	return ['txt']
}

fn (l &PTextLoader) load(bytes []u8, s &PTextSettings, mut _ LoadContext) !PText {
	if t := s.text_override {
		return PText{t}
	}
	return PText{bytes.bytestr()}
}

struct CoolText {
pub mut:
	text string
}

struct CoolTextLoaderSettings {}

struct CoolTextLoader {}

fn (l &CoolTextLoader) extensions() []string {
	return ['cool.ron']
}

fn (l &CoolTextLoader) load(bytes []u8, _ &CoolTextLoaderSettings, mut ctx LoadContext) !CoolText {
	v := reflect.parse_ron(bytes.bytestr())!
	mut text := (v.field('text') or { return error('missing text') }).text
	if emb := v.field('embedded_dependencies') {
		for p in emb.items {
			loaded := ctx.load_value[PText](p.text)!
			text += loaded.text
		}
	}
	if ws := v.field('dependencies_with_settings') {
		for pair in ws.items {
			path := pair.items[0].text
			over := reflect.from_value[PTextSettings](pair.items[1])!
			loaded := ctx.load_value_with_settings[PText, PTextSettings](path, fn [over] (mut s PTextSettings) {
				s.text_override = over.text_override
			})!
			text += loaded.text
		}
	}
	return CoolText{text}
}

struct CoolTextTransformerSettings {
pub mut:
	appended string
}

struct CoolTextTransformer {}

fn (t &CoolTextTransformer) transform(asset TransformedAsset[CoolText], s &CoolTextTransformerSettings) !TransformedAsset[CoolText] {
	mut out := asset
	out.value.text += s.appended
	return out
}

struct CoolTextSaverSettings {}

struct CoolTextSaver {}

fn (s &CoolTextSaver) save(asset &CoolText, _ &CoolTextSaverSettings, _ AssetPath) !SaveOutput {
	settings := PTextSettings{}
	return SaveOutput{
		bytes:           asset.text.bytes()
		loader:          reflect.type_path[PTextLoader]()
		loader_settings: reflect.to_value(&settings)
	}
}

const files = {
	'a.cool.ron':      '(\n    text: "a",\n    dependencies: [\n        "foo/b.cool.ron",\n        "foo/c.cool.ron",\n    ],\n    embedded_dependencies: [],\n    dependencies_with_settings: [],\n)\n'
	'a.cool.ron.meta': '(\n    meta_format_version: "1.0",\n    asset: Process(\n        processor: "LoadTransformAndSave<CoolTextLoader, CoolTextTransformer, CoolTextSaver>",\n        settings: (\n            loader_settings: (),\n            transformer_settings: (\n                appended: "X",\n            ),\n            saver_settings: (),\n        ),\n    ),\n)'
	'foo/b.cool.ron':  '(\n    text: "b",\n    dependencies: [],\n    embedded_dependencies: [],\n    dependencies_with_settings: [],\n)\n'
	'foo/c.cool.ron':  '(\n    text: "c",\n    dependencies: [],\n    embedded_dependencies: ["a.cool.ron", "foo/b.cool.ron"],\n    dependencies_with_settings: [],\n)\n'
	'd.cool.ron':      '(\n    text: "d",\n    dependencies: [\n    ],\n    embedded_dependencies: [\n        "foo/c.cool.ron",\n        "embedded://asset_processing/e.txt"\n    ],\n    dependencies_with_settings: [\n        ("embedded://asset_processing/e.txt", (text_override: Some("E"))),\n    ],\n)\n'
}

fn processing_app(root string) &app.App {
	mut a := app.App.new()
	a.add_plugins(AssetPlugin{
		mode:                .processed
		file_path:           os.join_path(root, 'assets')
		processed_file_path: os.join_path(root, 'imported_assets', 'Default')
	})
	init_asset[PText](mut a)
	init_asset[CoolText](mut a)
	register_loader[CoolTextLoader, CoolText, CoolTextLoaderSettings](mut a, CoolTextLoader{})
	register_loader[PTextLoader, PText, PTextSettings](mut a, PTextLoader{})
	register_load_transform_and_save[CoolTextLoader, CoolTextLoaderSettings, CoolText, CoolTextTransformer, CoolTextTransformerSettings, CoolText, CoolTextSaver, CoolTextSaverSettings](mut a,
		CoolTextLoader{}, CoolTextTransformer{}, CoolTextSaver{})
	set_default_processor(mut a, 'LoadTransformAndSave<CoolTextLoader, CoolTextTransformer, CoolTextSaver>',
		'cool.ron')
	a.world().resource[AssetServer]().embed('asset_processing/e.txt', 'e'.bytes())
	return a
}

fn processed_text(root string, path string) string {
	return os.read_file(os.join_path(root, 'imported_assets', 'Default', path)) or { '<missing>' }
}

fn test_processing() {
	root := os.join_path(os.temp_dir(), 'volery_processing_${os.getpid()}')
	os.rmdir_all(root) or {}
	defer {
		os.rmdir_all(root) or {}
	}
	for path, text in files {
		full := os.join_path(root, 'assets', path)
		os.mkdir_all(os.dir(full))!
		os.write_file(full, text)!
	}
	mut a := processing_app(root)
	mut p := processor_of(mut a)?
	p.process_all()
	// Bevy's documented output of the example.
	assert processed_text(root, 'a.cool.ron') == 'aX'
	assert processed_text(root, 'foo/b.cool.ron') == 'b'
	assert processed_text(root, 'foo/c.cool.ron') == 'caXb'
	assert processed_text(root, 'd.cool.ron') == 'dcaXbeE'
	for path in ['a.cool.ron', 'foo/b.cool.ron', 'foo/c.cool.ron', 'd.cool.ron'] {
		assert p.result(path)? == .processed, path
	}
	// The processed meta loads the text with the text loader and records
	// what the processor read.
	m := AssetMeta.parse(processed_text(root, 'foo/c.cool.ron.meta'))!
	assert m.action == .load && m.loader == reflect.type_path[PTextLoader]()
	info := m.processed_info?
	assert info.process_dependencies.map(it.path) == ['a.cool.ron', 'foo/b.cool.ron']
	assert os.read_file(os.join_path(root, 'imported_assets', 'log'))!.contains('Begin a.cool.ron\nEnd a.cool.ron')

	// A second run skips everything.
	mut a2 := processing_app(root)
	mut p2 := processor_of(mut a2)?
	p2.process_all()
	for path in ['a.cool.ron', 'foo/b.cool.ron', 'foo/c.cool.ron', 'd.cool.ron'] {
		assert p2.result(path)? == .skipped_not_changed, path
	}

	// Editing b reprocesses b and what read it (c, then d); a is skipped.
	os.write_file(os.join_path(root, 'assets', 'foo/b.cool.ron'), files['foo/b.cool.ron'].replace('"b"',
		'"B"'))!
	mut a3 := processing_app(root)
	mut p3 := processor_of(mut a3)?
	p3.process_all()
	assert p3.result('a.cool.ron')? == .skipped_not_changed
	assert p3.result('foo/b.cool.ron')? == .processed
	assert p3.result('foo/c.cool.ron')? == .processed
	assert p3.result('d.cool.ron')? == .processed
	assert processed_text(root, 'd.cool.ron') == 'dcaXBeE'

	// An interrupted run (Begin without End) reprocesses that asset.
	os.write_file(os.join_path(root, 'imported_assets', 'log'), 'Begin a.cool.ron\n')!
	mut a4 := processing_app(root)
	mut p4 := processor_of(mut a4)?
	p4.process_all()
	assert p4.result('a.cool.ron')? == .processed
	assert p4.result('foo/b.cool.ron')? == .skipped_not_changed

	// The server reads the processed assets once processing is done.
	mut a5 := processing_app(root)
	server := a5.world().resource[AssetServer]()
	h := server.load[PText]('d.cool.ron')
	server.pin(h.id)!
	for _ in 0 .. 1000 {
		a5.update()
		if server.load_state('d.cool.ron') in [.loaded, .failed] {
			break
		}
		time.sleep(2 * time.millisecond)
	}
	assert a5.world().resource[Assets[PText]]().get_handle(h)?.text == 'dcaXBeE'
	a5.shutdown()

	// Watching: an edit to b reprocesses b, c (reads b) and d (reads c).
	mut a6 := processing_app(root)
	mut p6 := processor_of(mut a6)?
	p6.watch = true
	p6.process_all()
	b_path := os.join_path(root, 'assets', 'foo/b.cool.ron')
	os.write_file(b_path, files['foo/b.cool.ron'])!
	later := time.now().unix() + 10
	os.utime(b_path, later, later)!
	p6.reprocess_changed()
	assert p6.result('a.cool.ron')? == .skipped_not_changed
	for path in ['foo/b.cool.ron', 'foo/c.cool.ron', 'd.cool.ron'] {
		assert p6.result(path)? == .processed, path
	}
	assert processed_text(root, 'd.cool.ron') == 'dcaXbeE'
}
