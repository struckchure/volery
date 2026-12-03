module text

// A position in a text layout, ported from Parley 0.11
// `editing/cursor.rs` (without the AccessKit conversions).

// Cursor is a byte position and the side it attaches to (Parley's `Cursor`).
pub struct Cursor {
pub:
	index    int
	affinity Affinity
}

// ClusterPair is the two clusters around a cursor: logically upstream then
// downstream, or visually left then right (Parley returns `[Option<Cluster>; 2]`).
pub struct ClusterPair {
pub:
	first  ?LayoutCluster
	second ?LayoutCluster
}

// downstream_first returns the second cluster, or else the first.
pub fn (p ClusterPair) downstream_first() ?LayoutCluster {
	if c := p.second {
		return c
	}
	return p.first
}

// Cursor.from_byte_index returns a cursor at the start of the cluster holding
// `index`, or at the end of the text (Parley's `Cursor::from_byte_index`).
pub fn Cursor.from_byte_index(p &ShapedParagraph, index int, affinity Affinity) Cursor {
	if c := p.cluster_from_byte_index(index) {
		start := c.text_start
		return Cursor{
			index:    start
			affinity: if start != 0 { affinity } else { .downstream }
		}
	}
	return Cursor{
		index:    p.text_len
		affinity: .upstream
	}
}

// Cursor.from_point returns the cursor nearest (`x`, `y`) (Parley's
// `Cursor::from_point`).
pub fn Cursor.from_point(p &ShapedParagraph, x f32, y f32) Cursor {
	if hit := p.cluster_from_point(x, y) {
		c := hit.cluster
		is_leading := hit.side == .left
		if c.rtl {
			return if is_leading {
				Cursor{c.text_end, .upstream}
			} else {
				Cursor{c.text_start, .downstream}
			}
		}
		// Never place the cursor after a hard line break: it would show at
		// the start of the next line.
		explicit := if r := p.is_line_break(c) { r == .explicit } else { false }
		return if is_leading || explicit {
			Cursor{c.text_start, .downstream}
		} else {
			Cursor{c.text_end, .upstream}
		}
	}
	return Cursor{p.text_len, .downstream}
}

// Cursor.from_cluster returns a cursor at the start of `c`, attached for a move
// in the given direction.
pub fn Cursor.from_cluster(p &ShapedParagraph, c LayoutCluster, moving_right bool) Cursor {
	return Cursor.from_byte_index(p, c.text_start, affinity_for_dir(c.rtl, moving_right))
}

fn affinity_for_dir(is_rtl bool, moving_right bool) Affinity {
	return if is_rtl == moving_right { .downstream } else { .upstream }
}

// refresh returns the cursor clamped to `p`'s text.
pub fn (c Cursor) refresh(p &ShapedParagraph) Cursor {
	return Cursor.from_byte_index(p, c.index, c.affinity)
}

// previous_visual returns the cursor one cluster boundary to the left.
pub fn (c Cursor) previous_visual(p &ShapedParagraph) Cursor {
	pair := c.visual_clusters(p)
	if left := pair.first {
		if right := pair.second {
			if p.is_soft_line_break(left) {
				if left.rtl && c.affinity == .upstream {
					index := if right.rtl { left.text_start } else { left.text_end }
					return Cursor.from_byte_index(p, index, .downstream)
				} else if !left.rtl && c.affinity == .downstream {
					index := if right.rtl { right.text_end } else { right.text_start }
					return Cursor.from_byte_index(p, index, .upstream)
				}
			}
		}
		index := if left.rtl { left.text_end } else { left.text_start }
		return Cursor.from_byte_index(p, index, affinity_for_dir(left.rtl, false))
	}
	return c
}

// next_visual returns the cursor one cluster boundary to the right.
pub fn (c Cursor) next_visual(p &ShapedParagraph) Cursor {
	pair := c.visual_clusters(p)
	if right := pair.second {
		if left := pair.first {
			if p.is_soft_line_break(left) {
				if left.rtl && c.affinity == .downstream {
					index := if right.rtl { right.text_end } else { right.text_start }
					return Cursor.from_byte_index(p, index, .upstream)
				} else if !left.rtl && c.affinity == .upstream {
					index := if right.rtl { right.text_end } else { right.text_start }
					return Cursor.from_byte_index(p, index, .downstream)
				}
			}
		}
		index := if right.rtl { right.text_start } else { right.text_end }
		return Cursor.from_byte_index(p, index, affinity_for_dir(right.rtl, true))
	}
	return c
}

// next_visual_word returns the cursor at the next word boundary to the right.
pub fn (c Cursor) next_visual_word(p &ShapedParagraph) Cursor {
	mut cur := c
	for {
		next := cur.next_visual(p)
		if next == cur {
			break
		}
		cur = next
		pair := cur.visual_clusters(p)
		left := pair.first or { break }
		right := pair.second or { break }
		if left.rtl {
			if left.is_word_boundary() && !left.is_space_or_nbsp() {
				break
			}
		} else if right.is_word_boundary() && !left.is_space_or_nbsp() {
			break
		}
	}
	return cur
}

// previous_visual_word returns the cursor at the previous word boundary to
// the left.
pub fn (c Cursor) previous_visual_word(p &ShapedParagraph) Cursor {
	mut cur := c
	for {
		next := cur.previous_visual(p)
		if next == cur {
			break
		}
		cur = next
		pair := cur.visual_clusters(p)
		left := pair.first or { break }
		right := pair.second or { break }
		if left.rtl {
			if left.is_word_boundary() && (left.is_space_or_nbsp()
				|| (right.is_word_boundary() && !right.is_space_or_nbsp())) {
				break
			}
		} else if right.is_word_boundary() && !right.is_space_or_nbsp() {
			break
		}
	}
	return cur
}

// next_logical_word returns the cursor at the next word start in logical
// order.
pub fn (c Cursor) next_logical_word(p &ShapedParagraph) Cursor {
	pair := c.logical_clusters(p)
	cluster := pair.second or { pair.first or { return c } }
	next := p.next_logical_word(cluster) or { cluster }
	if next.path == cluster.path {
		return Cursor.from_byte_index(p, max_int_value, .downstream)
	}
	return Cursor.from_cluster(p, next, true)
}

// previous_logical_word returns the cursor at the previous word start in
// logical order.
pub fn (c Cursor) previous_logical_word(p &ShapedParagraph) Cursor {
	pair := c.logical_clusters(p)
	cluster := pair.first or { pair.second or { return c } }
	prev := p.previous_logical_word(cluster) or { cluster }
	return Cursor.from_cluster(p, prev, true)
}

// geometry returns the caret rectangle, `width` wide (Parley's
// `Cursor::geometry`).
pub fn (c Cursor) geometry(p &ShapedParagraph, width f32) BoundingBox {
	pair := c.visual_clusters(p)
	if left := pair.first {
		if right := pair.second {
			if p.is_end_of_line(left) {
				if p.is_soft_line_break(left) {
					if (left.rtl && c.affinity == .downstream)
						|| (!left.rtl && c.affinity == .upstream) {
						return cursor_rect(p, left, true, width)
					}
					return cursor_rect(p, right, false, width)
				}
				return cursor_rect(p, right, false, width)
			}
			return cursor_rect(p, left, true, width)
		}
		if left.is_hard_line_break() {
			return last_line_cursor_rect(p, width)
		}
		return cursor_rect(p, left, true, width)
	}
	if right := pair.second {
		return cursor_rect(p, right, false, width)
	}
	return last_line_cursor_rect(p, width)
}

// logical_clusters returns the clusters logically before and after the
// cursor.
pub fn (c Cursor) logical_clusters(p &ShapedParagraph) ClusterPair {
	return ClusterPair{c.upstream_cluster(p), c.downstream_cluster(p)}
}

// visual_clusters returns the clusters visually left and right of the cursor.
pub fn (c Cursor) visual_clusters(p &ShapedParagraph) ClusterPair {
	if c.affinity == .upstream {
		if cl := c.upstream_cluster(p) {
			if cl.rtl {
				return ClusterPair{p.previous_visual(cl), cl}
			}
			return ClusterPair{cl, p.next_visual(cl)}
		}
		if cl := c.downstream_cluster(p) {
			if cl.rtl {
				return ClusterPair{none, cl}
			}
			return ClusterPair{cl, none}
		}
		return ClusterPair{}
	}
	if cl := c.downstream_cluster(p) {
		if cl.rtl {
			return ClusterPair{cl, p.next_visual(cl)}
		}
		return ClusterPair{p.previous_visual(cl), cl}
	}
	if cl := c.upstream_cluster(p) {
		if cl.rtl {
			return ClusterPair{none, cl}
		}
		return ClusterPair{cl, none}
	}
	return ClusterPair{}
}

// line returns the index of the line the caret is drawn on.
pub fn (c Cursor) line(p &ShapedParagraph) ?int {
	g := c.geometry(p, 0)
	return p.line_for_offset(g.y0)
}

fn (c Cursor) upstream_cluster(p &ShapedParagraph) ?LayoutCluster {
	if c.index == 0 {
		return none
	}
	return p.cluster_from_byte_index(c.index - 1)
}

fn (c Cursor) downstream_cluster(p &ShapedParagraph) ?LayoutCluster {
	return p.cluster_from_byte_index(c.index)
}

fn cursor_rect(p &ShapedParagraph, c LayoutCluster, at_end bool, size f32) BoundingBox {
	mut x := p.visual_offset(c) or { 0 }
	if at_end {
		x += c.advance
	}
	m := p.lines[c.path.line_index].metrics
	return BoundingBox{x, m.block_min_coord, x + size, m.block_max_coord}
}

fn last_line_cursor_rect(p &ShapedParagraph, size f32) BoundingBox {
	if p.lines.len == 0 {
		return BoundingBox{}
	}
	m := p.lines.last().metrics
	return BoundingBox{m.offset, m.block_min_coord, m.offset + size, m.block_max_coord}
}
