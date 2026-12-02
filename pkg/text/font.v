// Module text is Bevy 0.20's `bevy_text`: fonts, text components, shaping
// and line layout (Parley's model on FreeType, HarfBuzz, SheenBidi and
// libunibreak; decision Q1 in tasks/01-12-26-phase-08-text-and-ui-plan.md)
// and glyph atlases.
module text

import volery.pkg.asset
import volery.pkg.ecs

// default_font_data is Bevy's embedded default font, a subset of Fira Mono
// (OFL; assets/fonts/FiraMono-LICENSE), as Bevy's `default_font` feature.
pub const default_font_data = $embed_file('../../assets/fonts/FiraMono-subset.ttf').to_bytes()

// default_font_uuid is the id the default font is stored under. The
// default (zero) `Handle[Font]` resolves to it, as Bevy's
// `Handle::<Font>::default()` does.
pub const default_font_uuid = '6c4e8a3d-0b1f-4c62-9f3e-5a7d2b1c9e40'

// default_font_handle returns the handle of the embedded default font.
pub fn default_font_handle() asset.Handle[Font] {
	return asset.handle_from_uuid[Font](default_font_uuid)
}

// Font is the bytes of one font file (Bevy's `Font`). One `Font` is one
// file; every face in it is registered with the font collection. `alias`
// is set when the font is registered: `asset_id:<id>`, the family name a
// handle resolves to.
pub struct Font {
pub:
	data []u8
pub mut:
	alias string
}

// Font.from_bytes creates a font from the bytes of a TrueType, OpenType
// or collection file.
pub fn Font.from_bytes(data []u8) Font {
	return Font{
		data: data
	}
}

// FontLoaderSettings is the `.meta` settings shape of `FontLoader` (Bevy's
// is `()`).
pub struct FontLoaderSettings {}

// FontLoader loads `.ttf` and `.otf` files (Bevy's `FontLoader`).
pub struct FontLoader {}

// extensions lists the supported extensions.
pub fn (l &FontLoader) extensions() []string {
	return ['ttf', 'otf']
}

// load checks the file's signature and keeps its bytes (Bevy keeps the
// bytes unparsed; the signature check turns a wrong file into a load error
// instead of a font that never registers).
pub fn (l &FontLoader) load(bytes []u8, s &FontLoaderSettings, mut ctx asset.LoadContext) !Font {
	if !is_font_file(bytes) {
		return error('text: failed to parse font')
	}
	return Font.from_bytes(bytes)
}

// is_font_file reports whether `bytes` start with a TrueType, OpenType or
// font collection signature.
fn is_font_file(bytes []u8) bool {
	if bytes.len < 12 {
		return false
	}
	sig := (u32(bytes[0]) << 24) | (u32(bytes[1]) << 16) | (u32(bytes[2]) << 8) | u32(bytes[3])
	return sig in [u32(0x00010000), 0x4f54544f, 0x74727565, 0x74746366] // 1.0, OTTO, true, ttcf
}

// font_asset_key is the string form of a font id used in aliases and maps.
fn font_asset_key(id asset.AssetId[Font]) string {
	return if id.uuid != '' { id.uuid } else { id.index.to_bits().str() }
}

// resolve_font_id maps the default (zero) id to the default font's id.
fn resolve_font_id(id asset.AssetId[Font]) asset.AssetId[Font] {
	if id.uuid == '' && id.index.to_bits() == 0 {
		return default_font_handle().id
	}
	return id
}

// LoadFontAssetsIntoFontCollection registers new `Font` assets with the
// font collection, each under its embedded family name and under its
// `asset_id:<id>` alias, and marks changed every `TextFont` whose source
// can resolve to a new family. When a font was removed the collection is
// rebuilt from scratch, generic mappings are restored and every `TextFont`
// is marked changed (Bevy's `load_font_assets_into_font_collection`, which
// tracks fonts itself instead of reading asset events so that text laid out
// this frame sees fonts added this frame).
pub struct LoadFontAssetsIntoFontCollection {
mut:
	world  ecs.WorldAccess
	loaded map[string]asset.AssetId[Font]
}

// run registers and unregisters fonts.
pub fn (mut s LoadFontAssetsIntoFontCollection) run() ! {
	mut w := s.world.get_mut()
	if !w.contains_resource[asset.Assets[Font]]() || !w.contains_resource[FontCx]() {
		return
	}
	mut fonts_ref := w.resource_mut[asset.Assets[Font]]()
	mut fonts := fonts_ref.bypass()
	mut cx_ref := w.resource_mut[FontCx]()
	mut cx := cx_ref.bypass()
	ids := fonts.ids()
	mut removed := false
	for _, id in s.loaded {
		if !fonts.contains(id) {
			removed = true
			break
		}
	}
	mut new_ids := []asset.AssetId[Font]{}
	if removed {
		cx.clear()
		s.loaded = map[string]asset.AssetId[Font]{}
		for id in ids {
			s.loaded[font_asset_key(id)] = id
			new_ids << id
		}
	} else {
		for id in ids {
			key := font_asset_key(id)
			if key !in s.loaded {
				s.loaded[key] = id
				new_ids << id
			}
		}
	}
	if new_ids.len == 0 && !removed {
		return
	}
	mut new_families := []int{}
	mut new_keys := map[string]bool{}
	for id in new_ids {
		mut f := fonts.get_mut_untracked(id) or { continue }
		f.alias = 'asset_id:${font_asset_key(id)}'
		new_keys[font_asset_key(id)] = true
		new_families << cx.register_fonts(f.data)
		cx.register_fonts(f.data, family_name: f.alias)
	}
	if removed {
		cx.restore_generic_families()
		cx.drop_stale_faces()
	}
	tf_id := w.register_component[TextFont]()
	for e in w.entities_with_id(tf_id) {
		tf := w.get[TextFont](e) or { continue }
		if removed || source_uses_new_font(tf.font, cx, new_keys, new_families) {
			if mut m := w.get_mut[TextFont](e) {
				m.set_changed()
			}
		}
	}
}

fn source_uses_new_font(source FontSource, cx &FontCx, new_keys map[string]bool, new_families []int) bool {
	for src in source.flatten() {
		match src {
			asset.Handle[Font] {
				if font_asset_key(resolve_font_id(src.id)) in new_keys {
					return true
				}
			}
			FontFamilyName {
				if id := cx.family_id(src.name) {
					if id in new_families {
						return true
					}
				}
			}
			FontFamilies {
				for id in cx.family_ids(parse_css_families(src.source)) {
					if id in new_families {
						return true
					}
				}
			}
			GenericFontFamily {
				for id in cx.generic_families(src) {
					if id in new_families {
						return true
					}
				}
			}
			FontSourceList {}
		}
	}
	return false
}
