// volery.internal.harfbuzz: OpenType text shaping with HarfBuzz
// (vendor/harfbuzz, Old MIT licence). Bevy 0.20 shapes with HarfRust, a
// line-by-line Rust port of HarfBuzz, so this is the parity choice (D6).
// Only `text` may import this module (docs/modules.md allowlist).
//
// HarfBuzz's one-file build is compiled by `v run tools/deps.vsh` into
// vendor/bin/harfbuzz/<commit>/libharfbuzz.a (vendor/README.md). Keep the
// directory in step with `harfbuzz_lib` there.
//
// Threads: a `Font` may be shared for shaping once set up; a `Buffer` belongs
// to one thread. Ownership: a font reads its font bytes in place, so the
// caller keeps them alive (and unmoved) until `Font.free`.
module harfbuzz

#flag -I @DIR/../../vendor/harfbuzz/src
#flag @DIR/../../vendor/bin/harfbuzz/ed51d202/libharfbuzz.a
#flag darwin -lc++
#flag ios -lc++
#flag linux -lstdc++ -lpthread -lm
#flag windows -lstdc++

#include "hb.h"

@[typedef]
struct C.hb_blob_t {}

@[typedef]
struct C.hb_face_t {}

@[typedef]
struct C.hb_font_t {}

@[typedef]
struct C.hb_buffer_t {}

@[typedef]
struct C.hb_glyph_info_t {
	codepoint u32
	mask      u32
	cluster   u32
}

@[typedef]
struct C.hb_glyph_position_t {
	x_advance i32
	y_advance i32
	x_offset  i32
	y_offset  i32
}

@[typedef]
struct C.hb_feature_t {
	tag   u32
	value u32
	start u32
	end   u32
}

@[typedef]
struct C.hb_variation_t {
	tag   u32
	value f32
}

fn C.hb_blob_create(data &char, length u32, mode int, user_data voidptr, destroy voidptr) &C.hb_blob_t
fn C.hb_blob_destroy(blob &C.hb_blob_t)
fn C.hb_face_create(blob &C.hb_blob_t, index u32) &C.hb_face_t
fn C.hb_face_destroy(face &C.hb_face_t)
fn C.hb_face_get_glyph_count(face &C.hb_face_t) u32
fn C.hb_face_get_upem(face &C.hb_face_t) u32
fn C.hb_font_create(face &C.hb_face_t) &C.hb_font_t
fn C.hb_font_destroy(font &C.hb_font_t)
fn C.hb_font_set_scale(font &C.hb_font_t, x_scale int, y_scale int)
fn C.hb_font_set_variations(font &C.hb_font_t, variations &C.hb_variation_t, len u32)
fn C.hb_buffer_create() &C.hb_buffer_t
fn C.hb_buffer_destroy(buffer &C.hb_buffer_t)
fn C.hb_buffer_allocation_successful(buffer &C.hb_buffer_t) int
fn C.hb_buffer_clear_contents(buffer &C.hb_buffer_t)
fn C.hb_buffer_add_utf8(buffer &C.hb_buffer_t, text &char, text_length int, item_offset u32, item_length int)
fn C.hb_buffer_set_direction(buffer &C.hb_buffer_t, direction int)
fn C.hb_buffer_set_script(buffer &C.hb_buffer_t, script u32)
fn C.hb_buffer_set_language(buffer &C.hb_buffer_t, language voidptr)
fn C.hb_buffer_set_cluster_level(buffer &C.hb_buffer_t, level int)
fn C.hb_buffer_guess_segment_properties(buffer &C.hb_buffer_t)
fn C.hb_buffer_get_direction(buffer &C.hb_buffer_t) int
fn C.hb_buffer_get_length(buffer &C.hb_buffer_t) u32
fn C.hb_buffer_get_glyph_infos(buffer &C.hb_buffer_t, length &u32) &C.hb_glyph_info_t
fn C.hb_buffer_get_glyph_positions(buffer &C.hb_buffer_t, length &u32) &C.hb_glyph_position_t
fn C.hb_language_from_string(str &char, len int) voidptr
fn C.hb_shape(font &C.hb_font_t, buffer &C.hb_buffer_t, features &C.hb_feature_t, num_features u32)

const memory_mode_readonly = 1 // HB_MEMORY_MODE_READONLY

// Direction is a text direction; the values are HarfBuzz's.
pub enum Direction {
	invalid = 0 // let `shape` guess from the text
	ltr     = 4
	rtl     = 5
	ttb     = 6
	btt     = 7
}

// tag packs a four-character OpenType tag ('kern', 'wght', 'Arab').
pub fn tag(s string) u32 {
	mut t := u32(0)
	for i in 0 .. 4 {
		t = (t << 8) | u32(if i < s.len { s[i] } else { ` ` })
	}
	return t
}

// Feature turns an OpenType feature on (value 1), off (0) or to an
// alternate (n) over bytes `start..end` of the shaped text (the whole text
// by default).
pub struct Feature {
pub:
	tag   u32
	value u32 = 1
	start u32
	end   u32 = max_u32
}

// Variation sets a variable-font axis.
pub struct Variation {
pub:
	tag   u32
	value f32
}

// Font is a shaping font: one face of some font bytes at a scale.
pub struct Font {
mut:
	blob &C.hb_blob_t = unsafe { nil }
	face &C.hb_face_t = unsafe { nil }
	font &C.hb_font_t = unsafe { nil }
pub:
	upem        int
	glyph_count int
}

// new_font opens face `index` of `data` at a scale of its units per em, so
// positions come out in font units until `set_scale`. HarfBuzz reads
// `data` in place: keep it alive and unmoved until `free`.
pub fn new_font(data []u8, index int) !Font {
	if data.len == 0 {
		return error('harfbuzz: no font data')
	}
	blob := C.hb_blob_create(&char(data.data), u32(data.len), memory_mode_readonly, nil,
		nil)
	face := C.hb_face_create(blob, u32(index))
	count := int(C.hb_face_get_glyph_count(face))
	if count == 0 {
		C.hb_face_destroy(face)
		C.hb_blob_destroy(blob)
		return error('harfbuzz: no glyphs in face ${index}: not a font, or no such face')
	}
	upem := int(C.hb_face_get_upem(face))
	font := C.hb_font_create(face)
	C.hb_font_set_scale(font, upem, upem)
	return Font{
		blob:        blob
		face:        face
		font:        font
		upem:        upem
		glyph_count: count
	}
}

// free releases the font.
pub fn (mut f Font) free() {
	if !isnil(f.font) {
		C.hb_font_destroy(f.font)
		C.hb_face_destroy(f.face)
		C.hb_blob_destroy(f.blob)
		f.font = unsafe { nil }
		f.face = unsafe { nil }
		f.blob = unsafe { nil }
	}
}

// set_scale sets the units positions come out in: `scale` per em (e.g.
// font size × 64 for 26.6 fixed point).
pub fn (f Font) set_scale(scale int) {
	C.hb_font_set_scale(f.font, scale, scale)
}

// set_variations sets variable-font axes; axes not listed take defaults.
pub fn (f Font) set_variations(vars []Variation) {
	C.hb_font_set_variations(f.font, unsafe { &C.hb_variation_t(vars.data) }, u32(vars.len))
}

// Glyph is one shaped glyph. `cluster` is the byte offset in the text of
// the first character it came from; positions are in the font's scale.
pub struct Glyph {
pub:
	id        u32
	cluster   u32
	x_advance i32
	y_advance i32
	x_offset  i32
	y_offset  i32
}

// ShapeParams describe the run being shaped. `script` is an ISO 15924 tag
// (`tag('Arab')`, 0 to guess); `language` a BCP 47 tag ('' to guess).
@[params]
pub struct ShapeParams {
pub:
	direction Direction
	script    u32
	language  string
	features  []Feature
}

// Buffer is reusable shaping scratch.
pub struct Buffer {
mut:
	buf &C.hb_buffer_t = unsafe { nil }
}

// new_buffer creates a shaping buffer.
pub fn new_buffer() !Buffer {
	b := C.hb_buffer_create()
	if C.hb_buffer_allocation_successful(b) == 0 {
		return error('harfbuzz: out of memory')
	}
	// HB_BUFFER_CLUSTER_LEVEL_MONOTONE_CHARACTERS (1): clusters per
	// character, as Parley and HarfRust use.
	C.hb_buffer_set_cluster_level(b, 1)
	return Buffer{b}
}

// free releases the buffer.
pub fn (mut b Buffer) free() {
	if !isnil(b.buf) {
		C.hb_buffer_destroy(b.buf)
		b.buf = unsafe { nil }
	}
}

// shape shapes bytes `start..end` of `text` with `font`. The rest of `text`
// is context (Arabic joining across runs). Glyphs come back in visual order
// for the run's direction (reversed for RTL), as HarfBuzz returns them.
pub fn (mut b Buffer) shape(font Font, text string, start int, end int, p ShapeParams) ![]Glyph {
	if start < 0 || end < start || end > text.len {
		return error('harfbuzz: bad range ${start}..${end} of ${text.len} bytes')
	}
	C.hb_buffer_clear_contents(b.buf)
	C.hb_buffer_set_cluster_level(b.buf, 1)
	C.hb_buffer_add_utf8(b.buf, &char(text.str), text.len, u32(start), end - start)
	if p.direction != .invalid {
		C.hb_buffer_set_direction(b.buf, int(p.direction))
	}
	if p.script != 0 {
		C.hb_buffer_set_script(b.buf, p.script)
	}
	if p.language != '' {
		C.hb_buffer_set_language(b.buf, C.hb_language_from_string(&char(p.language.str),
			p.language.len))
	}
	C.hb_buffer_guess_segment_properties(b.buf)
	features := p.features.map(C.hb_feature_t{
		tag:   it.tag
		value: it.value
		start: it.start
		end:   it.end
	})
	C.hb_shape(font.font, b.buf, if features.len > 0 { features.data } else { nil }, u32(features.len))
	if C.hb_buffer_allocation_successful(b.buf) == 0 {
		return error('harfbuzz: out of memory while shaping')
	}
	mut n := u32(0)
	infos := C.hb_buffer_get_glyph_infos(b.buf, &n)
	pos := C.hb_buffer_get_glyph_positions(b.buf, &n)
	mut out := []Glyph{cap: int(n)}
	for i in 0 .. int(n) {
		info := unsafe { infos[i] }
		gp := unsafe { pos[i] }
		out << Glyph{
			id:        info.codepoint
			cluster:   info.cluster
			x_advance: gp.x_advance
			y_advance: gp.y_advance
			x_offset:  gp.x_offset
			y_offset:  gp.y_offset
		}
	}
	return out
}

// direction is the direction of the last shaped run (useful when guessed).
pub fn (b Buffer) direction() Direction {
	return unsafe { Direction(C.hb_buffer_get_direction(b.buf)) }
}
