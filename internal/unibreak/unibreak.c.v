// volery.internal.unibreak: line (UAX #14), word and grapheme (UAX #29)
// break opportunities with libunibreak (vendor/libunibreak, zlib licence).
// Like Bevy's default (no `complex_script_segmentation`), there are no
// dictionaries: Thai, Lao or Khmer words are not split.
// Only `text` may import this module (docs/modules.md allowlist).
//
// libunibreak is compiled by `v run tools/deps.vsh` into
// vendor/bin/libunibreak/<commit>/libunibreak.a (vendor/README.md). Keep the
// directory in step with `unibreak_lib` there.
module unibreak

#flag -I @DIR/../../vendor/libunibreak/src
#flag @DIR/../../vendor/bin/libunibreak/ff24f284/libunibreak.a

#include "linebreak.h"
#include "wordbreak.h"
#include "graphemebreak.h"

fn C.init_linebreak()
fn C.init_wordbreak()
fn C.init_graphemebreak()
fn C.set_linebreaks_utf8(s &u8, len uint, lang &char, brks &u8)
fn C.set_wordbreaks_utf8(s &u8, len uint, lang &char, brks &u8)
fn C.set_graphemebreaks_utf8(s &u8, len uint, lang &char, brks &u8)

// Line break values: entry `i` describes the position after byte `i`.
pub const line_must = u8(0) // a mandatory break (after a newline; at the end)
pub const line_allow = u8(1) // a break opportunity
pub const line_no = u8(2) // no break
pub const line_inside_char = u8(3) // inside a UTF-8 sequence
pub const line_indeterminate = u8(4) // last position of text not ending a line

// Word and grapheme break values.
pub const break_yes = u8(0)
pub const break_no = u8(1)
pub const break_inside_char = u8(2)

fn init() {
	C.init_linebreak()
	C.init_wordbreak()
	C.init_graphemebreak()
}

fn lang_ptr(lang string) &char {
	return if lang == '' { unsafe { nil } } else { &char(lang.str) }
}

// line_breaks returns one `line_*` value per byte of `text`. `lang` is a
// language tag tailoring the rules ('' for none).
pub fn line_breaks(text string, lang string) []u8 {
	mut out := []u8{len: text.len}
	if text.len > 0 {
		C.set_linebreaks_utf8(text.str, uint(text.len), lang_ptr(lang), out.data)
	}
	return out
}

// word_breaks returns one `break_*` value per byte of `text`.
pub fn word_breaks(text string, lang string) []u8 {
	mut out := []u8{len: text.len}
	if text.len > 0 {
		C.set_wordbreaks_utf8(text.str, uint(text.len), lang_ptr(lang), out.data)
	}
	return out
}

// grapheme_breaks returns one `break_*` value per byte of `text`.
pub fn grapheme_breaks(text string) []u8 {
	mut out := []u8{len: text.len}
	if text.len > 0 {
		C.set_graphemebreaks_utf8(text.str, uint(text.len), unsafe { nil }, out.data)
	}
	return out
}
