module text

import os
import volery.internal.coretext

// system_generic_families are the installed families each generic family maps
// to when system fonts are on, in order of preference (macOS defaults, as
// Fontique's; the first installed one is used).
const system_generic_families = {
	int(GenericFontFamily.serif):         ['Times', 'Times New Roman', 'New York', 'Georgia']
	int(GenericFontFamily.sans_serif):    ['Helvetica', 'Helvetica Neue', 'Arial']
	int(GenericFontFamily.cursive):       ['Apple Chancery', 'Snell Roundhand']
	int(GenericFontFamily.fantasy):       ['Papyrus', 'Herculanum']
	int(GenericFontFamily.monospace):     ['Menlo', 'Courier', 'Courier New']
	int(GenericFontFamily.system_ui):     ['Helvetica Neue', 'Helvetica']
	int(GenericFontFamily.ui_serif):      ['New York', 'Times', 'Times New Roman']
	int(GenericFontFamily.ui_sans_serif): ['Helvetica Neue', 'Helvetica']
	int(GenericFontFamily.ui_monospace):  ['SF Mono', 'Menlo']
	int(GenericFontFamily.ui_rounded):    ['SF Pro Rounded', 'Arial Rounded MT Bold']
	int(GenericFontFamily.emoji):         ['Apple Color Emoji']
	int(GenericFontFamily.math):          ['STIX Two Math']
}

// SystemFonts is the index of installed fonts (Bevy's `system_font_discovery`
// feature, which turns on Fontique's system collection). Families are read
// from disk only when text first names them, and fallback asks CoreText for a
// font that covers a character no loaded font has. Only macOS discovers fonts
// so far; elsewhere the index is empty.
struct SystemFonts {
mut:
	enabled  bool
	paths    map[string][]string // lower-case family -> font files
	data     map[string][]u8     // font file -> bytes, kept so faces survive a rebuild
	loaded   map[string]bool     // files registered since the last `clear`
	fallback map[string]string   // first character -> fallback file tried ('' when none)
}

// enable_system_fonts indexes the installed fonts and maps the generic
// families to their system defaults (unless already mapped). Family names in
// `TextFont` then resolve to installed fonts too.
pub fn (mut cx FontCx) enable_system_fonts() {
	if cx.system.enabled {
		return
	}
	cx.system.enabled = true
	for f in coretext.installed_fonts() {
		key := f.family.to_lower()
		mut ps := cx.system.paths[key] or { []string{} }
		if f.path !in ps {
			ps << f.path
		}
		cx.system.paths[key] = ps
	}
	for g, names in system_generic_families {
		if g in cx.generic_backup {
			continue
		}
		for name in names {
			if name.to_lower() in cx.system.paths {
				cx.generic_backup[g] = name
				break
			}
		}
	}
}

// system_fonts_enabled reports whether system fonts are on.
pub fn (cx &FontCx) system_fonts_enabled() bool {
	return cx.system.enabled
}

// has_system_family reports whether an installed family has that name.
pub fn (cx &FontCx) has_system_family(name string) bool {
	return name.to_lower() in cx.system.paths
}

// load_system_family registers an installed family's font files; it reports
// whether the family is registered afterwards.
pub fn (mut cx FontCx) load_system_family(name string) bool {
	if _ := cx.family_id(name) {
		return true
	}
	for path in cx.system.paths[name.to_lower()] or { return false } {
		cx.load_system_file(path, name)
	}
	if _ := cx.family_id(name) {
		return true
	}
	return false
}

// load_system_file registers every face of a font file. When none of its
// embedded family names is `family` (CoreText and the font's name table can
// disagree), the faces are registered under `family` as well.
fn (mut cx FontCx) load_system_file(path string, family string) {
	if cx.system.loaded[path] {
		return
	}
	cx.system.loaded[path] = true
	data := cx.system.data[path] or {
		bytes := os.read_bytes(path) or {
			text_log.warn('cannot read system font ${path}: ${err.msg()}')
			return
		}
		cx.system.data[path] = bytes
		bytes
	}
	cx.register_fonts(data)
	if family != '' && cx.family_id(family) == none {
		cx.register_fonts(data, family_name: family)
	}
}

// ensure_system_families loads the installed families a style names, and the
// system default of each generic family it names, before shaping.
fn (mut cx FontCx) ensure_system_families(names []FamilyName) {
	for n in names {
		match n {
			string {
				cx.load_system_family(n)
			}
			GenericFontFamily {
				if int(n) in cx.generic {
					continue
				}
				name := cx.generic_backup[int(n)] or { continue }
				if cx.load_system_family(name) {
					cx.set_generic_family(n, name) or {}
				}
			}
		}
	}
}

// system_fallback loads the first installed font CoreText offers for `s` (one
// grapheme, from `base`, the style's first family) that FreeType can open and
// that covers it, and reports whether a font was newly registered. Some Apple
// system fonts use outline formats FreeType cannot read, so the cascade is
// tried in order. Results are cached per first character.
fn (mut cx FontCx) system_fallback(s string, base string) bool {
	if !cx.system.enabled || s == '' {
		return false
	}
	key := s.runes()[0].str()
	if key in cx.system.fallback {
		return false
	}
	cx.system.fallback[key] = ''
	r := s.runes()[0]
	for f in coretext.fallback_fonts(s, base) {
		if cx.system.loaded[f.path] {
			// Already registered; select_face found it does not cover `s`.
			continue
		}
		before := cx.order.len
		cx.load_system_file(f.path, '')
		if cx.order[before..].any(it.glyph_index(r) != 0) {
			cx.system.fallback[key] = f.path
			return true
		}
	}
	return false
}
