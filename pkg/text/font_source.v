module text

import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.log as vlog

const text_log = vlog.target('volery.text')

// GenericFontFamily is a CSS generic family (Bevy's `GenericFontFamily`).
// Without system fonts a generic family resolves only when it was mapped
// with `FontCx.set_generic_family`; with them it maps to the system default.
pub enum GenericFontFamily as u8 {
	serif
	sans_serif
	cursive
	fantasy
	monospace
	system_ui
	ui_serif
	ui_sans_serif
	ui_monospace
	ui_rounded
	emoji
	math
	fang_song
}

// css_name returns the CSS keyword of the family.
pub fn (g GenericFontFamily) css_name() string {
	return match g {
		.serif { 'serif' }
		.sans_serif { 'sans-serif' }
		.cursive { 'cursive' }
		.fantasy { 'fantasy' }
		.monospace { 'monospace' }
		.system_ui { 'system-ui' }
		.ui_serif { 'ui-serif' }
		.ui_sans_serif { 'ui-sans-serif' }
		.ui_monospace { 'ui-monospace' }
		.ui_rounded { 'ui-rounded' }
		.emoji { 'emoji' }
		.math { 'math' }
		.fang_song { 'fangsong' }
	}
}

// generic_from_css parses a CSS generic family keyword.
pub fn generic_from_css(name string) ?GenericFontFamily {
	return match name.to_lower() {
		'serif' { .serif }
		'sans-serif' { .sans_serif }
		'cursive' { .cursive }
		'fantasy' { .fantasy }
		'monospace' { .monospace }
		'system-ui' { .system_ui }
		'ui-serif' { .ui_serif }
		'ui-sans-serif' { .ui_sans_serif }
		'ui-monospace' { .ui_monospace }
		'ui-rounded' { .ui_rounded }
		'emoji' { .emoji }
		'math' { .math }
		'fangsong' { .fang_song }
		else { none }
	}
}

// FontFamilyName names one family (Bevy's `FontSource::Family`).
pub struct FontFamilyName {
pub:
	name string
}

// FontFamilies is a CSS `font-family` list such as `"Fira Sans", serif`
// (Bevy's `FontSource::Families`).
pub struct FontFamilies {
pub:
	source string
}

// FontSourceList is a list of sources tried in order (Bevy's
// `FontSource::List`); lists may nest.
pub struct FontSourceList {
pub:
	sources []FontSource
}

// FontSource says where a span's font comes from (Bevy's `FontSource`): a
// `Font` asset, a family name, a CSS family list, a list of sources or a
// generic family. Build one with `font`, `family`, `families`,
// `font_list` or `generic_family`.
pub type FontSource = FontFamilies
	| FontFamilyName
	| FontSourceList
	| GenericFontFamily
	| asset.Handle[Font]

// font returns a source for a `Font` asset.
pub fn font(handle asset.Handle[Font]) FontSource {
	return FontSource(handle)
}

// family returns a source for the family `name`.
pub fn family(name string) FontSource {
	return FontSource(FontFamilyName{name})
}

// families returns a source for a CSS family list.
pub fn families(source string) FontSource {
	return FontSource(FontFamilies{source})
}

// font_list returns a source trying `sources` in order.
pub fn font_list(sources []FontSource) FontSource {
	return FontSource(FontSourceList{sources})
}

// generic_family returns a source for a generic family.
pub fn generic_family(g GenericFontFamily) FontSource {
	return FontSource(g)
}

// flatten returns the non-list sources in order, expanding nested lists
// (Bevy's `FontSource::flatten`).
pub fn (s FontSource) flatten() []FontSource {
	mut out := []FontSource{}
	s.flatten_into(mut out)
	return out
}

fn (s FontSource) flatten_into(mut out []FontSource) {
	if s is FontSourceList {
		for inner in s.sources {
			inner.flatten_into(mut out)
		}
	} else {
		out << s
	}
}

// is_list_like reports whether the source names several families.
pub fn (s FontSource) is_list_like() bool {
	return s is FontFamilies || s is FontSourceList
}

// is_recursive reports whether a list holds list-like sources.
pub fn (s FontSource) is_recursive() bool {
	if s is FontSourceList {
		return s.sources.any(it.is_list_like())
	}
	return false
}

// FamilyName is one resolved family: a name to look up in the collection
// or a generic family (Parley's `FontFamilyName`).
pub type FamilyName = GenericFontFamily | string

// resolve_font_family resolves the source to an ordered family list
// (Bevy's `FontSource::resolve_font_family`; Parley's `FontFamily::Single`
// is a list of one). A handle resolves to its font's alias and fails with
// `no_such_font` while the font is not loaded.
pub fn (s FontSource) resolve_font_family(fonts &asset.Assets[Font]) ![]FamilyName {
	mut out := []FamilyName{}
	for src in s.flatten() {
		match src {
			asset.Handle[Font] {
				f := fonts.get(resolve_font_id(src.id)) or {
					return text_error(.no_such_font, '')
				}
				out << FamilyName(f.alias)
			}
			FontFamilyName {
				out << FamilyName(src.name)
			}
			FontFamilies {
				out << parse_css_families(src.source)
			}
			GenericFontFamily {
				out << FamilyName(src)
			}
			FontSourceList {}
		}
	}
	return out
}

// parse_css_families parses a CSS `font-family` list: comma-separated
// names, quoted or not, and generic keywords.
pub fn parse_css_families(source string) []FamilyName {
	mut out := []FamilyName{}
	for part in source.split(',') {
		mut name := part.trim_space()
		if name.len >= 2 && ((name[0] == `"` && name[name.len - 1] == `"`)
			|| (name[0] == `'` && name[name.len - 1] == `'`)) {
			out << FamilyName(name[1..name.len - 1])
			continue
		}
		if name == '' {
			continue
		}
		if g := generic_from_css(name) {
			out << FamilyName(g)
		} else {
			// Unquoted names collapse inner whitespace, as CSS does.
			out << FamilyName(name.fields().join(' '))
		}
	}
	return out
}

// component_reference marks FontSource as an `ecs.ComponentReference` (the
// interface only declares this never-called marker; see its doc).
pub fn (_ FontSource) component_reference() {}

// component_claim claims every font handle in the source, so a `TextFont`
// keeps its fonts loaded (the ECS visitor does not look inside sum types).
pub fn (s FontSource) component_claim(mut world ecs.DeferredWorld) ?ecs.ComponentClaim {
	mut claims := []ecs.ComponentClaim{}
	for src in s.flatten() {
		if src is asset.Handle[Font] {
			// Call the handle's own method: on the smart-cast value V picks
			// the sum type's method of the same name.
			h := asset.Handle[Font]{
				id: src.id
			}
			if c := h.component_claim(mut world) {
				claims << c
			}
		}
	}
	if claims.len == 0 {
		return none
	}
	if claims.len == 1 {
		return claims[0]
	}
	return ecs.ComponentClaim{
		source_type: claims[0].source_type
		release:     fn [claims] () {
			for c in claims {
				c.release()
			}
		}
	}
}
