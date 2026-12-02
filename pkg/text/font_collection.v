module text

import volery.internal.freetype
import volery.internal.harfbuzz

// FaceData is one registered font face: its bytes, names and metrics, and
// the FreeType and HarfBuzz objects that read the bytes in place. Faces are
// shared by every family that registers the same bytes (a family name and
// its `asset_id:` alias) and live until the collection drops them.
@[heap]
pub struct FaceData {
pub:
	id           u32 // unique per opened face; part of the glyph atlas key
	data         []u8
	index        int
	family       string // the family name embedded in the font
	style_name   string
	weight       u16
	width        f32 // ratio of normal, from the OS/2 width class
	italic       bool
	color        bool
	units_per_em int
	// Vertical metrics in font units, y up (Skrifa's `Metrics`: ascent,
	// descent negative, leading; decoration offsets are the top of the line).
	ascent           f32
	descent          f32
	leading          f32
	underline_offset f32
	underline_size   f32
	strikeout_offset f32
	strikeout_size   f32
	has_strikeout    bool
	axes             []freetype.Axis
mut:
	ft    freetype.Face
	hb    harfbuzz.Font
	alive bool = true
}

// glyph_index maps a code point to the face's glyph id (0: missing).
pub fn (f &FaceData) glyph_index(c rune) u32 {
	return f.ft.glyph_index(c)
}

fn (mut f FaceData) free() {
	if f.alive {
		f.hb.free()
		f.ft.free()
		f.alive = false
	}
}

// FontInfoOverride replaces a face's family name at registration (Fontique's
// `FontInfoOverride`).
@[params]
pub struct FontInfoOverride {
pub:
	family_name string
}

struct FamilyEntry {
	name string
mut:
	faces []&FaceData
}

// FontCx is the font collection (Bevy's `FontCx`, which wraps Parley's
// `FontContext` and Fontique's `Collection`): families of registered faces
// by name, generic family mappings with a backup so they survive a rebuild,
// and the FreeType library. It is touched only by exclusive systems on the
// main thread.
pub struct FontCx {
mut:
	lib            freetype.Library
	has_lib        bool
	families       []FamilyEntry
	by_name        map[string]int // lower-case name -> family id
	generic        map[int]int    // GenericFontFamily -> family id
	generic_backup map[int]string
	faces          map[string]&FaceData // byte pointer and face index -> face
	stale          map[string]&FaceData // faces from before `clear`
	by_id          map[u32]&FaceData
	order          []&FaceData // registration order, for fallback
	next_face_id   u32 = 1
	system         SystemFonts // installed fonts, when enabled (system_fonts.v)
}

fn face_cache_key(data []u8, index int) string {
	return '${u64(voidptr(data.data))}:${data.len}:${index}'
}

fn (mut cx FontCx) library() !freetype.Library {
	if !cx.has_lib {
		cx.lib = freetype.new_library()!
		cx.has_lib = true
	}
	return cx.lib
}

fn (mut cx FontCx) open_face(data []u8, index int) !&FaceData {
	key := face_cache_key(data, index)
	if f := cx.faces[key] {
		return f
	}
	if f := cx.stale[key] {
		cx.stale.delete(key)
		cx.faces[key] = f
		cx.by_id[f.id] = f
		return f
	}
	lib := cx.library()!
	mut ft := lib.open_face(data, index)!
	mut hb := harfbuzz.new_font(data, index) or {
		ft.free()
		return err
	}
	i := ft.info()
	upem := if i.units_per_em > 0 { i.units_per_em } else { 1000 }
	// FreeType's underline position is the centre of the stroke; Skrifa's
	// (and Parley's) offset is its top.
	ul_size := if i.underline_thickness > 0 { f32(i.underline_thickness) } else { f32(upem) / 18 }
	ul_offset := if i.underline_thickness > 0 {
		f32(i.underline_position) + ul_size / 2
	} else {
		f32(upem) / 18
	}
	f := &FaceData{
		id:               cx.next_face_id
		data:             data
		index:            index
		family:           i.family
		style_name:       i.style
		weight:           u16(i.weight)
		width:            width_class_ratio(i.width)
		italic:           i.italic
		color:            i.color
		units_per_em:     upem
		ascent:           f32(i.ascender)
		descent:          f32(i.descender)
		leading:          f32(i.height - (i.ascender - i.descender))
		underline_offset: ul_offset
		underline_size:   ul_size
		strikeout_offset: f32(i.strikeout_position)
		strikeout_size:   f32(i.strikeout_size)
		has_strikeout:    i.strikeout_size > 0
		axes:             ft.axes()
		ft:               ft
		hb:               hb
	}
	cx.next_face_id++
	cx.faces[key] = f
	cx.by_id[f.id] = f
	return f
}

fn width_class_ratio(class int) f32 {
	return match class {
		1 { 0.5 }
		2 { 0.625 }
		3 { 0.75 }
		4 { 0.875 }
		6 { 1.125 }
		7 { 1.25 }
		8 { 1.5 }
		9 { 2.0 }
		else { 1.0 }
	}
}

// register_fonts registers every face of a font file and returns the ids
// of the families they joined (Fontique's `Collection::register_fonts`).
// With `family_name` set, the faces join that family instead of their
// embedded one. Faces that fail to open are skipped.
pub fn (mut cx FontCx) register_fonts(data []u8, o FontInfoOverride) []int {
	first := cx.open_face(data, 0) or {
		text_log.warn('cannot open font: ${err.msg()}')
		return []
	}
	n := first.ft.info().num_faces
	mut ids := []int{}
	for index in 0 .. if n > 0 { n } else { 1 } {
		f := if index == 0 { first } else { cx.open_face(data, index) or { continue } }
		name := if o.family_name != '' { o.family_name } else { f.family }
		id := cx.family_id_or_new(name)
		if f !in cx.families[id].faces {
			cx.families[id].faces << f
		}
		if f !in cx.order {
			cx.order << f
		}
		if id !in ids {
			ids << id
		}
	}
	return ids
}

fn (mut cx FontCx) family_id_or_new(name string) int {
	key := name.to_lower()
	if id := cx.by_name[key] {
		return id
	}
	cx.families << FamilyEntry{
		name: name
	}
	cx.by_name[key] = cx.families.len - 1
	return cx.families.len - 1
}

// family_id returns the id of a registered family; names match without
// regard to case.
pub fn (cx &FontCx) family_id(name string) ?int {
	return cx.by_name[name.to_lower()] or { return none }
}

// family_name returns a family's name.
pub fn (cx &FontCx) family_name(id int) ?string {
	if id < 0 || id >= cx.families.len {
		return none
	}
	return cx.families[id].name
}

// family_faces returns a family's faces in registration order.
pub fn (cx &FontCx) family_faces(id int) []&FaceData {
	if id < 0 || id >= cx.families.len {
		return []
	}
	return cx.families[id].faces
}

// generic_families returns the families a generic family maps to.
pub fn (cx &FontCx) generic_families(g GenericFontFamily) []int {
	if id := cx.generic[int(g)] {
		return [id]
	}
	return []
}

// face returns the face with id `id`.
pub fn (cx &FontCx) face(id u32) ?&FaceData {
	return cx.by_id[id] or { return none }
}

// faces returns every registered face in registration order (the fallback
// order; with system fonts on, CoreText's fallback adds faces on demand).
pub fn (cx &FontCx) faces() []&FaceData {
	return cx.order
}

// get_family returns the family name a source names directly, or that a
// generic source maps to (Bevy's `FontCx::get_family`); none for handles
// and lists.
pub fn (cx &FontCx) get_family(source FontSource) ?string {
	match source {
		FontFamilyName {
			return source.name
		}
		GenericFontFamily {
			for id in cx.generic_families(source) {
				return cx.family_name(id)
			}
			// A system default that loads when text first uses it.
			return cx.generic_backup[int(source)] or { return none }
		}
		else {
			return none
		}
	}
}

// set_generic_family maps a generic family to a registered family (Bevy's
// `FontCx::set_generic_family`); the mapping is restored after a rebuild.
pub fn (mut cx FontCx) set_generic_family(g GenericFontFamily, family_name string) ! {
	id := cx.family_id(family_name) or {
		return text_error(.no_such_font_family, family_name)
	}
	cx.generic[int(g)] = id
	cx.generic_backup[int(g)] = family_name
}

// set_serif_family maps `serif`.
pub fn (mut cx FontCx) set_serif_family(name string) ! {
	cx.set_generic_family(.serif, name)!
}

// set_sans_serif_family maps `sans-serif`.
pub fn (mut cx FontCx) set_sans_serif_family(name string) ! {
	cx.set_generic_family(.sans_serif, name)!
}

// set_monospace_family maps `monospace`.
pub fn (mut cx FontCx) set_monospace_family(name string) ! {
	cx.set_generic_family(.monospace, name)!
}

// set_emoji_family maps `emoji`.
pub fn (mut cx FontCx) set_emoji_family(name string) ! {
	cx.set_generic_family(.emoji, name)!
}

// clear unregisters every family and generic mapping (Fontique's
// `Collection::clear`). Opened faces are kept aside so the rebuild that
// follows reuses them; `drop_stale_faces` frees the ones not re-registered.
pub fn (mut cx FontCx) clear() {
	for k, f in cx.faces {
		cx.stale[k] = f
		cx.by_id.delete(f.id)
	}
	cx.faces = map[string]&FaceData{}
	cx.families = []
	cx.by_name = map[string]int{}
	cx.generic = map[int]int{}
	cx.order = []
	// System font files register again when text next names them; their bytes
	// stay cached, so the stale faces are reused.
	cx.system.loaded = map[string]bool{}
}

// drop_stale_faces frees the faces `clear` set aside that were not
// registered again.
pub fn (mut cx FontCx) drop_stale_faces() {
	for _, mut f in cx.stale {
		f.free()
	}
	cx.stale = map[string]&FaceData{}
}

// restore_generic_families re-applies the generic mappings after a
// rebuild (Bevy's `FontCx::restore_generic_families`).
pub fn (mut cx FontCx) restore_generic_families() {
	backup := cx.generic_backup.clone()
	cx.generic_backup = map[int]string{}
	for g, name in backup {
		if cx.system.enabled {
			cx.load_system_family(name)
		}
		cx.set_generic_family(unsafe { GenericFontFamily(g) }, name) or {
			text_log.warn('Failed to restore generic font family mapping: ${unsafe { GenericFontFamily(g) }} -> ${name}, ${err.msg()}')
		}
	}
}

// family_ids resolves family names to registered family ids, skipping
// unknown names and unmapped generics.
pub fn (cx &FontCx) family_ids(names []FamilyName) []int {
	mut ids := []int{}
	for n in names {
		match n {
			string {
				if id := cx.family_id(n) {
					ids << id
				}
			}
			GenericFontFamily {
				ids << cx.generic_families(n)
			}
		}
	}
	return ids
}

// match_face picks a family's face for a weight, width and style with
// CSS font matching (style first, then width, then weight), as Fontique
// does.
pub fn (cx &FontCx) match_face(family_id int, weight FontWeight, width FontWidth, style FontStyle) ?&FaceData {
	faces := cx.family_faces(family_id)
	if faces.len == 0 {
		return none
	}
	want_italic := style != .normal
	mut candidates := faces.filter(it.italic == want_italic)
	if candidates.len == 0 {
		candidates = faces.clone()
	}
	// Width: the closest ratio, narrower first when the request is normal or
	// narrower (CSS rule).
	mut best_w := candidates[0].width
	mut best_d := f32(1e9)
	for f in candidates {
		d := width_distance(width.ratio, f.width)
		if d < best_d {
			best_d = d
			best_w = f.width
		}
	}
	candidates = candidates.filter(it.width == best_w)
	w := f32(weight.clamp().value)
	mut best := candidates[0]
	mut best_score := f32(1e9)
	for f in candidates {
		s := weight_distance(w, f32(f.weight))
		if s < best_score {
			best_score = s
			best = f
		}
	}
	return best
}

fn width_distance(want f32, have f32) f32 {
	if want <= 1 {
		return if have <= want { want - have } else { 10 + have - want }
	}
	return if have >= want { have - want } else { 10 + want - have }
}

// weight_distance orders faces by the CSS weight matching rules: between
// 400 and 500, weights up to 500 first, then lighter, then heavier; below
// 400 lighter first; above 500 heavier first.
fn weight_distance(want f32, have f32) f32 {
	if have == want {
		return 0
	}
	if want >= 400 && want <= 500 {
		if have > want && have <= 500 {
			return have - want
		}
		if have < want {
			return 1000 + want - have
		}
		return 2000 + have - want
	}
	if want < 400 {
		return if have < want { want - have } else { 1000 + have - want }
	}
	return if have > want { have - want } else { 1000 + want - have }
}
