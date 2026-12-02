module text

import hash.fnv1a
import volery.internal.harfbuzz
import volery.internal.sheenbidi
import volery.internal.unibreak

// The layout core keeps Parley's split (parley 0.11 `Layout`): `shape`
// analyses and shapes a text once into a `ShapedParagraph` of flat,
// pointer-free arrays (clusters, glyphs, runs, items); `break_lines` and
// `align` then re-run cheaply for every width a measure asks for.
//
// Analysis uses libunibreak (line and grapheme breaks, no dictionaries:
// Bevy's default) and SheenBidi (bidi levels, script runs); fonts are
// chosen per grapheme from the span's family stack, then from every
// loaded font (no system fonts); HarfBuzz shapes each font segment at the
// font's units per em, scaled to the font size as Parley does with
// HarfRust. Coordinates are physical pixels (logical × scale), y down.

// Justify aligns lines within the text bounds (Bevy's `Justify`, Parley's
// `Alignment`). `start` and `end` follow the paragraph direction.
pub enum Justify {
	left
	center
	right
	justified
	start
	end
}

// LineBreak chooses where lines may break (Bevy's `LineBreak`).
pub enum LineBreak {
	word_boundary     // UAX #14 opportunities (the default)
	any_character     // between any two characters (CSS `word-break: break-all`)
	word_or_character // word boundaries, then anywhere if a word does not fit
	no_wrap           // only at explicit line breaks
}

// LineHeightKind is how a `LineHeight` is given.
pub enum LineHeightKind {
	relative_to_font // a multiple of the font size
	px               // logical pixels
}

// LineHeight is the height of a line of a span (Bevy's `LineHeight`
// component). The default is 1.2 times the font size.
pub struct LineHeight {
pub:
	kind  LineHeightKind = .relative_to_font
	value f32            = 1.2
}

// LineHeight.px returns a line height in logical pixels.
pub fn LineHeight.px(v f32) LineHeight {
	return LineHeight{.px, v}
}

// LineHeight.relative_to_font returns a line height as a multiple of the
// font size.
pub fn LineHeight.relative_to_font(v f32) LineHeight {
	return LineHeight{.relative_to_font, v}
}

// LetterSpacingKind is how a `LetterSpacing` is given.
pub enum LetterSpacingKind {
	px
	rem
}

// LetterSpacing is extra space after every character of a span (Bevy's
// `LetterSpacing` component). The default is none.
pub struct LetterSpacing {
pub:
	kind  LetterSpacingKind = .px
	value f32
}

// eval returns the spacing in logical pixels.
pub fn (s LetterSpacing) eval(rem RemSize) f32 {
	return if s.kind == .rem { s.value * rem.size } else { s.value }
}

// InlineBoxKind says whether an inline box takes space on its line (Bevy's
// `InlineBoxKind`).
pub enum InlineBoxKind {
	out_of_flow // positioned but takes no space (the default)
	in_flow
}

// TextBrush is the per-span payload carried through shaping (Bevy's
// `TextBrush`): which section a glyph came from and how to smooth it.
pub struct TextBrush {
pub:
	section_index  u32
	font_smoothing FontSmoothing
}

// TextStyle is one span's resolved style, sizes in logical pixels (the
// properties Bevy pushes on Parley's builder).
pub struct TextStyle {
pub:
	families       []FamilyName
	font_size      f32 = 16
	weight         FontWeight
	width          FontWidth
	style          FontStyle
	line_height    LineHeight
	letter_spacing f32
	features       []FontFeature
	variations     []FontVariation
	brush          TextBrush
}

// StyleRange applies `styles[style]` to bytes `start..end`.
pub struct StyleRange {
pub:
	start int
	end   int
	style int
}

// InlineBoxItem is a box laid out with the text at byte `index` (Parley's
// `InlineBox`), sizes in logical pixels.
pub struct InlineBoxItem {
pub:
	id     u64
	index  int
	width  f32
	height f32
	kind   InlineBoxKind
}

// ShapeInput is everything `shape` lays out.
@[params]
pub struct ShapeInput {
pub:
	text      string
	styles    []TextStyle
	ranges    []StyleRange // must cover the text in order; a missing range uses style 0
	boxes     []InlineBoxItem
	scale     f32       = 1
	linebreak LineBreak = .word_boundary
}

// RunMetrics are a run's vertical metrics in pixels (Parley's
// `RunMetrics`): ascent and descent positive, offsets above the baseline.
pub struct RunMetrics {
pub:
	ascent               f32
	descent              f32
	leading              f32
	underline_offset     f32
	underline_size       f32
	strikethrough_offset f32
	strikethrough_size   f32
	line_height          f32
}

// Glyph is one shaped glyph: `x`/`y` offset it from the pen, `advance`
// moves the pen (pixels).
pub struct Glyph {
pub:
	id          u32
	style_index u16
	x           f32
	y           f32
	advance     f32
}

// Boundary is the break opportunity before a cluster (Parley's
// `Boundary`): the start of a word (UAX #29), a line break opportunity or a
// mandatory line break; line boundaries take precedence over word ones.
pub enum Boundary as u8 {
	none
	word
	line
	mandatory
}

// Whitespace is a cluster's whitespace class (Parley's `Whitespace`).
pub enum Whitespace as u8 {
	none
	space
	tab
	newline
	no_break_space
}

// Cluster is one HarfBuzz cluster: one or more characters shaped together
// and their glyphs (contiguous, in visual order).
pub struct Cluster {
pub:
	text_start  int
	text_len    int
	glyph_start int
	glyph_len   int
	boundary    Boundary
	whitespace  Whitespace
	style_index u16
pub mut:
	advance f32
}

// is_space_or_nbsp reports whether the cluster is a space or no-break
// space (the ones justification widens).
pub fn (c Cluster) is_space_or_nbsp() bool {
	return c.whitespace in [.space, .no_break_space]
}

// Run is a sequence of clusters shaped with one face, size, direction and
// script; its clusters are in logical order.
pub struct Run {
pub:
	face_id         u32
	font_size       f32 // pixels
	coords_start    int // variation coordinates in `ShapedParagraph.coords`
	coords_end      int
	variations_hash u64
	text_start      int
	text_end        int
	bidi_level      u8
	cluster_start   int
	metrics         RunMetrics
pub mut:
	cluster_end int
	advance     f32
}

// is_rtl reports whether the run is right-to-left.
pub fn (r Run) is_rtl() bool {
	return r.bidi_level & 1 == 1
}

// ItemKind is a layout item's kind.
pub enum ItemKind {
	text_run
	inline_box
}

// Item is a text run or an inline box, in logical order.
pub struct Item {
pub:
	kind  ItemKind
	index int // into `runs` or `boxes`
	level u8
}

// ShapedParagraph is a shaped text and, after `break_lines`, its lines
// (Parley's `Layout` data). It holds no pointers: faces are referred to by
// `FaceData.id`.
pub struct ShapedParagraph {
pub mut:
	scale      f32 = 1
	base_level u8
	text_len   int
	linebreak  LineBreak
	styles     []TextStyle
	boxes      []InlineBoxItem // sizes in pixels
	runs       []Run
	items      []Item
	clusters   []Cluster
	glyphs     []Glyph
	coords     []f32
	// Line layout (filled by `break_lines`).
	lines              []Line
	line_items         []LineItem
	width              f32 // widest line without trailing whitespace
	full_width         f32 // widest line with trailing whitespace
	height             f32
	layout_max_advance f32
	justified          bool
	base_advances      []f32 // cluster advances before justification
}

// is_rtl reports whether the paragraph's base direction is right-to-left.
pub fn (p &ShapedParagraph) is_rtl() bool {
	return p.base_level & 1 == 1
}

struct CharInfo {
	boundary Boundary
	level    u8
	script   u32
	style    int
}

// shape analyses, itemizes and shapes `input` with the fonts of `cx`
// (Parley's `RangedBuilder::build_into`). It fails only when a style names
// no font and no font is loaded at all.
pub fn (mut cx FontCx) shape(input ShapeInput) !ShapedParagraph {
	mut p := ShapedParagraph{
		scale:     input.scale
		text_len:  input.text.len
		linebreak: input.linebreak
		styles:    if input.styles.len > 0 { input.styles } else { [TextStyle{}] }
	}
	if cx.system.enabled {
		for st in p.styles {
			cx.ensure_system_families(st.families)
		}
	}
	p.boxes = input.boxes.map(InlineBoxItem{
		...it
		width:  it.width * input.scale
		height: it.height * input.scale
	})
	p.boxes.sort_with_compare(fn (a &InlineBoxItem, b &InlineBoxItem) int {
		return if a.index < b.index {
			-1
		} else if a.index > b.index {
			1
		} else {
			0
		}
	})
	mut text := input.text
	if text == '' && p.boxes.len == 0 {
		// Parley shapes a space so an empty text still has a line height.
		text = ' '
	}
	if text == '' {
		for i in 0 .. p.boxes.len {
			p.items << Item{
				kind:  .inline_box
				index: i
			}
		}
		p.break_lines(none)
		return p
	}
	infos := analyze(text, input.ranges, p.styles.len, input.linebreak, mut p)
	mut buf := harfbuzz.new_buffer()!
	defer {
		buf.free()
	}
	cx.shape_items(text, infos, mut p, mut buf)!
	p.finish()
	p.base_advances = p.clusters.map(it.advance)
	p.break_lines(none)
	return p
}

fn analyze(text string, ranges []StyleRange, n_styles int, linebreak LineBreak, mut p ShapedParagraph) []CharInfo {
	mut infos := []CharInfo{len: text.len}
	// Styles per byte.
	mut style_of := []int{len: text.len}
	for r in ranges {
		s := if r.style >= 0 && r.style < n_styles { r.style } else { 0 }
		for i in max_int(r.start, 0) .. min_int(r.end, text.len) {
			style_of[i] = s
		}
	}
	// Bidi levels per byte, one paragraph at a time.
	mut levels := []u8{len: text.len}
	if needs_bidi(text) {
		mut offset := 0
		mut first := true
		for offset < text.len {
			mut para := sheenbidi.paragraph(text, offset, .auto_ltr) or { break }
			if first {
				p.base_level = para.base_level
				first = false
			}
			for i, l in para.levels {
				levels[para.offset + i] = l
			}
			step := para.length
			para.free()
			if step <= 0 {
				break
			}
			offset += step
		}
	}
	// Scripts per byte.
	mut scripts := []u32{len: text.len}
	for r in sheenbidi.script_runs(text) {
		for i in r.offset .. r.offset + r.length {
			scripts[i] = r.script
		}
	}
	lb := unibreak.line_breaks(text, '')
	wb := unibreak.word_breaks(text, '')
	for i in 0 .. text.len {
		mut b := Boundary.none
		if text[i] & 0xc0 != 0x80 && (i == 0 || wb[i - 1] == unibreak.break_yes) {
			b = .word
		}
		if i > 0 && text[i] & 0xc0 != 0x80 {
			v := lb[i - 1]
			if v == unibreak.line_must {
				b = .mandatory
			} else if v == unibreak.line_allow {
				b = .line
			} else if linebreak == .any_character && v != unibreak.line_inside_char
				&& text[i] != ` ` {
				b = .line
			}
		}
		infos[i] = CharInfo{
			boundary: b
			level:    levels[i]
			script:   scripts[i]
			style:    style_of[i]
		}
	}
	return infos
}

fn needs_bidi(text string) bool {
	for r in text.runes() {
		c := u32(r)
		if (c >= 0x0590 && c <= 0x08ff) || (c >= 0xfb1d && c <= 0xfdff)
			|| (c >= 0xfe70 && c <= 0xfeff) || (c >= 0x10800 && c <= 0x10fff)
			|| (c >= 0x1e800 && c <= 0x1efff) || (c >= 0x200e && c <= 0x200f)
			|| (c >= 0x202a && c <= 0x202e) || (c >= 0x2066 && c <= 0x2069) {
			return true
		}
	}
	return false
}

fn shaping_key(s TextStyle) string {
	return '${s.font_size}|${s.letter_spacing}|${s.features}|${s.variations}'
}

// shape_items splits the text into items (style shaping properties, bidi
// level, script, inline boxes) and shapes each (Parley's `shape_text`).
fn (mut cx FontCx) shape_items(text string, infos []CharInfo, mut p ShapedParagraph, mut buf harfbuzz.Buffer) ! {
	mut box_i := 0
	mut start := 0
	mut i := 0
	for i < text.len {
		ch_len := utf8_char_len(text[i])
		if i > start {
			a := infos[start]
			b := infos[i]
			mut brk := a.level != b.level || a.script != b.script
			if !brk && a.style != b.style {
				brk = shaping_key(p.styles[a.style]) != shaping_key(p.styles[b.style])
			}
			if !brk && box_i < p.boxes.len && p.boxes[box_i].index == i {
				brk = true
			}
			if brk {
				cx.shape_item(text, start, i, infos, mut p, mut buf)!
				start = i
			}
		}
		for box_i < p.boxes.len && p.boxes[box_i].index <= i {
			p.items << Item{
				kind:  .inline_box
				index: box_i
				level: infos[i].level
			}
			box_i++
		}
		i += ch_len
	}
	if start < text.len {
		cx.shape_item(text, start, text.len, infos, mut p, mut buf)!
	}
	level := if p.runs.len > 0 { p.runs.last().bidi_level } else { u8(0) }
	for box_i < p.boxes.len {
		p.items << Item{
			kind:  .inline_box
			index: box_i
			level: level
		}
		box_i++
	}
}

fn utf8_char_len(b u8) int {
	return if b < 0x80 {
		1
	} else if b & 0xe0 == 0xc0 {
		2
	} else if b & 0xf0 == 0xe0 {
		3
	} else if b & 0xf8 == 0xf0 {
		4
	} else {
		1
	}
}

fn contributes_to_shaping(c rune) bool {
	u := u32(c)
	return !(u < 0x20 || (u >= 0x7f && u < 0xa0) || (u >= 0x200b && u <= 0x200f)
		|| u == 0x2028 || u == 0x2029 || (u >= 0x202a && u <= 0x202e)
		|| (u >= 0x2060 && u <= 0x206f) || (u >= 0xfe00 && u <= 0xfe0f) || u == 0xfeff)
}

// Coverage of a grapheme by a face (swash's `CharCluster::map` status).
enum Coverage {
	complete
	partial
	none
}

fn coverage(f &FaceData, text string, start int, end int) Coverage {
	mut mapped := 0
	mut total := 0
	for r in text[start..end].runes() {
		if !contributes_to_shaping(r) {
			continue
		}
		total++
		if f.glyph_index(r) != 0 {
			mapped++
		}
	}
	return if mapped == total {
		.complete
	} else if mapped > 0 {
		.partial
	} else {
		.none
	}
}

// select_face picks the face for one grapheme: the first face of the
// style's stack that covers it, then the first loaded face that does
// (fallback over loaded fonts, decision Q6), then a stack face that covers
// part of it, then the stack's first face (its .notdef shows).
fn (cx &FontCx) select_face(stack []&FaceData, text string, start int, end int) ?&FaceData {
	mut partial := ?&FaceData(none)
	for f in stack {
		match coverage(f, text, start, end) {
			.complete { return f }
			.partial { partial = f }
			.none {}
		}
	}
	for f in cx.order {
		if f in stack {
			continue
		}
		if coverage(f, text, start, end) == .complete {
			return f
		}
	}
	if pf := partial {
		return pf
	}
	if stack.len > 0 {
		return stack[0]
	}
	if cx.order.len > 0 {
		return cx.order[0]
	}
	return none
}

fn (cx &FontCx) face_stack(s TextStyle) []&FaceData {
	mut out := []&FaceData{}
	for id in cx.family_ids(s.families) {
		if f := cx.match_face(id, s.weight, s.width, s.style) {
			if f !in out {
				out << f
			}
		}
	}
	return out
}

// shape_item shapes bytes `start..end` (one item): graphemes choose fonts
// and each run of one font is shaped with HarfBuzz (Parley's
// `shape_item`).
fn (mut cx FontCx) shape_item(text string, start int, end int, infos []CharInfo, mut p ShapedParagraph, mut buf harfbuzz.Buffer) ! {
	style := p.styles[infos[start].style]
	stack := cx.face_stack(style)
	gb := unibreak.grapheme_breaks(text[start..end])
	mut seg_start := start
	mut seg_face := ?&FaceData(none)
	mut g_start := start
	for i in start .. end {
		if gb[i - start] != unibreak.break_yes && i + 1 < end {
			continue
		}
		g_end := i + 1
		mut f := cx.select_face(stack, text, g_start, g_end) or {
			return error('text: no font is loaded')
		}
		// With system fonts on, a grapheme no loaded font covers asks CoreText.
		if cx.system.enabled && coverage(f, text, g_start, g_end) != .complete {
			base := if stack.len > 0 { stack[0].family } else { '' }
			if cx.system_fallback(text[g_start..g_end], base) {
				f = cx.select_face(stack, text, g_start, g_end) or { f }
			}
		}
		// A grapheme with nothing to map keeps the current face.
		if sf := seg_face {
			if coverage(f, text, g_start, g_end) == .complete && !has_shaping_chars(text, g_start,
				g_end) {
				f = sf
			}
			if f.id != sf.id {
				cx.shape_segment(text, seg_start, g_start, sf, infos, mut p, mut buf)!
				seg_start = g_start
			}
		}
		seg_face = f
		g_start = g_end
	}
	if sf := seg_face {
		cx.shape_segment(text, seg_start, end, sf, infos, mut p, mut buf)!
	}
}

fn has_shaping_chars(text string, start int, end int) bool {
	for r in text[start..end].runes() {
		if contributes_to_shaping(r) {
			return true
		}
	}
	return false
}

// variation_coords returns a face's design coordinates for a style: axis
// defaults, `wght`/`wdth` from the requested weight and width (Fontique's
// synthesis), then explicit variations.
fn variation_coords(f &FaceData, s TextStyle) []f32 {
	mut out := []f32{cap: f.axes.len}
	for a in f.axes {
		mut v := a.default
		if a.tag == variation_weight {
			v = f32(s.weight.clamp().value)
		} else if a.tag == variation_width {
			v = s.width.ratio * 100
		}
		for sv in s.variations {
			if sv.tag == a.tag {
				v = sv.value
			}
		}
		out << if v < a.minimum {
			a.minimum
		} else if v > a.maximum {
			a.maximum
		} else {
			v
		}
	}
	return out
}

fn hash_coords(coords []f32) u64 {
	if coords.len == 0 {
		return 0
	}
	mut bytes := []u8{cap: coords.len * 4}
	for c in coords {
		b := unsafe { *(&u32(&c)) }
		bytes << [u8(b), u8(b >> 8), u8(b >> 16), u8(b >> 24)]
	}
	return fnv1a.sum64(bytes)
}

fn whitespace_of(c u8, text string, at int) Whitespace {
	return match c {
		` ` {
			.space
		}
		`\t` {
			.tab
		}
		`\n`, `\r` {
			.newline
		}
		0xc2 {
			if at + 1 < text.len && text[at + 1] == 0xa0 { .no_break_space } else { .none }
		}
		0xe2 {
			if at + 2 < text.len && text[at + 1] == 0x80 && text[at + 2] in [u8(0xa8), 0xa9] {
				.newline
			} else {
				.none
			}
		}
		else {
			.none
		}
	}
}

// shape_segment shapes bytes `start..end` with one face and appends a run
// (Parley's `push_run`). The segment is shaped on its own, as Parley does.
fn (mut cx FontCx) shape_segment(text string, start int, end int, f &FaceData, infos []CharInfo, mut p ShapedParagraph, mut buf harfbuzz.Buffer) ! {
	style := p.styles[infos[start].style]
	level := infos[start].level
	font_size := style.font_size * p.scale
	coords := variation_coords(f, style)
	mut hb_vars := []harfbuzz.Variation{}
	for i, a in f.axes {
		hb_vars << harfbuzz.Variation{a.tag, coords[i]}
	}
	f.hb.set_variations(hb_vars)
	seg := text[start..end]
	features := style.features.map(harfbuzz.Feature{
		tag:   it.tag
		value: it.value
	})
	glyphs := buf.shape(f.hb, seg, 0, seg.len,
		direction: if level & 1 == 1 { .rtl } else { .ltr }
		script:    infos[start].script
		features:  features
	)!
	s := font_size / f32(f.units_per_em)
	ascent := f.ascent * s
	m := RunMetrics{
		ascent:               ascent
		descent:              -f.descent * s
		leading:              f.leading * s
		underline_offset:     f.underline_offset * s
		underline_size:       f.underline_size * s
		strikethrough_offset: if f.has_strikeout { f.strikeout_offset * s } else { ascent / 2 }
		strikethrough_size:   if f.has_strikeout {
			f.strikeout_size * s
		} else {
			f32(f.units_per_em) / 18 * s
		}
		line_height:          match style.line_height.kind {
			.px { style.line_height.value * p.scale }
			.relative_to_font { style.line_height.value * font_size }
		}
	}
	coords_start := p.coords.len
	p.coords << coords
	mut run := Run{
		face_id:         f.id
		font_size:       font_size
		coords_start:    coords_start
		coords_end:      p.coords.len
		variations_hash: hash_coords(coords)
		text_start:      start
		text_end:        end
		bidi_level:      level
		cluster_start:   p.clusters.len
		metrics:         m
	}
	if glyphs.len == 0 {
		return
	}
	// Distinct cluster starts in logical order give each cluster's length.
	mut starts := []int{}
	for g in glyphs {
		c := int(g.cluster)
		if c !in starts {
			starts << c
		}
	}
	starts.sort()
	mut len_of := map[int]int{}
	for k, c in starts {
		len_of[c] = if k + 1 < starts.len { starts[k + 1] - c } else { seg.len - c }
	}
	mut i := 0
	for i < glyphs.len {
		c := int(glyphs[i].cluster)
		glyph_start := p.glyphs.len
		mut adv := f32(0)
		at := start + c
		st := u16(infos[at].style)
		for i < glyphs.len && int(glyphs[i].cluster) == c {
			g := glyphs[i]
			p.glyphs << Glyph{
				id:          g.id
				style_index: st
				x:           f32(g.x_offset) * s
				y:           -f32(g.y_offset) * s
				advance:     f32(g.x_advance) * s
			}
			adv += f32(g.x_advance) * s
			i++
		}
		p.clusters << Cluster{
			text_start:  at
			text_len:    len_of[c]
			glyph_start: glyph_start
			glyph_len:   p.glyphs.len - glyph_start
			boundary:    infos[at].boundary
			whitespace:  whitespace_of(text[at], text, at)
			style_index: st
			advance:     adv
		}
		run.advance += adv
	}
	if level & 1 == 1 {
		p.clusters[run.cluster_start..].reverse_in_place()
	}
	run.cluster_end = p.clusters.len
	p.runs << run
	p.items << Item{
		kind:  .text_run
		index: p.runs.len - 1
		level: level
	}
}

// finish applies letter spacing to every cluster (Parley's
// `LayoutData::finish`).
fn (mut p ShapedParagraph) finish() {
	for ri, run in p.runs {
		for ci in run.cluster_start .. run.cluster_end {
			spacing := p.styles[p.clusters[ci].style_index].letter_spacing * p.scale
			if spacing == 0 {
				continue
			}
			p.clusters[ci].advance += spacing
			p.runs[ri].advance += spacing
			c := p.clusters[ci]
			if c.glyph_len > 0 {
				last := c.glyph_start + c.glyph_len - 1
				p.glyphs[last] = Glyph{
					...p.glyphs[last]
					advance: p.glyphs[last].advance + spacing
				}
			}
		}
	}
}

fn min_int(a int, b int) int {
	return if a < b { a } else { b }
}

fn max_int(a int, b int) int {
	return if a > b { a } else { b }
}
