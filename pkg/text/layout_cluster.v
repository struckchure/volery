module text

import volery.pkg.math

// Cluster navigation and hit testing over a broken `ShapedParagraph`: a port
// of Parley 0.11's `layout/cluster.rs` and the line lookups of
// `layout/layout.rs` (`line_for_byte_index`, `line_for_offset`). Parley's
// borrowed `Cluster<'a>` (a path plus references into the layout) is the
// value type `LayoutCluster`: the path, the cluster's index into
// `ShapedParagraph.clusters` and the few fields navigation reads; methods that
// walk the layout take the paragraph.

// Affinity says how a cursor attaches to a cluster (Parley's `Affinity`).
pub enum Affinity {
	downstream // to the character logically following it
	upstream   // to the character logically preceding it
}

// invert returns the other affinity.
pub fn (a Affinity) invert() Affinity {
	return if a == .downstream { .upstream } else { .downstream }
}

// ClusterSide is the half of a cluster a point hit (Parley's `ClusterSide`).
pub enum ClusterSide {
	left
	right
}

// BoundingBox is a rectangle in layout space, pixels, y down (Parley's
// `BoundingBox`, f32 rather than f64).
pub struct BoundingBox {
pub mut:
	x0 f32
	y0 f32
	x1 f32
	y1 f32
}

// union returns the smallest box holding both.
pub fn (b BoundingBox) union(o BoundingBox) BoundingBox {
	return BoundingBox{min_f32(b.x0, o.x0), min_f32(b.y0, o.y0), max_f32(b.x1, o.x1), max_f32(b.y1,
		o.y1)}
}

// ClusterPath indexes a cluster from a layout (Parley's `ClusterPath`): the
// line, the item within the line (runs and inline boxes count) and the
// cluster's logical index within that line item.
pub struct ClusterPath {
pub:
	line_index    int
	run_index     int
	logical_index int
}

// LayoutCluster is one cluster of a laid-out paragraph (Parley's `Cluster`).
pub struct LayoutCluster {
pub:
	path       ClusterPath
	index      int // into `ShapedParagraph.clusters`
	text_start int
	text_end   int
	advance    f32
	rtl        bool
	run_len    int // clusters of the line item
	boundary   Boundary
	whitespace Whitespace
}

// is_word_boundary reports whether a word or line boundary precedes the
// cluster.
pub fn (c LayoutCluster) is_word_boundary() bool {
	return c.boundary != .none
}

// is_space_or_nbsp reports whether the cluster is a space or no-break space.
pub fn (c LayoutCluster) is_space_or_nbsp() bool {
	return c.whitespace in [.space, .no_break_space]
}

// is_hard_line_break reports whether the cluster is a newline.
pub fn (c LayoutCluster) is_hard_line_break() bool {
	return c.whitespace == .newline
}

// logical_to_visual maps a logical index of the cluster's run to a visual one.
fn (c LayoutCluster) logical_to_visual(i int) int {
	return if c.rtl { c.run_len - 1 - i } else { i }
}

// line_for_byte_index returns the line holding byte `index`.
pub fn (p &ShapedParagraph) line_for_byte_index(index int) ?int {
	for i, l in p.lines {
		if index >= l.text_start && index < l.text_end {
			return i
		}
	}
	return none
}

// line_for_offset returns the line at `y`; a boundary belongs to the later
// line, a point above the text to the first and one below to the last.
pub fn (p &ShapedParagraph) line_for_offset(y f32) ?int {
	if p.lines.len == 0 {
		return none
	}
	if y < 0 {
		return 0
	}
	for i, l in p.lines {
		if y < l.metrics.block_min_coord {
			return if i > 0 { i - 1 } else { 0 }
		}
		if y < l.metrics.block_max_coord {
			return i
		}
	}
	return p.lines.len - 1
}

// line_len returns the number of items on line `li`.
fn (p &ShapedParagraph) line_len(li int) int {
	l := p.lines[li]
	return l.item_end - l.item_start
}

// run_item returns the text run item `k` of line `li`.
fn (p &ShapedParagraph) run_item(li int, k int) ?LineItem {
	if li < 0 || li >= p.lines.len || k < 0 || k >= p.line_len(li) {
		return none
	}
	item := p.line_items[p.lines[li].item_start + k]
	if item.kind != .text_run {
		return none
	}
	return item
}

// cluster_at resolves a path (Parley's `ClusterPath::cluster`).
pub fn (p &ShapedParagraph) cluster_at(path ClusterPath) ?LayoutCluster {
	item := p.run_item(path.line_index, path.run_index)?
	n := item.cluster_end - item.cluster_start
	if path.logical_index < 0 || path.logical_index >= n {
		return none
	}
	ci := item.cluster_start + path.logical_index
	c := p.clusters[ci]
	return LayoutCluster{
		path:       path
		index:      ci
		text_start: c.text_start
		text_end:   c.text_start + c.text_len
		advance:    c.advance
		rtl:        item.is_rtl()
		run_len:    n
		boundary:   c.boundary
		whitespace: c.whitespace
	}
}

// cluster_from_byte_index returns the cluster holding byte `index`.
pub fn (p &ShapedParagraph) cluster_from_byte_index(index int) ?LayoutCluster {
	li := p.line_for_byte_index(index)?
	for k in 0 .. p.line_len(li) {
		item := p.run_item(li, k) or { continue }
		if index < item.text_start || index >= item.text_end {
			continue
		}
		for ci in item.cluster_start .. item.cluster_end {
			c := p.clusters[ci]
			if index >= c.text_start && index < c.text_start + c.text_len {
				return p.cluster_at(ClusterPath{li, k, ci - item.cluster_start})
			}
		}
	}
	return none
}

// ClusterHit is a hit-tested cluster and the side of it that was hit.
pub struct ClusterHit {
pub:
	cluster LayoutCluster
	side    ClusterSide
}

// item_advance is a line item's advance: the sum of its clusters' (after
// justification) or an in-flow box's width.
fn (p &ShapedParagraph) item_advance(item LineItem) f32 {
	if item.kind == .inline_box {
		b := p.boxes[item.index]
		return if b.kind == .in_flow { b.width } else { f32(0) }
	}
	mut adv := f32(0)
	for ci in item.cluster_start .. item.cluster_end {
		adv += p.clusters[ci].advance
	}
	return adv
}

// cluster_from_point returns the cluster under (`x`, `y`), or the nearest
// one on that line (Parley's `Cluster::from_point`).
pub fn (p &ShapedParagraph) cluster_from_point(x f32, y f32) ?ClusterHit {
	return p.cluster_from_point_impl(x, y, false)
}

// cluster_from_point_exact returns the cluster under (`x`, `y`) only
// (Parley's `Cluster::from_point_exact`).
pub fn (p &ShapedParagraph) cluster_from_point_exact(x f32, y f32) ?ClusterHit {
	return p.cluster_from_point_impl(x, y, true)
}

fn (p &ShapedParagraph) cluster_from_point_impl(x f32, y f32, exact bool) ?ClusterHit {
	mut path_line := 0
	mut path_run := 0
	mut path_logical := 0
	if li := p.line_for_offset(y) {
		path_line = li
		line := p.lines[li]
		mut offset := line.metrics.offset + line.metrics.inline_min_coord
		last_run_index := max_int(p.line_len(li) - 1, 0)
		for k in 0 .. p.line_len(li) {
			item := p.line_items[line.item_start + k]
			if item.kind == .inline_box {
				offset += p.item_advance(item)
				continue
			}
			is_last_run := k == last_run_index
			run_advance := p.item_advance(item)
			path_run = k
			path_logical = 0
			if x > offset + run_advance && (exact || !is_last_run) {
				offset += run_advance
				continue
			}
			n := item.cluster_end - item.cluster_start
			last_cluster_index := max_int(n - 1, 0)
			for vi in 0 .. n {
				logical := if item.is_rtl() { n - 1 - vi } else { vi }
				is_last_cluster := is_last_run && vi == last_cluster_index
				path_logical = logical
				cluster_advance := p.clusters[item.cluster_start + logical].advance
				edge := offset
				offset += cluster_advance
				if x > offset && (exact || !is_last_cluster) {
					continue
				}
				if x < edge && exact {
					continue
				}
				side := if x <= edge + cluster_advance * 0.5 {
					ClusterSide.left
				} else {
					ClusterSide.right
				}
				c := p.cluster_at(ClusterPath{li, k, logical})?
				return ClusterHit{c, side}
			}
		}
	}
	if y <= 0 && !exact {
		c := p.cluster_at(ClusterPath{path_line, path_run, path_logical})?
		return ClusterHit{c, .left}
	}
	return none
}

// is_end_of_line reports whether the cluster is visually last on its line.
pub fn (p &ShapedParagraph) is_end_of_line(c LayoutCluster) bool {
	return p.line_len(c.path.line_index) - 1 == c.path.run_index
		&& c.logical_to_visual(c.path.logical_index) == max_int(c.run_len - 1, 0)
}

// is_start_of_line reports whether the cluster is visually first on its line.
pub fn (p &ShapedParagraph) is_start_of_line(c LayoutCluster) bool {
	return c.path.run_index == 0 && c.logical_to_visual(c.path.logical_index) == 0
}

// is_soft_line_break reports whether the cluster ends a wrapped line.
pub fn (p &ShapedParagraph) is_soft_line_break(c LayoutCluster) bool {
	return p.is_end_of_line(c)
		&& p.lines[c.path.line_index].break_reason in [.regular, .emergency]
}

// is_line_break returns why the line ends, when the cluster ends it.
pub fn (p &ShapedParagraph) is_line_break(c LayoutCluster) ?BreakReason {
	if p.is_end_of_line(c) {
		return p.lines[c.path.line_index].break_reason
	}
	return none
}

// next_logical returns the cluster after `c` in logical order.
pub fn (p &ShapedParagraph) next_logical(c LayoutCluster) ?LayoutCluster {
	if c.path.logical_index + 1 < c.run_len {
		return p.cluster_at(ClusterPath{c.path.line_index, c.path.run_index, c.path.logical_index + 1})
	}
	if c.text_end >= p.text_len {
		return none
	}
	return p.cluster_from_byte_index(c.text_end)
}

// previous_logical returns the cluster before `c` in logical order.
pub fn (p &ShapedParagraph) previous_logical(c LayoutCluster) ?LayoutCluster {
	if c.path.logical_index > 0 {
		return p.cluster_at(ClusterPath{c.path.line_index, c.path.run_index, c.path.logical_index - 1})
	}
	if c.text_start == 0 {
		return none
	}
	return p.cluster_from_byte_index(c.text_start - 1)
}

// next_visual returns the cluster after `c` in visual order, across lines.
pub fn (p &ShapedParagraph) next_visual(c LayoutCluster) ?LayoutCluster {
	vi := c.logical_to_visual(c.path.logical_index)
	if vi + 1 < c.run_len {
		li := if c.rtl { c.run_len - 1 - (vi + 1) } else { vi + 1 }
		return p.cluster_at(ClusterPath{c.path.line_index, c.path.run_index, li})
	}
	mut run_index := c.path.run_index + 1
	for line_index in c.path.line_index .. p.lines.len {
		for k in run_index .. p.line_len(line_index) {
			item := p.run_item(line_index, k) or { continue }
			n := item.cluster_end - item.cluster_start
			if n > 0 {
				return p.cluster_at(ClusterPath{line_index, k, if item.is_rtl() { n - 1 } else { 0 }})
			}
		}
		run_index = 0
	}
	return none
}

// previous_visual returns the cluster before `c` in visual order, across
// lines.
pub fn (p &ShapedParagraph) previous_visual(c LayoutCluster) ?LayoutCluster {
	vi := c.logical_to_visual(c.path.logical_index)
	if vi > 0 {
		li := if c.rtl { c.run_len - 1 - (vi - 1) } else { vi - 1 }
		return p.cluster_at(ClusterPath{c.path.line_index, c.path.run_index, li})
	}
	mut first_run := c.path.run_index
	for line_index := c.path.line_index; line_index >= 0; line_index-- {
		if line_index != c.path.line_index {
			first_run = p.line_len(line_index)
		}
		for k := first_run - 1; k >= 0; k-- {
			item := p.run_item(line_index, k) or { continue }
			n := item.cluster_end - item.cluster_start
			if n > 0 {
				return p.cluster_at(ClusterPath{line_index, k, if item.is_rtl() { 0 } else { n - 1 }})
			}
		}
	}
	return none
}

// next_logical_word returns the next cluster after `c` that starts a word.
pub fn (p &ShapedParagraph) next_logical_word(c LayoutCluster) ?LayoutCluster {
	mut cur := c
	for {
		next := p.next_logical(cur) or { break }
		if next.is_word_boundary() {
			return next
		}
		cur = next
	}
	return none
}

// previous_logical_word returns the previous cluster before `c` that starts
// a word.
pub fn (p &ShapedParagraph) previous_logical_word(c LayoutCluster) ?LayoutCluster {
	mut cur := c
	for {
		prev := p.previous_logical(cur) or { break }
		if prev.is_word_boundary() {
			return prev
		}
		cur = prev
	}
	return none
}

// visual_offset returns the x of the cluster's left edge on its line
// (Parley's `Cluster::visual_offset`).
pub fn (p &ShapedParagraph) visual_offset(c LayoutCluster) ?f32 {
	if c.path.line_index >= p.lines.len {
		return none
	}
	line := p.lines[c.path.line_index]
	mut offset := line.metrics.offset
	for k in 0 .. c.path.run_index + 1 {
		if k >= p.line_len(c.path.line_index) {
			return none
		}
		item := p.line_items[line.item_start + k]
		if k != c.path.run_index || item.kind == .inline_box {
			offset += p.item_advance(item)
			continue
		}
		vi := c.logical_to_visual(c.path.logical_index)
		n := item.cluster_end - item.cluster_start
		for v in 0 .. vi {
			logical := if item.is_rtl() { n - 1 - v } else { v }
			offset += p.clusters[item.cluster_start + logical].advance
		}
	}
	return offset
}

// underline_rects returns, per run part that holds text of bytes
// `start..end`, the rectangle of an underline under those clusters (the
// IME preedit underline of Bevy's `update_editable_text_layout`).
pub fn (p &ShapedParagraph) underline_rects(start int, end int) []math.Rect {
	mut out := []math.Rect{}
	for line in p.lines {
		mut x := line.metrics.inline_min_coord + line.metrics.offset
		for k in line.item_start .. line.item_end {
			item := p.line_items[k]
			if item.kind == .inline_box {
				x += p.item_advance(item)
				continue
			}
			if !(item.text_start < end && item.text_end > start) {
				x += p.item_advance(item)
				continue
			}
			m := p.runs[item.index].metrics
			y := line.metrics.baseline - m.underline_offset
			mut first := true
			mut x0 := x
			mut x1 := x
			n := item.cluster_end - item.cluster_start
			for vi in 0 .. n {
				logical := if item.is_rtl() { n - 1 - vi } else { vi }
				c := p.clusters[item.cluster_start + logical]
				if c.text_start < end && c.text_start + c.text_len > start {
					if first {
						x0 = x
						first = false
					}
					x1 = x + c.advance
				}
				x += c.advance
			}
			if !first {
				out << math.rect(x0, y, x1, y + m.underline_size)
			}
		}
	}
	return out
}
