module layout

// Grid internals, ported from Taffy 0.14 `compute/grid/types/`
// (https://github.com/DioxusLabs/taffy, MIT). Origin-zero grid lines are plain
// `int`s: line 0 is the start of the explicit grid and negative lines lie in the
// implicit grid before it.

const max_grid_tracks = 10000
const min_oz_line = -10000
const max_oz_line = 10000

@[inline]
fn clamp_int(v int, lo int, hi int) int {
	return if v < lo {
		lo
	} else if v > hi {
		hi
	} else {
		v
	}
}

@[inline]
fn max_int(a int, b int) int {
	return if a > b { a } else { b }
}

@[inline]
fn min_int(a int, b int) int {
	return if a < b { a } else { b }
}

// into_origin_zero_line converts a 1-based (or negative) CSS grid line.
@[inline]
fn into_origin_zero_line(line int, explicit_track_count int) int {
	explicit_line_count := explicit_track_count + 1
	oz := if line > 0 { line - 1 } else { line + explicit_line_count }
	return clamp_int(oz, min_oz_line, max_oz_line)
}

// OzPlacement is a placement in origin-zero coordinates (a line or a span).
struct OzPlacement {
	kind  GridPlacementKind
	value int
}

// into_origin_zero_placement: spans are clamped to [1, max_grid_tracks] and line 0
// (invalid) behaves as auto.
@[inline]
fn (p GridPlacement) into_origin_zero_placement(explicit_track_count int) OzPlacement {
	return match p.kind {
		.auto {
			OzPlacement{.auto, 0}
		}
		.span {
			OzPlacement{.span, clamp_int(p.value, 1, max_grid_tracks)}
		}
		.line {
			if p.value == 0 {
				OzPlacement{.auto, 0}
			} else {
				OzPlacement{.line, into_origin_zero_line(p.value, explicit_track_count)}
			}
		}
	}
}

struct OzPlacementLine {
	start OzPlacement
	end   OzPlacement
}

struct OzLine {
mut:
	start int
	end   int
}

@[inline]
fn (l OzLine) span() int {
	return max_int(l.end - l.start, 0)
}

@[inline]
fn (l GridPlacementLine) into_origin_zero(explicit_track_count int) OzPlacementLine {
	return OzPlacementLine{l.start.into_origin_zero_placement(explicit_track_count), l.end.into_origin_zero_placement(explicit_track_count)}
}

@[inline]
fn (l OzPlacementLine) is_definite() bool {
	return l.start.kind == .line || l.end.kind == .line
}

fn (l OzPlacementLine) indefinite_span() int {
	if l.start.kind == .span {
		return l.start.value
	}
	if l.end.kind == .span {
		return l.end.value
	}
	return 1
}

fn (l OzPlacementLine) resolve_definite_grid_lines() OzLine {
	s := l.start
	e := l.end
	if s.kind == .line && e.kind == .line {
		if s.value == e.value {
			return OzLine{s.value, s.value + 1}
		}
		return OzLine{min_int(s.value, e.value), max_int(s.value, e.value)}
	}
	if s.kind == .line {
		return if e.kind == .span {
			OzLine{s.value, s.value + e.value}
		} else {
			OzLine{s.value, s.value + 1}
		}
	}
	// End is a line
	return if s.kind == .span {
		OzLine{e.value - s.value, e.value}
	} else {
		OzLine{e.value - 1, e.value}
	}
}

// resolve_absolutely_positioned_grid_tracks returns optional lines (`has_*` false
// for none).
fn (l OzPlacementLine) resolve_absolutely_positioned_grid_tracks() (bool, int, bool, int) {
	s := l.start
	e := l.end
	if s.kind == .line && e.kind == .line {
		if s.value == e.value {
			return true, s.value, true, s.value + 1
		}
		return true, min_int(s.value, e.value), true, max_int(s.value, e.value)
	}
	if s.kind == .line && e.kind == .span {
		return true, s.value, true, s.value + e.value
	}
	if s.kind == .line && e.kind == .auto {
		return true, s.value, false, 0
	}
	if s.kind == .span && e.kind == .line {
		return true, e.value - s.value, true, e.value
	}
	if s.kind == .auto && e.kind == .line {
		return false, 0, true, e.value
	}
	return false, 0, false, 0
}

// TrackCounts is the number of negative implicit, explicit and positive implicit
// tracks in one axis.
struct TrackCounts {
mut:
	negative_implicit int
	explicit          int
	positive_implicit int
}

@[inline]
fn (c TrackCounts) len() int {
	return c.negative_implicit + c.explicit + c.positive_implicit
}

@[inline]
fn (c TrackCounts) implicit_start_line() int {
	return -c.negative_implicit
}

@[inline]
fn (c TrackCounts) implicit_end_line() int {
	return c.explicit + c.positive_implicit
}

@[inline]
fn (c TrackCounts) oz_line_to_next_track(line int) int {
	return line + c.negative_implicit
}

@[inline]
fn (c TrackCounts) track_to_prev_oz_line(index int) int {
	return index - c.negative_implicit
}

// try_into_track_vec_index maps a line to its index in the track vector (tracks
// and gutters interleaved), or -1 when out of range.
@[inline]
fn (c TrackCounts) try_into_track_vec_index(line int) int {
	if line < -c.negative_implicit || line > c.explicit + c.positive_implicit {
		return -1
	}
	return 2 * (line + c.negative_implicit)
}

@[inline]
fn implied_negative_implicit_tracks(line int) int {
	return if line < 0 { -line } else { 0 }
}

@[inline]
fn implied_positive_implicit_tracks(line int, explicit_track_count int) int {
	return if line > explicit_track_count { line - explicit_track_count } else { 0 }
}

// Cell occupancy ----------------------------------------------------------------

enum CellOccupancyState {
	unoccupied
	definitely_placed
	auto_placed
}

struct OccupiedInterval {
mut:
	start int
	end   int
	state CellOccupancyState
}

@[inline]
fn (i OccupiedInterval) overlaps(start int, end int) bool {
	return i.start < end && i.end > start
}

// TrackIntervals are the occupied cells of one track as sorted, disjoint runs.
struct TrackIntervals {
mut:
	intervals []OccupiedInterval
}

fn (mut t TrackIntervals) paint(start int, end int, state CellOccupancyState) {
	if start >= end {
		return
	}
	// Fast path: the range lies after all existing intervals
	if t.intervals.len == 0 {
		t.intervals << OccupiedInterval{start, end, state}
		return
	}
	last := t.intervals.last()
	if last.end <= start {
		if last.state == state && last.end == start {
			t.intervals[t.intervals.len - 1].end = end
		} else {
			t.intervals << OccupiedInterval{start, end, state}
		}
		return
	}
	mut result := []OccupiedInterval{cap: t.intervals.len + 2}
	for iv in t.intervals {
		if iv.end <= start {
			result << iv
		} else if iv.start < start {
			result << OccupiedInterval{iv.start, start, iv.state}
		}
	}
	if result.len > 0 && result.last().state == state && result.last().end == start {
		result[result.len - 1].end = end
	} else {
		result << OccupiedInterval{start, end, state}
	}
	for iv in t.intervals {
		trimmed := if iv.start >= end {
			iv
		} else if iv.end > end {
			OccupiedInterval{end, iv.end, iv.state}
		} else {
			continue
		}
		if result.len > 0 && result.last().state == trimmed.state
			&& result.last().end == trimmed.start {
			result[result.len - 1].end = trimmed.end
		} else {
			result << trimmed
		}
	}
	t.intervals = result
}

// collision_extent is the last cell of the last interval overlapping the range,
// or `none`.
fn (t &TrackIntervals) collision_extent(start int, end int) ?int {
	for i := t.intervals.len - 1; i >= 0; i-- {
		if t.intervals[i].overlaps(start, end) {
			return t.intervals[i].end - 1
		}
	}
	return none
}

fn (t &TrackIntervals) last_of_state(state CellOccupancyState) ?int {
	for i := t.intervals.len - 1; i >= 0; i-- {
		if t.intervals[i].state == state {
			return t.intervals[i].end - 1
		}
	}
	return none
}

// CellOccupancyMatrix records which cells are occupied, per row and per column.
struct CellOccupancyMatrix {
mut:
	columns          TrackCounts
	rows             TrackCounts
	row_intervals    []TrackIntervals
	column_intervals []TrackIntervals
}

fn new_cell_occupancy_matrix(columns TrackCounts, rows TrackCounts) CellOccupancyMatrix {
	return CellOccupancyMatrix{
		columns:          columns
		rows:             rows
		row_intervals:    []TrackIntervals{len: rows.len()}
		column_intervals: []TrackIntervals{len: columns.len()}
	}
}

@[inline]
fn (m &CellOccupancyMatrix) track_counts(axis AbsoluteAxis) TrackCounts {
	return if axis == .horizontal { m.columns } else { m.rows }
}

@[inline]
fn (m &CellOccupancyMatrix) track_lists(axis AbsoluteAxis) []TrackIntervals {
	return if axis == .horizontal { m.column_intervals } else { m.row_intervals }
}

fn (mut m CellOccupancyMatrix) expand_to_fit_range(row_span OzLine, col_span OzLine) {
	req_negative_rows := max_int(-m.rows.negative_implicit - row_span.start, 0)
	req_positive_rows := max_int(row_span.end - m.rows.implicit_end_line(), 0)
	req_negative_cols := max_int(-m.columns.negative_implicit - col_span.start, 0)
	req_positive_cols := max_int(col_span.end - m.columns.implicit_end_line(), 0)
	// Intervals are in origin-zero coordinates, so they do not need to shift.
	if req_negative_rows > 0 {
		mut v := []TrackIntervals{len: req_negative_rows}
		v << m.row_intervals
		m.row_intervals = v
	}
	for _ in 0 .. req_positive_rows {
		m.row_intervals << TrackIntervals{}
	}
	if req_negative_cols > 0 {
		mut v := []TrackIntervals{len: req_negative_cols}
		v << m.column_intervals
		m.column_intervals = v
	}
	for _ in 0 .. req_positive_cols {
		m.column_intervals << TrackIntervals{}
	}
	m.rows.negative_implicit += req_negative_rows
	m.rows.positive_implicit += req_positive_rows
	m.columns.negative_implicit += req_negative_cols
	m.columns.positive_implicit += req_positive_cols
}

fn (mut m CellOccupancyMatrix) mark_area_as(primary_axis AbsoluteAxis, primary_span OzLine, secondary_span OzLine, value CellOccupancyState) {
	row_span := if primary_axis == .horizontal { secondary_span } else { primary_span }
	col_span := if primary_axis == .horizontal { primary_span } else { secondary_span }
	m.expand_to_fit_range(row_span, col_span)
	for r in m.rows.oz_line_to_next_track(row_span.start) .. m.rows.oz_line_to_next_track(row_span.end) {
		m.row_intervals[r].paint(col_span.start, col_span.end, value)
	}
	for c in m.columns.oz_line_to_next_track(col_span.start) .. m.columns.oz_line_to_next_track(col_span.end) {
		m.column_intervals[c].paint(row_span.start, row_span.end, value)
	}
}

// line_area_collision_jump returns the line just past the furthest collision in
// the area, or `none` when the area is free.
fn (m &CellOccupancyMatrix) line_area_collision_jump(primary_axis AbsoluteAxis, primary_span OzLine, secondary_span OzLine) ?int {
	secondary_axis := primary_axis.other_axis()
	lists := if secondary_axis == .horizontal { m.column_intervals } else { m.row_intervals }
	counts := m.track_counts(secondary_axis)
	start := max_int(counts.oz_line_to_next_track(secondary_span.start), 0)
	end := min_int(counts.oz_line_to_next_track(secondary_span.end), lists.len)
	mut found := false
	mut extent := 0
	for i in start .. end {
		cell := lists[i].collision_extent(primary_span.start, primary_span.end) or { continue }
		if !found || cell > extent {
			extent = cell
		}
		found = true
	}
	if !found {
		return none
	}
	return extent + 1
}

fn (m &CellOccupancyMatrix) occupied_track_jump(axis AbsoluteAxis, span OzLine) ?int {
	counts := m.track_counts(axis)
	lists := if axis == .horizontal { m.column_intervals } else { m.row_intervals }
	start := max_int(counts.oz_line_to_next_track(span.start), 0)
	end := min_int(counts.oz_line_to_next_track(span.end), lists.len)
	for i := end - 1; i >= start; i-- {
		if lists[i].intervals.len > 0 {
			return counts.track_to_prev_oz_line(i) + 1
		}
	}
	return none
}

fn (m &CellOccupancyMatrix) row_is_occupied(index int) bool {
	return index < m.row_intervals.len && m.row_intervals[index].intervals.len > 0
}

fn (m &CellOccupancyMatrix) column_is_occupied(index int) bool {
	return index < m.column_intervals.len && m.column_intervals[index].intervals.len > 0
}

fn (m &CellOccupancyMatrix) last_of_type(track_type AbsoluteAxis, start_at int, kind CellOccupancyState) ?int {
	other := track_type.other_axis()
	counts := m.track_counts(other)
	lists := if other == .horizontal { m.column_intervals } else { m.row_intervals }
	idx := counts.oz_line_to_next_track(start_at)
	if idx < 0 || idx >= lists.len {
		return none
	}
	return lists[idx].last_of_state(kind)
}

// Tracks ---------------------------------------------------------------------

enum GridTrackKind {
	track
	gutter
}

struct GridTrack {
mut:
	kind                          GridTrackKind
	is_collapsed                  bool
	min                           Dimension
	max                           Dimension
	offset                        f32
	base_size                     f32
	growth_limit                  f32
	content_alignment_adjustment  f32
	item_incurred_increase        f32
	base_size_planned_increase    f32
	growth_limit_planned_increase f32
	infinitely_growable           bool
}

@[inline]
fn new_grid_track(f TrackSizingFunction) GridTrack {
	return GridTrack{
		kind: .track
		min:  f.min
		max:  f.max
	}
}

@[inline]
fn new_gutter(gap Dimension) GridTrack {
	return GridTrack{
		kind: .gutter
		min:  gap
		max:  gap
	}
}

@[inline]
fn (mut t GridTrack) collapse() {
	t.is_collapsed = true
	t.min = dim_zero
	t.max = dim_zero
}

@[inline]
fn (t &GridTrack) is_flexible() bool {
	return t.max.kind == .fr
}

@[inline]
fn (t &GridTrack) uses_percentage() bool {
	return t.min.uses_percentage() || t.max.uses_percentage()
}

@[inline]
fn (t &GridTrack) has_intrinsic_sizing_function() bool {
	return t.min.is_intrinsic() || t.max.is_intrinsic()
}

@[inline]
fn (t &GridTrack) fit_content_limit(axis_available_grid_space f32) f32 {
	return match t.max.kind {
		.fit_content_px {
			t.max.value
		}
		.fit_content_percent {
			if is_some(axis_available_grid_space) {
				axis_available_grid_space * t.max.value
			} else {
				inf_f32
			}
		}
		else {
			inf_f32
		}
	}
}

@[inline]
fn (t &GridTrack) fit_content_limited_growth_limit(axis_available_grid_space f32) f32 {
	return f32_min(t.growth_limit, t.fit_content_limit(axis_available_grid_space))
}

@[inline]
fn (t &GridTrack) flex_factor() f32 {
	return if t.max.kind == .fr { t.max.value } else { f32(0) }
}

// Items ----------------------------------------------------------------------

struct GridItem {
mut:
	node                     NodeId
	source_order             int
	row                      OzLine
	column                   OzLine
	is_compressible_replaced bool
	overflow                 OverflowPoint
	box_sizing               BoxSizing
	size                     DimensionSize
	min_size                 DimensionSize
	max_size                 DimensionSize
	aspect_ratio             f32
	padding                  DimensionRect
	border                   DimensionRect
	margin                   DimensionRect
	align_self               AlignItems
	justify_self             AlignItems
	baseline                 f32 = none_f32
	baseline_shim            f32
	row_indexes              OzLine
	column_indexes           OzLine
	crosses_flexible_row     bool
	crosses_flexible_column  bool
	crosses_intrinsic_row    bool
	crosses_intrinsic_column bool
	// Caches valid for a single run of the track sizing algorithm
	has_grid_area_size_cache       bool
	grid_area_size_cache           Size
	min_content_contribution_cache Size = size_none
	minimum_contribution_cache     Size = size_none
	max_content_contribution_cache Size = size_none
	y_position                     f32
	height                         f32
}

fn new_grid_item(node NodeId, col_span OzLine, row_span OzLine, style &Style, parent_align_items AlignItems, parent_justify_items AlignItems, source_order int) GridItem {
	return GridItem{
		node:                     node
		source_order:             source_order
		row:                      row_span
		column:                   col_span
		is_compressible_replaced: style.item_is_replaced
		overflow:                 style.overflow
		box_sizing:               style.box_sizing
		size:                     style.size
		min_size:                 style.min_size
		max_size:                 style.max_size
		aspect_ratio:             style.aspect_ratio
		padding:                  style.padding
		border:                   style.border
		margin:                   style.margin
		align_self:               style.align_self or { parent_align_items }
		justify_self:             style.justify_self or { parent_justify_items }
	}
}

@[inline]
fn (i &GridItem) has_auto_block_margin() bool {
	return i.margin.top.is_auto() || i.margin.bottom.is_auto()
}

@[inline]
fn (i &GridItem) has_cyclic_block_size_dependency() bool {
	return i.size.height.uses_percentage() && (i.crosses_intrinsic_row || i.crosses_flexible_row)
}

@[inline]
fn (i &GridItem) participates_in_baseline_alignment() bool {
	return i.align_self.keyword == .baseline && !i.has_auto_block_margin()
		&& !i.has_cyclic_block_size_dependency()
}

@[inline]
fn (i &GridItem) placement(axis AbstractAxis) OzLine {
	return if axis == .block { i.row } else { i.column }
}

@[inline]
fn (i &GridItem) placement_indexes(axis AbstractAxis) OzLine {
	return if axis == .block { i.row_indexes } else { i.column_indexes }
}

// track_range_excluding_lines is the range of track (non-gutter) indexes spanned.
@[inline]
fn (i &GridItem) track_range_excluding_lines(axis AbstractAxis) (int, int) {
	idx := i.placement_indexes(axis)
	return idx.start + 1, idx.end
}

@[inline]
fn (i &GridItem) span(axis AbstractAxis) int {
	return if axis == .block { i.row.span() } else { i.column.span() }
}

@[inline]
fn (i &GridItem) crosses_flexible_track(axis AbstractAxis) bool {
	return if axis == .inline { i.crosses_flexible_column } else { i.crosses_flexible_row }
}

@[inline]
fn (i &GridItem) crosses_intrinsic_track(axis AbstractAxis) bool {
	return if axis == .inline { i.crosses_intrinsic_column } else { i.crosses_intrinsic_row }
}
