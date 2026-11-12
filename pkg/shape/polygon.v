// Polygon simplicity (Bevy 0.20 `bevy_shape/src/polygon.rs`): the
// Shamos–Hoey sweep, O(n log n) to find events, linear-time inserts into
// the sweep line.
//
// Bevy keeps the sweep line in a `BTreeMap<Segment, SegmentOrder>` whose
// key order compares only `left.y`, then `right.y`, while equality compares
// `edge_index`. The map uses the order alone, so two edges with the same y
// values are one key: inserting the second keeps the first edge's key and
// replaces its value, and lookups by either edge find it. `SweepLine` below
// is a sorted array with exactly those semantics, so results match Bevy's
// for every input, including degenerate ones.
module shape

import volery.pkg.math
import volery.pkg.math.libm
import volery.pkg.math.ops

enum Endpoint {
	left
	right
}

struct PolySegment {
	edge_index int
	left       math.Vec2
	right      math.Vec2
}

struct SweepLineEvent {
	segment  PolySegment
	endpoint Endpoint
	seq      int // insertion order: Rust's sort is stable
}

fn (e SweepLineEvent) position() math.Vec2 {
	return match e.endpoint {
		.left { e.segment.left }
		.right { e.segment.right }
	}
}

// total_cmp is Rust's `f32::total_cmp`: IEEE 754 totalOrder (-NaN < -inf <
// … < -0 < +0 < … < +inf < +NaN), as -1, 0 or 1.
fn total_cmp(a f32, b f32) int {
	mut x := i32(libm.f32_to_bits(a))
	mut y := i32(libm.f32_to_bits(b))
	x ^= i32(u32(x >> 31) >> 1)
	y ^= i32(u32(y >> 31) >> 1)
	return if x < y {
		-1
	} else if x > y {
		1
	} else {
		0
	}
}

// xy_order orders points from -X to +X, then -Y to +Y.
fn xy_order(a math.Vec2, b math.Vec2) int {
	c := total_cmp(a.x, b.x)
	if c != 0 {
		return c
	}
	return total_cmp(a.y, b.y)
}

// segment_cmp is Bevy's `Ord for Segment`: left.y, then right.y.
fn segment_cmp(a PolySegment, b PolySegment) int {
	c := total_cmp(a.left.y, b.left.y)
	if c != 0 {
		return c
	}
	return total_cmp(a.right.y, b.right.y)
}

fn event_queue(vertices []math.Vec2) []SweepLineEvent {
	mut events := []SweepLineEvent{cap: vertices.len * 2}
	for i in 0 .. vertices.len {
		v1 := vertices[i]
		v2 := if i + 1 < vertices.len { vertices[i + 1] } else { vertices[0] }
		left, right := if xy_order(v1, v2) < 0 { v1, v2 } else { v2, v1 }
		segment := PolySegment{
			edge_index: i
			left:       left
			right:      right
		}
		events << SweepLineEvent{
			segment:  segment
			endpoint: .left
			seq:      events.len
		}
		events << SweepLineEvent{
			segment:  segment
			endpoint: .right
			seq:      events.len
		}
	}
	events.sort_with_compare(fn (a &SweepLineEvent, b &SweepLineEvent) int {
		c := xy_order(a.position(), b.position())
		if c != 0 {
			return c
		}
		return a.seq - b.seq
	})
	return events
}

// SegmentOrder holds the edges above and below one in the sweep line; -1 is none.
struct SegmentOrder {
mut:
	above int = -1
	below int = -1
}

struct SweepEntry {
	key PolySegment
mut:
	ord SegmentOrder
}

struct SweepLine {
	vertices []math.Vec2
mut:
	tree []SweepEntry // sorted by segment_cmp, keys unique under it
}

// lower_bound returns the first index whose key is >= s.
fn (sl &SweepLine) lower_bound(s PolySegment) int {
	mut lo := 0
	mut hi := sl.tree.len
	for lo < hi {
		mid := (lo + hi) / 2
		if segment_cmp(sl.tree[mid].key, s) < 0 {
			lo = mid + 1
		} else {
			hi = mid
		}
	}
	return lo
}

fn (sl &SweepLine) intersects(edge1 int, edge2 int) bool {
	if edge1 < 0 || edge2 < 0 {
		return false
	}
	n := sl.vertices.len
	// Adjacent edges meet at their shared vertex, and an edge meets itself;
	// neither counts.
	if edge1 == edge2 || (edge1 + 1) % n == edge2 || (edge2 + 1) % n == edge1 {
		return false
	}
	s11 := sl.vertices[edge1]
	s12 := if edge1 + 1 < n { sl.vertices[edge1 + 1] } else { sl.vertices[0] }
	s21 := sl.vertices[edge2]
	s22 := if edge2 + 1 < n { sl.vertices[edge2 + 1] } else { sl.vertices[0] }
	if point_side(s11, s12, s21) * point_side(s11, s12, s22) > 0 {
		return false
	}
	if point_side(s21, s22, s11) * point_side(s21, s22, s12) > 0 {
		return false
	}
	return true
}

// add inserts `s` (Bevy's `SweepLine::add`, including `BTreeMap::insert`
// keeping an equal key and replacing its value).
fn (mut sl SweepLine) add(s PolySegment) SegmentOrder {
	i := sl.lower_bound(s)
	mut above := -1
	if i < sl.tree.len {
		sl.tree[i].ord.below = s.edge_index
		above = sl.tree[i].key.edge_index
	}
	mut below := -1
	if i > 0 {
		sl.tree[i - 1].ord.above = s.edge_index
		below = sl.tree[i - 1].key.edge_index
	}
	s_ord := SegmentOrder{
		above: above
		below: below
	}
	if i < sl.tree.len && segment_cmp(sl.tree[i].key, s) == 0 {
		sl.tree[i].ord = s_ord
	} else {
		sl.tree.insert(i, SweepEntry{
			key: s
			ord: s_ord
		})
	}
	return s_ord
}

// find returns the order stored under `s`'s key, or none.
fn (sl &SweepLine) find(s PolySegment) ?SegmentOrder {
	i := sl.lower_bound(s)
	if i < sl.tree.len && segment_cmp(sl.tree[i].key, s) == 0 {
		return sl.tree[i].ord
	}
	return none
}

// remove deletes `s`'s key (Bevy's `SweepLine::remove`; its `range(s..)`
// starts at the key itself).
fn (mut sl SweepLine) remove(s PolySegment) {
	i := sl.lower_bound(s)
	if i >= sl.tree.len || segment_cmp(sl.tree[i].key, s) != 0 {
		return
	}
	s_ord := sl.tree[i].ord
	sl.tree[i].ord.below = s_ord.below
	if i > 0 {
		sl.tree[i - 1].ord.above = s_ord.above
	}
	sl.tree.delete(i)
}

// point_side is 0 when `q` is on the line through `p1` and `p2`, negative
// on one side and positive on the other.
fn point_side(p1 math.Vec2, p2 math.Vec2, q math.Vec2) f32 {
	return (p2.x - p1.x) * (q.y - p1.y) - (q.x - p1.x) * (p2.y - p1.y)
}

// is_polygon_simple reports whether `vertices` (without repeating the first
// at the end) describe a simple polygon: no two edges cross and no vertex
// lies on another edge. Fewer than three vertices count as simple.
pub fn is_polygon_simple(vertices []math.Vec2) bool {
	if vertices.len < 3 {
		return true
	}
	if vertices.len == 3 {
		a, b, c := vertices[0], vertices[1], vertices[2]
		triangle_area := ops.abs(a.x * (b.y - c.y) + b.x * (c.y - a.y) + c.x * (a.y - b.y)) / f32(2)
		return triangle_area > 0
	}
	events := event_queue(vertices)
	mut sweep_line := SweepLine{
		vertices: vertices
	}
	for e in events {
		match e.endpoint {
			.left {
				s := sweep_line.add(e.segment)
				if sweep_line.intersects(e.segment.edge_index, s.above)
					|| sweep_line.intersects(e.segment.edge_index, s.below) {
					return false
				}
			}
			.right {
				if s := sweep_line.find(e.segment) {
					if sweep_line.intersects(s.above, s.below) {
						return false
					}
					sweep_line.remove(e.segment)
				}
			}
		}
	}
	return true
}
