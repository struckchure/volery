// asset_processing (Bevy's `examples/asset/processing/asset_processing.rs`,
// headless): a custom loader, transformer and saver, and the
// `LoadTransformAndSave` processor made from them. In processed mode the
// processor turns each `.cool.ron` file of `assets/` into plain text (with
// the embedded dependencies inlined and, for `a`, the text its `.meta`
// appends), writes it and its `.meta`, and the server loads the processed
// text with `TextLoader`. A second run skips the unchanged assets.
//
// Not in Bevy: the processed assets go to `volery_imported_assets/` in the
// temporary directory, not the examples folder; the example exits once all
// five texts are loaded, unless run with `--watch`, which keeps it running
// and reprocesses edited source assets.
import os
import time
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.reflect

fn main() {
	watch := '--watch' in os.args
	imported := os.join_path(os.temp_dir(), 'volery_imported_assets')
	mut a := app.App.new()
	a.add_plugins(app.TaskPoolPlugin{})
		.add_plugins(asset.AssetPlugin{
			mode:                .processed
			file_path:           'examples/asset/processing/assets'
			processed_file_path: os.join_path(imported, 'Default')
			watch_for_changes:   watch
		})
	text_plugin(mut a)
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(PrintText{
			exit_when_loaded: !watch
		}))
	println('Processed assets go to ${imported}')
	frames := if watch { 1_000_000 } else { 3000 }
	for _ in 0 .. frames {
		a.update()
		if a.should_exit() != none {
			break
		}
		time.sleep(16 * time.millisecond)
	}
	a.shutdown()
}

// text_plugin is Bevy's `TextPlugin`: the `CoolText` and `Text` assets,
// their loaders, and the processor, the default one for `.cool.ron`.
fn text_plugin(mut a app.App) {
	a.world().resource[asset.AssetServer]().embed('asset_processing/e.txt', $embed_file('e.txt').to_bytes())
	asset.init_asset[CoolText](mut a)
	asset.init_asset[Text](mut a)
	asset.register_loader[CoolTextLoader, CoolText, NoSettings](mut a, CoolTextLoader{})
	asset.register_loader[TextLoader, Text, TextSettings](mut a, TextLoader{})
	asset.register_load_transform_and_save[CoolTextLoader, NoSettings, CoolText, CoolTextTransformer, CoolTextTransformerSettings, CoolText, CoolTextSaver, NoSettings](mut a,
		CoolTextLoader{}, CoolTextTransformer{}, CoolTextSaver{})
	asset.set_default_processor(mut a, 'LoadTransformAndSave<CoolTextLoader, CoolTextTransformer, CoolTextSaver>',
		'cool.ron')
}

struct NoSettings {}

// Text is a plain text file.
struct Text {
	text string
}

struct TextLoader {}

struct TextSettings {
pub mut:
	text_override ?string
}

fn (l &TextLoader) extensions() []string {
	return ['txt']
}

fn (l &TextLoader) load(bytes []u8, settings &TextSettings, mut _ asset.LoadContext) !Text {
	if t := settings.text_override {
		return Text{t}
	}
	return Text{bytes.bytestr()}
}

// CoolText is a RON text format with dependencies, embedded dependencies
// (whose text is appended) and embedded dependencies with loader settings.
struct CoolText {
mut:
	text         string
	dependencies []asset.Handle[Text]
}

struct CoolTextLoader {}

fn (l &CoolTextLoader) extensions() []string {
	return ['cool.ron']
}

fn (l &CoolTextLoader) load(bytes []u8, _ &NoSettings, mut ctx asset.LoadContext) !CoolText {
	ron := reflect.parse_ron(bytes.bytestr())!
	mut text := (ron.field('text') or { return error('missing field `text`') }).text
	if embedded := ron.field('embedded_dependencies') {
		for p in embedded.items {
			text += ctx.load_value[Text](p.text)!.text
		}
	}
	if with_settings := ron.field('dependencies_with_settings') {
		for pair in with_settings.items {
			over := reflect.from_value[TextSettings](pair.items[1])!
			loaded := ctx.load_value_with_settings[Text, TextSettings](pair.items[0].text,
				fn [over] (mut s TextSettings) {
					s.text_override = over.text_override
				})!
			text += loaded.text
		}
	}
	mut deps := []asset.Handle[Text]{}
	if d := ron.field('dependencies') {
		for p in d.items {
			deps << ctx.load[Text](p.text)
		}
	}
	return CoolText{text, deps}
}

struct CoolTextTransformer {}

struct CoolTextTransformerSettings {
pub mut:
	appended string
}

fn (t &CoolTextTransformer) transform(a asset.TransformedAsset[CoolText], settings &CoolTextTransformerSettings) !asset.TransformedAsset[CoolText] {
	mut out := a
	out.value.text += settings.appended
	return out
}

// CoolTextSaver writes the text as plain text, loaded with `TextLoader`.
struct CoolTextSaver {}

fn (s &CoolTextSaver) save(a &CoolText, _ &NoSettings, _ asset.AssetPath) !asset.SaveOutput {
	settings := TextSettings{}
	return asset.SaveOutput{
		bytes:           a.text.bytes()
		loader:          reflect.type_path[TextLoader]()
		loader_settings: reflect.to_value(&settings)
	}
}

struct TextAssets {
	a asset.Handle[Text]
	b asset.Handle[Text]
	c asset.Handle[Text]
	d asset.Handle[Text]
	e asset.Handle[Text]
}

struct Setup {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
}

fn (mut s Setup) run() ! {
	// The processed forms of the `.cool.ron` files, loaded as text.
	server := s.server.get()
	s.commands.insert_resource(TextAssets{
		a: server.load[Text]('a.cool.ron')
		b: server.load[Text]('foo/b.cool.ron')
		c: server.load[Text]('foo/c.cool.ron')
		d: server.load[Text]('d.cool.ron')
		e: server.load[Text]('embedded://asset_processing/e.txt')
	})
}

struct PrintText {
	exit_when_loaded bool
mut:
	handles ecs.Res[TextAssets]
	texts   ecs.Res[asset.Assets[Text]]
	events  ecs.MessageReader[asset.AssetEvent[Text]]
	exits   ecs.MessageWriter[app.AppExit]
}

// show prints like Bevy's `{:?}`. It takes the lookup's result: on the
// pinned V a plain function calling `Assets[Text].get` emits the call
// without its module prefix.
fn show(text ?&Text) string {
	t := text or { return 'None' }
	return 'Some(Text("${t.text}"))'
}

fn (mut s PrintText) run() ! {
	if s.events.read().len == 0 {
		return
	}
	h := s.handles.get()
	texts := s.texts.get()
	println('Current Values:')
	println('  a: ${show(texts.get(h.a.id))}')
	println('  b: ${show(texts.get(h.b.id))}')
	println('  c: ${show(texts.get(h.c.id))}')
	println('  d: ${show(texts.get(h.d.id))}')
	println('  e: ${show(texts.get(h.e.id))}')
	println('(You can modify source assets and their .meta files to hot-reload changes!)')
	println('')
	mut loaded := 0
	for handle in [h.a, h.b, h.c, h.d, h.e] {
		if _ := texts.get(handle.id) {
			loaded++
		}
	}
	if s.exit_when_loaded && loaded == 5 {
		s.exits.write(app.AppExit.success())
	}
}
