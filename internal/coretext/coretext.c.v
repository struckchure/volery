// volery.internal.coretext: installed font discovery and per-character font
// fallback through Apple's CoreText. On other systems the functions report no
// fonts (fontconfig and DirectWrite are owed, see the non-macOS todo).
// Only `text` may import this module (docs/modules.md allowlist).
module coretext

#flag -I @DIR
#flag @DIR/volery_coretext.o
#flag darwin -framework CoreText -framework CoreFoundation
#flag ios -framework CoreText -framework CoreFoundation

#include "volery_coretext.h"

fn C.volery_ct_list_fonts(cb voidptr, ud voidptr) int
fn C.volery_ct_fallbacks(utf8 &u8, len int, base_family &char, cb voidptr, ud voidptr) int

// FontFile is one installed font face: its family name and the file holding it.
pub struct FontFile {
pub:
	family string
	path   string
}

struct Collector {
mut:
	files []FontFile
}

fn collect(ud voidptr, family &char, path &char) {
	mut c := unsafe { &Collector(ud) }
	c.files << FontFile{
		family: unsafe { cstring_to_vstring(family) }
		path:   unsafe { cstring_to_vstring(path) }
	}
}

// collect_cb is `collect` as a `void*`. V drops `voidptr(collect)` in a call
// argument and passes `collect` itself, whose `char*` parameters don't match
// the header's `const char*` callback type (an error under emscripten's clang).
fn collect_cb() voidptr {
	cb := voidptr(collect)
	return cb
}

// installed_fonts lists every installed font face (CoreText's available fonts).
pub fn installed_fonts() []FontFile {
	mut c := &Collector{}
	C.volery_ct_list_fonts(collect_cb(), voidptr(c))
	return c.files
}

// fallback_fonts lists the installed fonts that cover all of `s` (one
// grapheme), best first: CoreText's pick from family `base` ('' for the system UI
// font), then that font's cascade list. Paths are unique.
pub fn fallback_fonts(s string, base string) []FontFile {
	mut c := &Collector{}
	C.volery_ct_fallbacks(s.str, s.len, &char(base.str), collect_cb(), voidptr(c))
	mut out := []FontFile{}
	for f in c.files {
		if !out.any(it.path == f.path) {
			out << f
		}
	}
	return out
}
