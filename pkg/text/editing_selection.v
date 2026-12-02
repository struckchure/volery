module text

// A range of a text layout, ported from Parley 0.11
// `editing/selection.rs` (without the AccessKit conversions).

// AnchorBaseKind is the granularity a selection was started with.
pub enum AnchorBaseKind {
	cluster
	word
	line
}

// AnchorBase is the word or line a selection started on, kept so that
// extending it keeps that granularity (Parley's `AnchorBase`).
pub struct AnchorBase {
pub:
	kind  AnchorBaseKind
	start Cursor
	end   Cursor
}

// Selection is an anchor and a focus cursor (Parley's `Selection`). `h_pos`
// keeps the horizontal position across vertical moves.
pub struct Selection {
pub:
	anchor      Cursor
	focus       Cursor
	anchor_base AnchorBase
	h_pos       ?f32
}

// SelectionRect is one rectangle of a selection and its line.
pub struct SelectionRect {
pub:
	rect BoundingBox
	line int
}

// Selection.new returns a selection from `anchor` to `focus`.
pub fn Selection.new(anchor Cursor, focus Cursor) Selection {
	return Selection{
		anchor: anchor
		focus:  focus
	}
}

// Selection.collapsed returns a caret at `c` (Parley's `From<Cursor>`).
pub fn Selection.collapsed(c Cursor) Selection {
	return Selection.new(c, c)
}

// Selection.from_byte_index returns a caret at byte `index`.
pub fn Selection.from_byte_index(p &ShapedParagraph, index int, affinity Affinity) Selection {
	return Selection.collapsed(Cursor.from_byte_index(p, index, affinity))
}

// Selection.from_point returns a caret at the point.
pub fn Selection.from_point(p &ShapedParagraph, x f32, y f32) Selection {
	return Selection.collapsed(Cursor.from_point(p, x, y))
}

// Selection.word_from_point selects the word at the point.
pub fn Selection.word_from_point(p &ShapedParagraph, x f32, y f32) Selection {
	if hit := p.cluster_from_point(x, y) {
		mut cluster := hit.cluster
		if !cluster.is_word_boundary() {
			if prev := p.previous_logical_word(cluster) {
				cluster = prev
			}
		}
		anchor := Cursor.from_cluster(p, cluster, !cluster.rtl)
		focus := anchor.next_logical_word(p)
		return Selection{
			anchor:      anchor
			focus:       focus
			anchor_base: AnchorBase{.word, anchor, focus}
		}
	}
	return Selection.collapsed(Cursor.from_byte_index(p, p.text_len, .upstream))
}

// Selection.line_from_point selects the visual line at the point.
pub fn Selection.line_from_point(p &ShapedParagraph, x f32, y f32) Selection {
	s := Selection.from_point(p, x, y).line_start(p, false).line_end(p, true)
	return Selection{
		anchor:      s.anchor
		focus:       s.focus
		anchor_base: AnchorBase{.line, s.anchor, s.focus}
	}
}

// Selection.hard_line_from_point selects the text between the newlines
// around the point.
pub fn Selection.hard_line_from_point(p &ShapedParagraph, x f32, y f32) Selection {
	s := Selection.from_point(p, x, y).hard_line_start(p, false).hard_line_end(p, true)
	return Selection{
		anchor:      s.anchor
		focus:       s.focus
		anchor_base: AnchorBase{.line, s.anchor, s.focus}
	}
}

// == compares anchors and foci only.
pub fn (a Selection) == (b Selection) bool {
	return a.anchor == b.anchor && a.focus == b.focus
}

// is_collapsed reports whether the selection is a caret.
pub fn (s Selection) is_collapsed() bool {
	return s.anchor.index == s.focus.index
}

// collapse returns a caret at the focus.
pub fn (s Selection) collapse() Selection {
	return Selection.collapsed(s.focus)
}

// refresh returns the selection clamped to `p`'s text.
pub fn (s Selection) refresh(p &ShapedParagraph) Selection {
	return Selection{
		anchor:      s.anchor.refresh(p)
		focus:       s.focus.refresh(p)
		anchor_base: AnchorBase{s.anchor_base.kind, s.anchor_base.start.refresh(p), s.anchor_base.end.refresh(p)}
		h_pos:       s.h_pos
	}
}

// text_range returns the selected bytes, start and end.
pub fn (s Selection) text_range() (int, int) {
	return min_int(s.anchor.index, s.focus.index), max_int(s.anchor.index, s.focus.index)
}

fn geom_before(a BoundingBox, b BoundingBox) bool {
	return a.y0 < b.y0 || (a.y0 == b.y0 && a.x0 < b.x0)
}

// next_visual moves the focus one cluster right; without `extend` a range
// collapses to its right end instead.
pub fn (s Selection) next_visual(p &ShapedParagraph, extend bool) Selection {
	if !s.is_collapsed() && !extend {
		ag := s.anchor.geometry(p, 0)
		fg := s.focus.geometry(p, 0)
		return Selection.collapsed(if geom_before(fg, ag) { s.anchor } else { s.focus })
	}
	return s.maybe_extend(s.focus.next_visual(p), extend)
}

// previous_visual moves the focus one cluster left; without `extend` a range
// collapses to its left end instead.
pub fn (s Selection) previous_visual(p &ShapedParagraph, extend bool) Selection {
	if !s.is_collapsed() && !extend {
		ag := s.anchor.geometry(p, 0)
		fg := s.focus.geometry(p, 0)
		return Selection.collapsed(if geom_before(ag, fg) { s.anchor } else { s.focus })
	}
	return s.maybe_extend(s.focus.previous_visual(p), extend)
}

// next_visual_word moves the focus to the next word to the right.
pub fn (s Selection) next_visual_word(p &ShapedParagraph, extend bool) Selection {
	return s.maybe_extend(s.focus.next_visual_word(p), extend)
}

// previous_visual_word moves the focus to the previous word to the left.
pub fn (s Selection) previous_visual_word(p &ShapedParagraph, extend bool) Selection {
	return s.maybe_extend(s.focus.previous_visual_word(p), extend)
}

// next_line moves the focus down a line, keeping the horizontal position.
pub fn (s Selection) next_line(p &ShapedParagraph, extend bool) Selection {
	return s.move_lines(p, 1, extend)
}

// previous_line moves the focus up a line, keeping the horizontal position.
pub fn (s Selection) previous_line(p &ShapedParagraph, extend bool) Selection {
	return s.move_lines(p, -1, extend)
}

// move_lines moves the focus `delta` lines; past the first line it goes to
// the text start, past the last to the text end.
pub fn (s Selection) move_lines(p &ShapedParagraph, delta int, extend bool) Selection {
	if delta == 0 {
		return s
	}
	line_limit := max_int(p.lines.len - 1, 0)
	g := s.focus.geometry(p, 0)
	line_index := p.line_for_offset(g.y0) or { line_limit }
	if delta < 0 && delta < -line_index {
		return s.move_to_line(p, 0, extend).line_start(p, extend)
	} else if delta > 0 && delta > line_limit - line_index {
		return s.move_to_line(p, line_limit, extend).line_end(p, extend)
	}
	return s.move_to_line(p, line_index + delta, extend)
}

fn (s Selection) move_to_line(p &ShapedParagraph, line_index int, extend bool) Selection {
	if line_index < 0 || line_index >= p.lines.len {
		return s
	}
	h_pos := s.h_pos or { s.focus.geometry(p, 0).x0 }
	m := p.lines[line_index].metrics
	y := m.block_max_coord - m.ascent * 0.5
	new_focus := Cursor.from_point(p, h_pos, y)
	return Selection{
		anchor: if extend { s.anchor } else { new_focus }
		focus:  new_focus
		h_pos:  h_pos
	}
}

// line_start moves the focus to the start of its visual line.
pub fn (s Selection) line_start(p &ShapedParagraph, extend bool) Selection {
	li := s.focus.line(p) or { return s }
	return s.maybe_extend(Cursor.from_byte_index(p, p.lines[li].text_start, .downstream),
		extend)
}

// hard_line_start moves the focus to just after the previous newline.
pub fn (s Selection) hard_line_start(p &ShapedParagraph, extend bool) Selection {
	mut li := s.focus.line(p) or { return s }
	mut result := p.lines[li].text_start
	for li > 0 {
		prev := p.lines[li - 1]
		if prev.break_reason == .explicit {
			break
		}
		result = prev.text_start
		li--
	}
	return s.maybe_extend(Cursor.from_byte_index(p, result, .downstream), extend)
}

// line_end moves the focus to the end of its visual line, before a newline
// that ends it.
pub fn (s Selection) line_end(p &ShapedParagraph, extend bool) Selection {
	li := s.focus.line(p) or { return s }
	line := p.lines[li]
	mut index := line.text_end
	mut affinity := Affinity.upstream
	if line.break_reason == .explicit {
		if c := p.cluster_from_byte_index(line.text_end - 1) {
			index = c.text_start
			affinity = .downstream
		}
	}
	return s.maybe_extend(Cursor.from_byte_index(p, index, affinity), extend)
}

// hard_line_end moves the focus to just before the next newline.
pub fn (s Selection) hard_line_end(p &ShapedParagraph, extend bool) Selection {
	mut li := s.focus.line(p) or { return s }
	mut result := p.lines[li].text_end
	if p.lines[li].break_reason != .explicit {
		for {
			next := li + 1
			if next < p.lines.len {
				result = p.lines[next].text_end
				li = next
				if p.lines[next].break_reason == .explicit {
					break
				}
			} else {
				return s.maybe_extend(Cursor.from_byte_index(p, result, .upstream), extend)
			}
		}
	}
	return s.maybe_extend(Cursor.from_byte_index(p, result - 1, .downstream), extend)
}

// extend_to_point moves the focus to the point, keeping a word or line
// selection's granularity.
pub fn (s Selection) extend_to_point(p &ShapedParagraph, x f32, y f32) Selection {
	match s.anchor_base.kind {
		.cluster {
			return Selection.new(s.anchor, Cursor.from_point(p, x, y))
		}
		.word, .line {
			target := if s.anchor_base.kind == .word {
				Selection.word_from_point(p, x, y)
			} else {
				Selection.line_from_point(p, x, y)
			}
			anchor, focus := extend_selection(target, s.anchor_base.start, s.anchor_base.end)
			return Selection{
				anchor:      anchor
				focus:       focus
				anchor_base: s.anchor_base
			}
		}
	}
}

// shift_click_extension moves the focus to the point; a word or line
// selection keeps its far side as the anchor.
pub fn (s Selection) shift_click_extension(p &ShapedParagraph, x f32, y f32) Selection {
	target := Cursor.from_point(p, x, y)
	if s.anchor_base.kind == .cluster {
		return Selection.new(s.anchor, target)
	}
	anchor := if target.index < s.anchor_base.start.index {
		s.anchor_base.end
	} else {
		s.anchor_base.start
	}
	return Selection{
		anchor:      anchor
		focus:       target
		anchor_base: s.anchor_base
	}
}

// extend returns the selection with its focus at `focus`.
pub fn (s Selection) extend(focus Cursor) Selection {
	return Selection.new(s.anchor, focus)
}

fn (s Selection) maybe_extend(focus Cursor, extend bool) Selection {
	return if extend { Selection.new(s.anchor, focus) } else { Selection.collapsed(focus) }
}

// geometry returns the rectangles covering the selection and their lines
// (Parley's `Selection::geometry`).
pub fn (s Selection) geometry(p &ShapedParagraph) []SelectionRect {
	newline_whitespace_width_ratio := f32(0.25)
	mut out := []SelectionRect{}
	if s.is_collapsed() {
		return out
	}
	mut start := s.anchor
	mut end := s.focus
	if start.index > end.index {
		start, end = end, start
	}
	range_start := start.index
	range_end := end.index
	line_start_ix := start.line(p) or { 0 }
	line_end_ix := end.line(p) or { p.lines.len + 1 }
	for line_ix in line_start_ix .. line_end_ix + 1 {
		if line_ix >= p.lines.len {
			continue
		}
		line := p.lines[line_ix]
		m := line.metrics
		line_min := m.block_min_coord
		line_max := m.block_max_coord
		// Width marking that the newline ending the line is selected.
		newline_whitespace := if line.break_reason == .explicit {
			(m.ascent + m.descent) * newline_whitespace_width_ratio
		} else {
			f32(0)
		}
		if line_ix == line_start_ix || line_ix == line_end_ix {
			mut start_x := m.offset + m.inline_min_coord
			mut cur_x := start_x
			mut cluster_count := 0
			mut box_advance := f32(0)
			mut have_seen_any_runs := false
			for k in line.item_start .. line.item_end {
				item := p.line_items[k]
				if item.kind == .inline_box {
					box_advance += p.item_advance(item)
					// Parley's hack: no selection for a box that starts the line.
					if !have_seen_any_runs {
						cur_x += box_advance
						box_advance = 0
						start_x = cur_x
					}
					continue
				}
				have_seen_any_runs = true
				n := item.cluster_end - item.cluster_start
				for vi in 0 .. n {
					logical := if item.is_rtl() { n - 1 - vi } else { vi }
					c := p.clusters[item.cluster_start + logical]
					advance := c.advance + box_advance
					box_advance = 0
					if c.text_start >= range_start && c.text_start < range_end {
						cluster_count++
						cur_x += advance
					} else {
						if cur_x != start_x {
							out << SelectionRect{BoundingBox{start_x, line_min, cur_x, line_max}, line_ix}
						}
						cur_x += advance
						start_x = cur_x
					}
				}
			}
			mut end_x := cur_x
			if line_ix != line_end_ix || (cluster_count != 0 && m.advance == 0) {
				end_x += newline_whitespace
			}
			if end_x != start_x {
				out << SelectionRect{BoundingBox{start_x, line_min, end_x, line_max}, line_ix}
			}
		} else {
			x := m.offset + m.inline_min_coord
			out << SelectionRect{BoundingBox{x, line_min, x + m.advance + newline_whitespace, line_max}, line_ix}
		}
	}
	return out
}

// extend_selection returns the anchor and focus extending `target` from the
// anchor base `start`..`end`.
fn extend_selection(target Selection, start Cursor, end Cursor) (Cursor, Cursor) {
	to_right := target.anchor.index >= start.index
	cursors := [target.anchor, target.focus, start, end]
	mut lo := cursors[0]
	mut hi := cursors[0]
	for c in cursors {
		if c.index < lo.index {
			lo = c
		}
		if c.index > hi.index {
			hi = c
		}
	}
	return if to_right { lo, hi } else { hi, lo }
}
