module text

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.clipboard
import volery.pkg.ecs
import volery.pkg.image

// TextPlugin registers `Font` assets and their loader, the font
// collection and the embedded default font, the glyph atlases and text
// pipeline, and the font registration and change detection systems, in
// that order in `PostUpdate`, then `ApplyTextEdits` for `EditableText` (Bevy's
// `TextPlugin`). It adds the `ClipboardPlugin` when missing, as Bevy does. `system_font_discovery` is Bevy's
// cargo feature of that name: installed fonts resolve by family name, generic
// families map to the system defaults and characters no loaded font has fall
// back to installed fonts (macOS so far).
pub struct TextPlugin {
pub:
	system_font_discovery bool
}

// build registers the assets, resources and systems.
pub fn (p TextPlugin) build(mut a app.App) {
	if !a.world().contains_resource[asset.AssetServer]() {
		a.add_plugins(asset.AssetPlugin{})
	}
	if !a.is_plugin_added[clipboard.ClipboardPlugin]() {
		a.add_plugins(clipboard.ClipboardPlugin{})
	}
	asset.init_asset[Font](mut a)
	asset.init_asset[image.Image](mut a)
	asset.register_loader[FontLoader, Font, FontLoaderSettings](mut a, FontLoader{})
	a.init_resource[FontCx]()
	a.init_resource[RemSize]()
	a.init_resource[FontAtlasSet]()
	a.init_resource[TextPipeline]()
	a.add_systems(app.post_update, ecs.system(LoadFontAssetsIntoFontCollection{}))
	a.add_systems(app.post_update, ecs.system(DetectTextNeedsRerender{}).after(ecs.system_set[LoadFontAssetsIntoFontCollection]()))
	a.add_systems(app.post_update, ecs.system(ApplyTextEdits{}).after(ecs.system_set[LoadFontAssetsIntoFontCollection]())
		.in_set(ecs.set(EditableTextSystems.apply)))
	mut w := a.world_mut()
	if p.system_font_discovery {
		mut cx_ref := w.resource_mut[FontCx]()
		mut cx := cx_ref.bypass()
		cx.enable_system_fonts()
	}
	mut fonts_ref := w.resource_mut[asset.Assets[Font]]()
	mut fonts := fonts_ref.bypass()
	id := default_font_handle().id
	fonts.insert(id, Font.from_bytes(default_font_data))
	// The default font is never referenced by a component handle when
	// `TextFont` uses the zero handle, so keep it loaded explicitly.
	fonts.pin(id) or { text_log.warn('cannot pin the default font: ${err.msg()}') }
}
