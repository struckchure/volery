// volery.internal.freetype: font loading and glyph rasterising with FreeType
// (vendor/freetype, FreeType License or GPLv2; we use the FTL).
// Only `text` may import this module (docs/modules.md allowlist).
//
// The C side is FreeType's own sources plus volery_freetype.c, compiled by
// `v run tools/deps.vsh` into vendor/bin/freetype/<commit>/libfreetype.a
// (vendor/README.md). Keep the directory in step with `freetype_lib` there.
//
// Threads: a `Library` and its faces belong to one thread at a time.
// Ownership: a face reads its font bytes in place, so the caller keeps them
// alive (and unmoved) until `Face.free`.
module freetype

#flag -I @DIR
#flag @DIR/../../vendor/bin/freetype/37515cf5/libfreetype.a

#include "volery_freetype.h"

@[typedef]
struct C.volery_ft_face_info {
	num_faces           i32
	num_glyphs          i32
	units_per_em        i32
	ascender            i32
	descender           i32
	height              i32
	underline_position  i32
	underline_thickness i32
	strikeout_position  i32
	strikeout_size      i32
	weight              i32
	width               i32
	italic              i32
	scalable            i32
	color               i32
	num_axes            i32
	family              &char
	style               &char
}

@[typedef]
struct C.volery_ft_axis {
	tag     u32
	minimum f32
	def     f32
	maximum f32
}

@[typedef]
struct C.volery_ft_glyph {
	width     i32
	rows      i32
	pitch     i32
	left      i32
	top       i32
	bgra      i32
	buffer    &u8
	advance_x f32
}

fn C.volery_ft_library_new() voidptr
fn C.volery_ft_library_free(lib voidptr)
fn C.volery_ft_face_new(lib voidptr, data &u8, len i64, index i32, error &i32) voidptr
fn C.volery_ft_face_free(face voidptr)
fn C.volery_ft_face_info_get(face voidptr, out &C.volery_ft_face_info)
fn C.volery_ft_glyph_index(face voidptr, codepoint u32) u32
fn C.volery_ft_axes(face voidptr, out &C.volery_ft_axis, cap i32) i32
fn C.volery_ft_set_variations(face voidptr, coords &f32, n i32) i32
fn C.volery_ft_render(face voidptr, glyph u32, size_px f32, hinting i32, out &C.volery_ft_glyph) i32

// Library is a FreeType library instance.
pub struct Library {
mut:
	ptr voidptr
}

// new_library creates a FreeType library instance.
pub fn new_library() !Library {
	p := C.volery_ft_library_new()
	if isnil(p) {
		return error('freetype: FT_Init_FreeType failed')
	}
	return Library{p}
}

// free releases the library and every face still open in it.
pub fn (mut l Library) free() {
	C.volery_ft_library_free(l.ptr)
	l.ptr = unsafe { nil }
}

// Face is one font face open in a `Library`.
pub struct Face {
mut:
	ptr voidptr
}

// FaceInfo is a face's names and metrics; metrics are in font units.
pub struct FaceInfo {
pub:
	num_faces           int
	num_glyphs          int
	units_per_em        int
	ascender            int
	descender           int // negative below the baseline
	height              int // line spacing
	underline_position  int
	underline_thickness int
	strikeout_position  int // 0 without an OS/2 table
	strikeout_size      int
	weight              int // OS/2 weight class, 400 when absent
	width               int // OS/2 width class 1..9, 5 when absent
	italic              bool
	scalable            bool
	color               bool // has colour glyphs
	num_axes            int  // variation axes; 0 for a static font
	family              string
	style               string
}

// Axis is a variation axis of a variable font.
pub struct Axis {
pub:
	tag     u32 // OpenType tag, big-endian packed ('wght' = 0x77676874)
	minimum f32
	default f32
	maximum f32
}

// Glyph is a rasterised glyph: `width * rows` pixels, one coverage byte
// each, or four premultiplied BGRA bytes for a colour glyph, top row first.
pub struct Glyph {
pub:
	width     int
	rows      int
	left      int // bearing right of the pen, pixels
	top       int // bearing above the baseline, pixels
	bgra      bool
	advance_x f32
	pixels    []u8
}

// Hinting chooses outline hinting for `Face.render`.
pub enum Hinting {
	none
	light
}

// open_face opens face `index` of `data`. FreeType reads `data` in place:
// it must stay alive and unmoved until the face is freed.
pub fn (l Library) open_face(data []u8, index int) !Face {
	if data.len == 0 {
		return error('freetype: no font data')
	}
	mut code := i32(0)
	p := C.volery_ft_face_new(l.ptr, data.data, i64(data.len), i32(index), &code)
	if isnil(p) {
		return error('freetype: cannot open face ${index}: error ${code}')
	}
	return Face{p}
}

// free closes the face.
pub fn (mut f Face) free() {
	C.volery_ft_face_free(f.ptr)
	f.ptr = unsafe { nil }
}

// info returns the face's names and metrics.
pub fn (f Face) info() FaceInfo {
	mut i := C.volery_ft_face_info{}
	C.volery_ft_face_info_get(f.ptr, &i)
	return FaceInfo{
		num_faces:           i.num_faces
		num_glyphs:          i.num_glyphs
		units_per_em:        i.units_per_em
		ascender:            i.ascender
		descender:           i.descender
		height:              i.height
		underline_position:  i.underline_position
		underline_thickness: i.underline_thickness
		strikeout_position:  i.strikeout_position
		strikeout_size:      i.strikeout_size
		weight:              i.weight
		width:               i.width
		italic:              i.italic != 0
		scalable:            i.scalable != 0
		color:               i.color != 0
		num_axes:            i.num_axes
		family:              unsafe { cstring_to_vstring(i.family) }
		style:               unsafe { cstring_to_vstring(i.style) }
	}
}

// glyph_index maps a code point to the face's glyph id (0: missing).
pub fn (f Face) glyph_index(codepoint rune) u32 {
	return C.volery_ft_glyph_index(f.ptr, u32(codepoint))
}

// axes lists the variation axes of a variable font (empty for static fonts).
pub fn (f Face) axes() []Axis {
	mut buf := []C.volery_ft_axis{len: 64}
	n := int(C.volery_ft_axes(f.ptr, buf.data, i32(buf.len)))
	return buf[..if n < buf.len { n } else { buf.len }].map(Axis{
		tag:     it.tag
		minimum: it.minimum
		default: it.def
		maximum: it.maximum
	})
}

// set_variations sets one design coordinate per axis, in `axes()` order;
// an empty list resets the face to its defaults.
pub fn (f Face) set_variations(coords []f32) ! {
	code := C.volery_ft_set_variations(f.ptr, if coords.len > 0 { coords.data } else { nil },
		i32(coords.len))
	if code != 0 {
		return error('freetype: cannot set variations: error ${code}')
	}
}

// render rasterises `glyph` at `size_px` pixels per em, anti-aliased.
pub fn (f Face) render(glyph u32, size_px f32, hinting Hinting) !Glyph {
	mut g := C.volery_ft_glyph{
		buffer: unsafe { nil }
	}
	code := C.volery_ft_render(f.ptr, glyph, size_px, i32(hinting), &g)
	if code != 0 {
		return error('freetype: cannot render glyph ${glyph} at ${size_px}px: error ${code}')
	}
	bpp := if g.bgra != 0 { 4 } else { 1 }
	row := int(g.width) * bpp
	mut pixels := []u8{len: row * int(g.rows)}
	for y in 0 .. if row == 0 { 0 } else { int(g.rows) } {
		// A negative pitch stores rows bottom-up.
		src_row := if g.pitch >= 0 { y } else { int(g.rows) - 1 - y }
		src := unsafe { g.buffer + src_row * if g.pitch >= 0 { int(g.pitch) } else { -int(g.pitch) } }
		unsafe { vmemcpy(&pixels[y * row], src, row) }
	}
	return Glyph{
		width:     g.width
		rows:      g.rows
		left:      g.left
		top:       g.top
		bgra:      g.bgra != 0
		advance_x: g.advance_x
		pixels:    pixels
	}
}
