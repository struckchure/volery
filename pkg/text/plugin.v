module text

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.image

// TextPlugin registers `Font` assets and their loader, the font
// collection and the embedded default font, the glyph atlases and text
// pipeline, and the font registration and change detection systems, in
// that order in `PostUpdate` (Bevy's `TextPlugin`). Bevy's clipboard plugin
// and text editing are not part of it yet.
pub struct TextPlugin {}

// build registers the assets, resources and systems.
pub fn (p TextPlugin) build(mut a app.App) {
	if !a.world().contains_resource[asset.AssetServer]() {
		a.add_plugins(asset.AssetPlugin{})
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
	mut w := a.world_mut()
	mut fonts_ref := w.resource_mut[asset.Assets[Font]]()
	mut fonts := fonts_ref.bypass()
	id := default_font_handle().id
	fonts.insert(id, Font.from_bytes(default_font_data))
	// The default font is never referenced by a component handle when
	// `TextFont` uses the zero handle, so keep it loaded explicitly.
	fonts.pin(id) or { text_log.warn('cannot pin the default font: ${err.msg()}') }
}
