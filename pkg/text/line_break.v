module text

import math as stdmath

// Line breaking, alignment and glyph positioning: a port of Parley 0.11's
// `layout/line_break.rs` (greedy breaking with a remembered break
// opportunity and an emergency one), `layout/alignment.rs` and the
// positioned-glyph iteration of `layout/line.rs`.

const max_advance_unbounded = f32(stdmath.max_f32)

// BreakReason is why a line ended (Parley's `BreakReason`).
pub enum BreakReason {
	none      // the text ended
	regular   // at a break opportunity
	explicit  // at a newline
	emergency // inside a word that did not fit
}

// LineMetrics are a line's metrics in pixels (Parley's `LineMetrics`).
pub struct LineMetrics {
pub mut:
	ascent              f32
	descent             f32
	leading             f32
	line_height         f32
	baseline            f32 // y of the baseline from the top of the text
	offset              f32 // x of the first item after alignment
	advance             f32
	trailing_whitespace f32
	block_min_coord     f32
	block_max_coord     f32
	inline_min_coord    f32
	inline_max_coord    f32
}

// Line is one broken line.
pub struct Line {
pub mut:
	item_start   int // into `ShapedParagraph.line_items`
	item_end     int
	text_start   int
	text_end     int
	metrics      LineMetrics
	break_reason BreakReason
	max_advance  f32
	num_spaces   int
}

// LineItem is a run part or inline box on a line, in visual order after
// reordering.
pub struct LineItem {
pub mut:
	kind                    ItemKind
	index                   int
	bidi_level              u8
	advance                 f32
	is_whitespace           bool
	has_trailing_whitespace bool
	cluster_start           int
	cluster_end             int
	text_start              int
	text_end                int
}

fn (li LineItem) is_rtl() bool {
	return li.bidi_level & 1 == 1
}

struct LineState {
mut:
	x                   f32
	items_start         int
	items_end           int
	clusters_start      int
	clusters_end        int
	num_spaces          int
	running_line_height f32
	wrap                bool = true
}

struct BoundaryState {
	item_idx    int
	run_idx     int
	cluster_idx int
	line        LineState
}

struct Breaker {
mut:
	item_idx    int
	run_idx     int
	cluster_idx int
	line_y      f64
	line        LineState
	prev        ?BoundaryState
	emergency   ?BoundaryState
	done        bool
}

// break_lines breaks the paragraph into lines no wider than `max_advance`
// pixels (unbounded with none), undoing any justification first (Parley's
// `Layout::break_all_lines`).
pub fn (mut p ShapedParagraph) break_lines(max_advance ?f32) {
	p.unjustify()
	max := max_advance or { max_advance_unbounded }
	p.lines.clear()
	p.line_items.clear()
	p.width = 0
	p.height = 0
	mut b := Breaker{}
	b.line.wrap = p.linebreak != .no_wrap
	for !b.done {
		p.break_next(mut b, max)
	}
	if p.text_len == 0 && p.line_items.len > 0 {
		p.line_items[0].text_start = 0
		p.line_items[0].text_end = 0
		p.line_items[0].cluster_start = 0
		p.line_items[0].cluster_end = 0
	}
	// Parley's `BreakLines::drop`.
	mut width := f32(0)
	mut full_width := f32(0)
	mut height := f64(0)
	for l in p.lines {
		line_max := l.metrics.inline_min_coord + l.metrics.advance
		full_width = max_f32(full_width, line_max)
		width = max_f32(width, line_max - l.metrics.trailing_whitespace)
		height += f64(l.metrics.line_height)
	}
	if max >= max_advance_unbounded {
		for mut l in p.lines {
			if l.metrics.inline_max_coord >= max_advance_unbounded {
				l.metrics.inline_max_coord = width
			}
		}
	}
	if p.lines.len > 0 && p.lines.last().item_start == p.lines.last().item_end {
		height -= f64(p.lines.last().metrics.line_height)
	}
	p.width = width
	p.full_width = full_width
	p.height = f32(height)
	p.layout_max_advance = max
}

fn (mut p ShapedParagraph) break_next(mut b Breaker, layout_max f32) {
	// Parley's hack: an empty layout ignores the width when breaking; the
	// lines still report the layout width (`inline_max_coord`).
	max_advance := if p.text_len == 0 && p.boxes.len == 0 {
		max_advance_unbounded
	} else {
		layout_max
	}
	overflow_anywhere := p.linebreak == .word_or_character
	for b.item_idx < p.items.len {
		item := p.items[b.item_idx]
		match item.kind {
			.inline_box {
				ib := p.boxes[item.index]
				w, h := if ib.kind == .in_flow { ib.width, ib.height } else { f32(0), f32(0) }
				next_x := b.line.x + w
				if next_x <= max_advance || !b.line.wrap {
					b.append_box(next_x, h)
					b.mark_boundary()
				} else {
					reason := if b.line.x == 0 {
						b.append_box(next_x, h)
						BreakReason.emergency
					} else {
						BreakReason.regular
					}
					p.start_new_line(mut b, reason, layout_max)
					return
				}
			}
			.text_run {
				run := p.runs[item.index]
				for b.cluster_idx < run.cluster_end {
					c := p.clusters[b.cluster_idx]
					is_newline := c.whitespace == .newline
					is_space := c.is_space_or_nbsp()
					line_height := run.metrics.line_height
					wrap := b.line.wrap
					if c.boundary == .line && wrap {
						if b.line.x != 0 {
							b.mark_boundary()
						}
					} else if is_newline {
						b.append_cluster(b.line.x, line_height)
						p.start_new_line(mut b, .explicit, layout_max)
						return
					} else if overflow_anywhere && wrap && b.line.x != 0 {
						b.mark_emergency()
					}
					next_x := b.line.x + c.advance
					if next_x <= max_advance {
						b.append_cluster(next_x, line_height)
						if is_space {
							b.line.num_spaces++
						}
					} else if is_space && wrap {
						b.append_cluster(next_x, line_height)
						p.start_new_line(mut b, .regular, layout_max)
						return
					} else if prev := b.prev {
						b.reset_to(prev)
						p.start_new_line(mut b, .regular, layout_max)
						return
					} else if em := b.emergency {
						b.reset_to(em)
						p.start_new_line(mut b, .emergency, layout_max)
						return
					} else {
						b.append_cluster(next_x, line_height)
					}
				}
				b.run_idx++
				b.item_idx++
			}
		}
	}
	if b.line.items_end == 0 {
		b.line.items_end = 1
	}
	b.done = true
	p.start_new_line(mut b, .none, layout_max)
}

fn (mut b Breaker) append_cluster(next_x f32, h f32) {
	b.line.items_end = b.item_idx + 1
	b.line.clusters_end = b.cluster_idx + 1
	b.cluster_idx++
	b.line.x = next_x
	b.line.running_line_height = max_f32(b.line.running_line_height, h)
}

fn (mut b Breaker) append_box(next_x f32, h f32) {
	b.item_idx++
	b.line.items_end++
	b.line.x = next_x
	b.line.running_line_height = max_f32(b.line.running_line_height, h)
}

fn (mut b Breaker) mark_boundary() {
	b.prev = BoundaryState{b.item_idx, b.run_idx, b.cluster_idx, b.line}
}

fn (mut b Breaker) mark_emergency() {
	b.emergency = BoundaryState{b.item_idx, b.run_idx, b.cluster_idx, b.line}
}

fn (mut b Breaker) reset_to(s BoundaryState) {
	b.item_idx = s.item_idx
	b.run_idx = s.run_idx
	b.cluster_idx = s.cluster_idx
	b.line = s.line
}

fn (mut p ShapedParagraph) start_new_line(mut b Breaker, reason BreakReason, max_advance f32) {
	p.commit_line(mut b.line, reason, max_advance)
	line_height := b.line.running_line_height
	b.line.x = 0
	b.line.running_line_height = 0
	b.prev = none
	b.emergency = none
	p.finish_line(p.lines.len - 1, line_height, b.line_y, max_advance)
	b.line_y += f64(line_height)
}

// commit_line copies the line's items (Parley's `commit_line`).
fn (mut p ShapedParagraph) commit_line(mut st LineState, reason BreakReason, max_advance f32) {
	st.clusters_end = min_int(st.clusters_end, p.clusters.len)
	st.items_end = min_int(st.items_end, p.items.len)
	start_item := p.line_items.len
	mut first_run := -1
	mut last_run := -1
	for i in st.items_start .. st.items_end {
		if p.items[i].kind == .text_run {
			if first_run < 0 {
				first_run = i
			}
			last_run = i
		}
	}
	mut last_kind := ItemKind.text_run
	mut committed_text := false
	for i in st.items_start .. st.items_end {
		item := p.items[i]
		match item.kind {
			.inline_box {
				p.line_items << LineItem{
					kind:       .inline_box
					index:      item.index
					bidi_level: item.level
					advance:    p.boxes[item.index].width
				}
				last_kind = .inline_box
			}
			.text_run {
				run := p.runs[item.index]
				mut cs := run.cluster_start
				mut ce := run.cluster_end
				if i == first_run {
					cs = st.clusters_start
				}
				if i == last_run {
					ce = st.clusters_end
				}
				if cs >= run.cluster_end {
					continue
				}
				last_kind = .text_run
				committed_text = true
				mut ts := 0
				mut te := 0
				if run.cluster_end > run.cluster_start && ce > cs {
					first := p.clusters[cs]
					last := p.clusters[ce - 1]
					// Clusters are logical: text ranges grow with them.
					ts = min_int(first.text_start, last.text_start)
					te = max_int(first.text_start + first.text_len, last.text_start + last.text_len)
				}
				p.line_items << LineItem{
					kind:          .text_run
					index:         item.index
					bidi_level:    run.bidi_level
					cluster_start: cs
					cluster_end:   ce
					text_start:    ts
					text_end:      te
				}
			}
		}
	}
	mut num_spaces := st.num_spaces
	if reason == .regular && st.clusters_start < st.clusters_end
		&& p.clusters[st.clusters_end - 1].is_space_or_nbsp() && num_spaces > 0 {
		num_spaces--
	}
	p.lines << Line{
		item_start:   start_item
		item_end:     p.line_items.len
		break_reason: reason
		max_advance:  max_advance
		num_spaces:   num_spaces
		metrics:      LineMetrics{
			advance: st.x
		}
	}
	st.num_spaces = 0
	if committed_text {
		st.clusters_start = st.clusters_end
	}
	st.items_start = if last_kind == .text_run {
		max_int(st.items_end - 1, 0)
	} else {
		st.items_end
	}
}

fn (mut p ShapedParagraph) compute_whitespace(mut li LineItem) {
	if li.kind != .text_run {
		return
	}
	li.is_whitespace = true
	if li.is_rtl() {
		for ci in li.cluster_start .. li.cluster_end {
			if p.clusters[ci].whitespace != .none {
				li.has_trailing_whitespace = true
			} else {
				li.is_whitespace = false
				break
			}
		}
	} else {
		for ci := li.cluster_end - 1; ci >= li.cluster_start; ci-- {
			if p.clusters[ci].whitespace != .none {
				li.has_trailing_whitespace = true
			} else {
				li.is_whitespace = false
				break
			}
		}
	}
}

// finish_line computes a line's metrics and visual item order (Parley's
// `finish_line`, with `quantize = true` as Bevy builds layouts).
fn (mut p ShapedParagraph) finish_line(idx int, line_height f32, line_y f64, max_advance f32) {
	prev := if idx > 0 { ?LineMetrics(p.lines[idx - 1].metrics) } else { none }
	mut line := p.lines[idx]
	line.metrics.ascent = 0
	line.metrics.descent = 0
	line.metrics.leading = 0
	line.metrics.offset = 0
	line.metrics.line_height = line_height
	line.text_start = max_int_value
	line.text_end = 0
	if line.item_start == line.item_end {
		line.text_start = p.text_len
		line.text_end = p.text_len
	}
	mut have_metrics := false
	mut needs_reorder := false
	for k := line.item_end - 1; k >= line.item_start; k-- {
		mut li := p.line_items[k]
		match li.kind {
			.inline_box {
				ib := p.boxes[li.index]
				if ib.kind == .in_flow {
					line.metrics.ascent = max_f32(line.metrics.ascent, ib.height)
					have_metrics = true
				}
			}
			.text_run {
				p.compute_whitespace(mut li)
				line.text_end = max_int(line.text_end, li.text_end)
				line.text_start = min_int(line.text_start, li.text_start)
				if li.bidi_level != 0 {
					needs_reorder = true
				}
				mut adv := f32(0)
				for ci in li.cluster_start .. li.cluster_end {
					adv += p.clusters[ci].advance
				}
				li.advance = adv
				if have_metrics || !li.is_whitespace {
					run := p.runs[li.index]
					line.metrics.ascent = max_f32(line.metrics.ascent, run.metrics.ascent)
					line.metrics.descent = max_f32(line.metrics.descent, run.metrics.descent)
					have_metrics = true
				}
			}
		}
		p.line_items[k] = li
	}
	if needs_reorder && line.item_end - line.item_start > 1 {
		reorder_line_items(mut p.line_items, line.item_start, line.item_end)
	}
	if line.item_end > line.item_start {
		edge := if p.is_rtl() {
			p.line_items[line.item_start]
		} else {
			p.line_items[line.item_end - 1]
		}
		if edge.kind == .text_run && edge.has_trailing_whitespace {
			mut ws := f32(0)
			if edge.is_rtl() {
				for ci in edge.cluster_start .. edge.cluster_end {
					if p.clusters[ci].whitespace == .none {
						break
					}
					ws += p.clusters[ci].advance
				}
			} else {
				for ci := edge.cluster_end - 1; ci >= edge.cluster_start; ci-- {
					if p.clusters[ci].whitespace == .none {
						break
					}
					ws += p.clusters[ci].advance
				}
			}
			line.metrics.trailing_whitespace = ws
		}
	}
	if !have_metrics {
		if line.item_end > line.item_start {
			li := p.line_items[line.item_start]
			if li.kind == .text_run {
				run := p.runs[li.index]
				line.metrics.ascent = run.metrics.ascent
				line.metrics.descent = run.metrics.descent
			}
		} else if pm := prev {
			line.metrics = pm
			line.metrics.offset = 0
			for ri := p.runs.len - 1; ri >= 0; ri-- {
				run := p.runs[ri]
				if run.text_end > run.text_start {
					k := p.line_items.len
					p.line_items << LineItem{
						kind:          .text_run
						index:         ri
						cluster_start: run.cluster_end
						cluster_end:   run.cluster_end
						text_start:    run.text_end
						text_end:      run.text_end
					}
					line.item_start = k
					line.item_end = k + 1
					break
				}
			}
			line.metrics.advance = 0
			line.metrics.trailing_whitespace = 0
		}
	}
	line.metrics.line_height = line_height
	line.metrics.leading = line.metrics.line_height - (line.metrics.ascent + line.metrics.descent)
	// quantize: round ascent and descent separately and give the larger
	// half of the leading to the space below, as Chrome (and Parley) do.
	ascent := f32(stdmath.round(line.metrics.ascent))
	descent := f32(stdmath.round(line.metrics.descent))
	leading := line.metrics.line_height - (ascent + descent)
	above := f32(stdmath.floor(leading * 0.5))
	below := f32(stdmath.round(leading)) - above
	line.metrics.baseline = ascent + above + f32(stdmath.round(line_y))
	line.metrics.block_min_coord = line.metrics.baseline - ascent - max_f32(above, 0)
	line.metrics.block_max_coord = line.metrics.baseline + descent + max_f32(below, 0)
	line.metrics.inline_min_coord = 0
	line.metrics.inline_max_coord = max_advance
	p.lines[idx] = line
}

const max_int_value = 0x7fffffff

// reorder_line_items applies rule L2 of the bidi algorithm to whole items
// (Parley's `reorder_line_items`).
fn reorder_line_items(mut items []LineItem, start int, end int) {
	mut max_level := u8(0)
	mut lowest_odd := u8(255)
	for i in start .. end {
		l := items[i].bidi_level
		if l > max_level {
			max_level = l
		}
		if l & 1 == 1 && l < lowest_odd {
			lowest_odd = l
		}
	}
	if lowest_odd == 255 {
		return
	}
	for level := int(max_level); level >= int(lowest_odd); level-- {
		mut i := start
		for i < end {
			if int(items[i].bidi_level) >= level {
				mut e := i + 1
				for e < end && int(items[e].bidi_level) >= level {
					e++
				}
				mut j := i
				mut k := e - 1
				for j < k {
					items[j], items[k] = items[k], items[j]
					j++
					k--
				}
				i = e
			}
			i++
		}
	}
}

// align positions lines within the layout width (Parley's `align` with
// default options: overflowing lines are not aligned).
pub fn (mut p ShapedParagraph) align(justify Justify) {
	p.unjustify()
	p.align_impl(justify, false)
	p.justified = justify == .justified
}

fn (mut p ShapedParagraph) unjustify() {
	if p.justified {
		for i, a in p.base_advances {
			if i < p.clusters.len {
				p.clusters[i].advance = a
			}
		}
		p.justified = false
	}
}

fn (mut p ShapedParagraph) align_impl(justify Justify, _ bool) {
	is_rtl := p.is_rtl()
	for li in 0 .. p.lines.len {
		mut line := p.lines[li]
		line.metrics.offset = if is_rtl { -line.metrics.trailing_whitespace } else { 0 }
		line_width := line.metrics.inline_max_coord - line.metrics.inline_min_coord
		free_space := line_width - line.metrics.advance + line.metrics.trailing_whitespace
		if free_space <= 0 {
			if is_rtl {
				line.metrics.offset += free_space
			}
			p.lines[li] = line
			continue
		}
		match justify {
			.left {}
			.start {
				if is_rtl {
					line.metrics.offset += free_space
				}
			}
			.end {
				if !is_rtl {
					line.metrics.offset += free_space
				}
			}
			.right {
				line.metrics.offset += free_space
			}
			.center {
				line.metrics.offset += free_space * 0.5
			}
			.justified {
				if line.break_reason in [.none, .explicit] || line.num_spaces == 0 {
					if is_rtl {
						line.metrics.offset += free_space
					}
				} else {
					adjustment := free_space / f32(line.num_spaces)
					mut applied := 0
					mut order := []int{}
					for k in line.item_start .. line.item_end {
						order << k
					}
					if is_rtl {
						order.reverse_in_place()
					}
					for k in order {
						item := p.line_items[k]
						if item.kind != .text_run {
							continue
						}
						mut cis := []int{}
						for ci in item.cluster_start .. item.cluster_end {
							cis << ci
						}
						if item.is_rtl() {
							cis.reverse_in_place()
						}
						for ci in cis {
							if applied == line.num_spaces {
								break
							}
							if p.clusters[ci].is_space_or_nbsp() {
								p.clusters[ci].advance += adjustment
								applied++
							}
						}
					}
				}
			}
		}
		p.lines[li] = line
	}
}

// LaidOutGlyph is a glyph placed on a line: `x` is the pen position
// plus the glyph's offset, `y` the baseline plus its offset (pixels, y
// down).
pub struct LaidOutGlyph {
pub:
	id          u32
	x           f32
	y           f32
	style_index u16
}

// GlyphRun is a run of glyphs of one style on one line (Parley's
// `GlyphRun`): the glyphs are `ShapedParagraph.positioned[glyph_start ..
// glyph_end]`.
pub struct GlyphRun {
pub:
	run         int // index into `runs`
	style_index u16
	line_index  int
	offset      f32 // x of the run's start
	baseline    f32
	advance     f32
	glyph_start int
	glyph_end   int
}

// PositionedBox is an inline box placed on a line (top-left corner).
pub struct PositionedBox {
pub:
	id     u64
	kind   InlineBoxKind
	x      f32
	y      f32
	width  f32
	height f32
}

// Positioned is the output of `positioned`: glyph runs, their glyphs and
// inline boxes in line and visual order.
pub struct Positioned {
pub mut:
	runs   []GlyphRun
	glyphs []LaidOutGlyph
	boxes  []PositionedBox
}

// positioned places every glyph and inline box (Parley's
// `Line::items` and `GlyphRun::positioned_glyphs`).
pub fn (p &ShapedParagraph) positioned() Positioned {
	mut out := Positioned{}
	for line_index, line in p.lines {
		mut pen := f32(0)
		base_x := line.metrics.inline_min_coord + line.metrics.offset
		for k in line.item_start .. line.item_end {
			item := p.line_items[k]
			if item.kind == .inline_box {
				ib := p.boxes[item.index]
				out.boxes << PositionedBox{
					id:     ib.id
					kind:   ib.kind
					x:      base_x + pen
					y:      line.metrics.baseline - ib.height
					width:  ib.width
					height: ib.height
				}
				if ib.kind == .in_flow {
					pen += ib.width
				}
				continue
			}
			mut cis := []int{cap: item.cluster_end - item.cluster_start}
			for ci in item.cluster_start .. item.cluster_end {
				cis << ci
			}
			if item.is_rtl() {
				cis.reverse_in_place()
			}
			mut cur_style := -1
			mut run_start_x := f32(0)
			mut run_glyph_start := 0
			for ci in cis {
				c := p.clusters[ci]
				if int(c.style_index) != cur_style {
					if cur_style >= 0 {
						out.runs << GlyphRun{
							run:         item.index
							style_index: u16(cur_style)
							line_index:  line_index
							offset:      base_x + run_start_x
							baseline:    line.metrics.baseline
							advance:     pen - run_start_x
							glyph_start: run_glyph_start
							glyph_end:   out.glyphs.len
						}
					}
					cur_style = int(c.style_index)
					run_start_x = pen
					run_glyph_start = out.glyphs.len
				}
				mut gx := pen
				// A newline ends the line; its glyph (often `.notdef`) is not drawn
				glyph_end := if c.whitespace == .newline {
					c.glyph_start
				} else {
					c.glyph_start + c.glyph_len
				}
				for gi in c.glyph_start .. glyph_end {
					g := p.glyphs[gi]
					out.glyphs << LaidOutGlyph{
						id:          g.id
						x:           base_x + gx + g.x
						y:           line.metrics.baseline + g.y
						style_index: g.style_index
					}
					gx += g.advance
				}
				pen += c.advance
			}
			if cur_style >= 0 {
				out.runs << GlyphRun{
					run:         item.index
					style_index: u16(cur_style)
					line_index:  line_index
					offset:      base_x + run_start_x
					baseline:    line.metrics.baseline
					advance:     pen - run_start_x
					glyph_start: run_glyph_start
					glyph_end:   out.glyphs.len
				}
			}
		}
	}
	return out
}
