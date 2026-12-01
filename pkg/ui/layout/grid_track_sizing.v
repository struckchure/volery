module layout

// The grid track sizing algorithm and grid item contributions, ported from Taffy
// 0.14 `compute/grid/track_sizing.rs` and `compute/grid/types/grid_item.rs`
// (https://github.com/DioxusLabs/taffy, MIT), following
// https://www.w3.org/TR/css-grid-1/#algo-track-sizing. Taffy's predicate and limit
// closures are enums here.

// Item contributions -----------------------------------------------------------

// grid_area_size_for is the definite size of the item's grid area: in `axis` only
// from fixed tracks, in the other axis from the track size estimates (base sizes
// when `by_base`, else definite max track sizes).
fn grid_area_size_for(item &GridItem, axis AbstractAxis, axis_tracks []GridTrack, other_axis_tracks []GridTrack, available_space Size, by_base bool) Size {
	mut size := size_none
	a0, a1 := item.track_range_excluding_lines(axis)
	basis := available_space.get(axis)
	mut sum := f32(0)
	for i in a0 .. a1 {
		tr := &axis_tracks[i]
		min := tr.min.definite_value(basis)
		max := tr.max.definite_value(basis)
		if is_none(min) || is_none(max) || min != max {
			sum = none_f32
			break
		}
		sum += tr.base_size
	}
	size.set(axis, sum)
	other := axis.other()
	b0, b1 := item.track_range_excluding_lines(other)
	other_basis := available_space.get(other)
	mut osum := f32(0)
	for i in b0 .. b1 {
		tr := &other_axis_tracks[i]
		est := if by_base { tr.base_size } else { tr.max.definite_value(other_basis) }
		if is_none(est) {
			osum = none_f32
			break
		}
		osum += est + tr.content_alignment_adjustment
	}
	size.set(other, osum)
	return size
}

// grid_margins_axis_sums is Taffy's `margins_axis_sums_with_baseline_shims`.
@[inline]
fn grid_margins_axis_sums(item &GridItem, inner_node_width f32) Size {
	return Size{
		width:  item.margin.left.resolve_or_zero(0) + item.margin.right.resolve_or_zero(0)
		height: item.margin.top.resolve_or_zero(inner_node_width) + item.baseline_shim +
			item.margin.bottom.resolve_or_zero(inner_node_width)
	}
}

fn grid_item_known_dimensions(item &GridItem, grid_area_size Size) Size {
	margins := grid_margins_axis_sums(item, grid_area_size.width)
	aspect_ratio := item.aspect_ratio
	// Percentage padding and border resolve against the grid area's width.
	padding := item.padding.resolve_or_zero(grid_area_size.width)
	border := item.border.resolve_or_zero(grid_area_size.width)
	adjust := box_sizing_adjustment(item.box_sizing, (padding + border).sum_axes())
	inherent_size := item.size.maybe_resolve(grid_area_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
	min_size := item.min_size.maybe_resolve(grid_area_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
	max_size := item.max_size.maybe_resolve(grid_area_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
	area_minus_margins := grid_area_size.maybe_sub(margins)

	mut width := inherent_size.width
	if is_none(width) {
		if item.size.width.is_sizing_keyword() {
			// A sizing keyword is not auto, so it does not stretch.
			r := resolve_sizing_keyword(item.size.width, area_minus_margins.width, grid_area_size.width)
			if r.kind == .exact {
				width = r.exact
			}
		} else if !item.margin.left.is_auto() && !item.margin.right.is_auto()
			&& item.justify_self == align_stretch {
			width = area_minus_margins.width
		}
	}
	mut s := Size{width, inherent_size.height}.maybe_apply_aspect_ratio(aspect_ratio)
	if is_none(s.height) {
		if item.size.height.is_sizing_keyword() {
			r := resolve_sizing_keyword(item.size.height, area_minus_margins.height, grid_area_size.height)
			if r.kind == .exact {
				s.height = r.exact
			}
		} else if !item.margin.top.is_auto() && !item.margin.bottom.is_auto()
			&& item.align_self == align_stretch {
			s.height = area_minus_margins.height
		}
	}
	return s.maybe_apply_aspect_ratio(aspect_ratio).maybe_clamp(min_size, max_size)
}

fn grid_keyword_adjusted_available_space(item &GridItem, grid_area_size Size, available_space AvailableSize) AvailableSize {
	if !item.size.width.is_sizing_keyword() && !item.size.height.is_sizing_keyword() {
		return available_space
	}
	margins := grid_margins_axis_sums(item, grid_area_size.width)
	mut adjusted := available_space
	for axis in [AbstractAxis.inline, .block] {
		size_style := item.size.get(axis)
		if !size_style.is_sizing_keyword() {
			continue
		}
		stretch_size := maybe_sub(grid_area_size.get(axis), margins.get(axis))
		r := resolve_sizing_keyword(size_style, stretch_size, grid_area_size.get(axis))
		if r.kind == .measure {
			if axis == .inline {
				adjusted.width = r.available
			} else {
				adjusted.height = r.available
			}
		}
	}
	return adjusted
}

fn (mut t LayoutTree) grid_item_content_contribution(item &GridItem, axis AbstractAxis, grid_area_size Size, available_space Size, fallback AvailableSpace) f32 {
	known_dimensions := grid_item_known_dimensions(item, grid_area_size)
	avail := AvailableSize{
		width:  if is_some(available_space.width) {
			definite(available_space.width)
		} else {
			fallback
		}
		height: if is_some(available_space.height) {
			definite(available_space.height)
		} else {
			fallback
		}
	}
	// The child sees the grid area as its containing block.
	return t.measure_child_size(item.node, known_dimensions, grid_area_size, grid_keyword_adjusted_available_space(item,
		grid_area_size, avail), .inherent_size, axis.as_abs_naive(), line_false)
}

@[inline]
fn (mut t LayoutTree) grid_item_min_content_contribution(item &GridItem, axis AbstractAxis, grid_area_size Size, available_space Size) f32 {
	return t.grid_item_content_contribution(item, axis, grid_area_size, available_space,
		min_content)
}

@[inline]
fn (mut t LayoutTree) grid_item_max_content_contribution(item &GridItem, axis AbstractAxis, grid_area_size Size, available_space Size) f32 {
	return t.grid_item_content_contribution(item, axis, grid_area_size, available_space,
		max_content)
}

fn (mut t LayoutTree) grid_item_min_content_contribution_cached(mut item GridItem, axis AbstractAxis, grid_area_size Size, available_space Size) f32 {
	cached := item.min_content_contribution_cache.get(axis)
	if is_some(cached) {
		return cached
	}
	v := t.grid_item_min_content_contribution(item, axis, grid_area_size, available_space)
	item.min_content_contribution_cache.set(axis, v)
	return v
}

fn (mut t LayoutTree) grid_item_max_content_contribution_cached(mut item GridItem, axis AbstractAxis, grid_area_size Size, available_space Size) f32 {
	cached := item.max_content_contribution_cache.get(axis)
	if is_some(cached) {
		return cached
	}
	v := t.grid_item_max_content_contribution(item, axis, grid_area_size, available_space)
	item.max_content_contribution_cache.set(axis, v)
	return v
}

// spanned_track_limit is the sum of the spanned tracks' definite limits (or unset).
fn spanned_track_limit(item &GridItem, axis AbstractAxis, tracks []GridTrack, axis_parent_size f32, fixed_only bool) f32 {
	s, e := item.track_range_excluding_lines(axis)
	mut sum := f32(0)
	for i in s .. e {
		v := if fixed_only {
			tracks[i].max.definite_value(axis_parent_size)
		} else {
			tracks[i].max.definite_limit(axis_parent_size)
		}
		if is_none(v) {
			return none_f32
		}
		sum += v
	}
	return sum
}

fn (mut t LayoutTree) grid_item_minimum_contribution(mut item GridItem, axis AbstractAxis, axis_tracks []GridTrack, grid_area_size Size, inner_node_size Size) f32 {
	padding := item.padding.resolve_or_zero(grid_area_size.width)
	border := item.border.resolve_or_zero(grid_area_size.width)
	adjust := box_sizing_adjustment(item.box_sizing, (padding + border).sum_axes())
	mut v := item.size.maybe_resolve(grid_area_size).maybe_apply_aspect_ratio(item.aspect_ratio).maybe_add(adjust).get(axis)
	if is_some(v) {
		return v
	}
	v = item.min_size.maybe_resolve(grid_area_size).maybe_apply_aspect_ratio(item.aspect_ratio).maybe_add(adjust).get(axis)
	if is_some(v) {
		return v
	}
	v = item.overflow.get(axis).maybe_into_automatic_min_size()
	if is_some(v) {
		return v
	}
	// Automatic minimum size (css-grid-1 §6.6): content-based when the item spans an
	// auto-minimum track and, spanning several tracks, none is flexible. Taffy checks
	// all tracks of the axis here.
	s, e := item.track_range_excluding_lines(axis)
	mut spans_auto_min_track := false
	mut spans_a_flexible_track := false
	for tr in axis_tracks {
		if tr.min.is_auto() {
			spans_auto_min_track = true
		}
		if tr.max.is_fr() {
			spans_a_flexible_track = true
		}
	}
	only_span_one_track := e - s == 1
	if !(spans_auto_min_track && (only_span_one_track || !spans_a_flexible_track)) {
		return 0
	}
	mut minimum := t.grid_item_min_content_contribution_cached(mut item, axis, grid_area_size,
		grid_area_size)
	// A compressible replaced element's suggestion is capped by its definite sizes.
	if item.is_compressible_replaced {
		minimum = maybe_min(maybe_min(minimum, item.size.get(axis).maybe_resolve(0)), item.max_size.get(axis).maybe_resolve(0))
	}
	// Clamped by the fixed max track sizing functions of the spanned tracks.
	limit := spanned_track_limit(item, axis, axis_tracks, inner_node_size.get(axis), true)
	return maybe_min(minimum, limit)
}

fn (mut t LayoutTree) grid_item_minimum_contribution_cached(mut item GridItem, axis AbstractAxis, axis_tracks []GridTrack, grid_area_size Size, inner_node_size Size) f32 {
	cached := item.minimum_contribution_cache.get(axis)
	if is_some(cached) {
		return cached
	}
	v := t.grid_item_minimum_contribution(mut item, axis, axis_tracks, grid_area_size,
		inner_node_size)
	item.minimum_contribution_cache.set(axis, v)
	return v
}

// IntrinsicSizeMeasurer computes item contributions (including margins) for one
// run of the track sizing algorithm.
struct IntrinsicSizeMeasurer {
	axis            AbstractAxis
	inner_node_size Size
	by_base         bool
}

fn (m &IntrinsicSizeMeasurer) grid_area_size(mut item GridItem, axis_tracks []GridTrack, other_axis_tracks []GridTrack) Size {
	if item.has_grid_area_size_cache {
		return item.grid_area_size_cache
	}
	s := grid_area_size_for(item, m.axis, axis_tracks, other_axis_tracks, m.inner_node_size,
		m.by_base)
	item.has_grid_area_size_cache = true
	item.grid_area_size_cache = s
	return s
}

fn (mut t LayoutTree) measurer_min_content(m &IntrinsicSizeMeasurer, mut item GridItem, axis_tracks []GridTrack, other_axis_tracks []GridTrack) f32 {
	gas := m.grid_area_size(mut item, axis_tracks, other_axis_tracks)
	avail := gas.with(m.axis, none_f32)
	margins := grid_margins_axis_sums(item, avail.width)
	return t.grid_item_min_content_contribution_cached(mut item, m.axis, gas, avail) +
		margins.get(m.axis)
}

fn (mut t LayoutTree) measurer_max_content(m &IntrinsicSizeMeasurer, mut item GridItem, axis_tracks []GridTrack, other_axis_tracks []GridTrack) f32 {
	gas := m.grid_area_size(mut item, axis_tracks, other_axis_tracks)
	avail := gas.with(m.axis, none_f32)
	margins := grid_margins_axis_sums(item, avail.width)
	return t.grid_item_max_content_contribution_cached(mut item, m.axis, gas, avail) +
		margins.get(m.axis)
}

fn (mut t LayoutTree) measurer_minimum(m &IntrinsicSizeMeasurer, mut item GridItem, axis_tracks []GridTrack, other_axis_tracks []GridTrack) f32 {
	gas := m.grid_area_size(mut item, axis_tracks, other_axis_tracks)
	avail := gas.with(m.axis, none_f32)
	margins := grid_margins_axis_sums(item, avail.width)
	return t.grid_item_minimum_contribution_cached(mut item, m.axis, axis_tracks, gas, m.inner_node_size) +
		margins.get(m.axis)
}

// Setup ----------------------------------------------------------------------

fn resolve_item_track_indexes(mut items []GridItem, column_counts TrackCounts, row_counts TrackCounts) {
	for mut it in items {
		it.column_indexes = OzLine{column_counts.try_into_track_vec_index(it.column.start), column_counts.try_into_track_vec_index(it.column.end)}
		it.row_indexes = OzLine{row_counts.try_into_track_vec_index(it.row.start), row_counts.try_into_track_vec_index(it.row.end)}
	}
}

fn determine_if_item_crosses_flexible_or_intrinsic_tracks(mut items []GridItem, columns []GridTrack, rows []GridTrack) {
	for mut it in items {
		c0, c1 := it.track_range_excluding_lines(.inline)
		r0, r1 := it.track_range_excluding_lines(.block)
		it.crosses_flexible_column = false
		it.crosses_intrinsic_column = false
		it.crosses_flexible_row = false
		it.crosses_intrinsic_row = false
		for i in c0 .. c1 {
			it.crosses_flexible_column = it.crosses_flexible_column || columns[i].is_flexible()
			it.crosses_intrinsic_column = it.crosses_intrinsic_column
				|| columns[i].has_intrinsic_sizing_function()
		}
		for i in r0 .. r1 {
			it.crosses_flexible_row = it.crosses_flexible_row || rows[i].is_flexible()
			it.crosses_intrinsic_row = it.crosses_intrinsic_row || rows[i].has_intrinsic_sizing_function()
		}
	}
}

// compute_alignment_gutter_adjustment is the extra size each spanned gutter gets
// in the other axis' estimate from distributed content alignment.
fn compute_alignment_gutter_adjustment(alignment AlignContent, axis_inner_node_size f32, by_base bool, tracks []GridTrack) f32 {
	if tracks.len <= 1 {
		return 0
	}
	outer_gutter_weight := match alignment.keyword {
		.start, .flex_start, .end, .flex_end, .center, .space_around, .space_evenly { 1 }
		.stretch, .space_between { 0 }
	}
	inner_gutter_weight := match alignment.keyword {
		.space_between, .space_evenly { 1 }
		.space_around { 2 }
		else { 0 }
	}
	if inner_gutter_weight == 0 || is_none(axis_inner_node_size) {
		return 0
	}
	mut track_size_sum := f32(0)
	for tr in tracks {
		est := if by_base { tr.base_size } else { tr.max.definite_value(axis_inner_node_size) }
		if is_none(est) {
			track_size_sum = none_f32
			break
		}
		track_size_sum += est
	}
	free_space := if is_some(track_size_sum) {
		f32_max(0, axis_inner_node_size - track_size_sum)
	} else {
		f32(0)
	}
	weighted_track_count := ((tracks.len - 3) / 2) * inner_gutter_weight + 2 * outer_gutter_weight
	return (free_space / f32(weighted_track_count)) * f32(inner_gutter_weight)
}

// Track sizing algorithm -------------------------------------------------------

// track_sizing_algorithm sizes the tracks of one axis (css-grid-1 §11.3–11.8).
// `by_base` selects base sizes (instead of definite max track sizes) as the
// estimate of the other axis' track sizes.
fn (mut t LayoutTree) track_sizing_algorithm(axis AbstractAxis, axis_min_size f32, axis_max_size f32, axis_alignment AlignContent, other_axis_alignment AlignContent, available_grid_space AvailableSize, inner_node_size Size, mut axis_tracks []GridTrack, mut other_axis_tracks []GridTrack, mut items []GridItem, by_base bool, has_baseline_aligned_item bool) {
	// 11.4 Initialise Track sizes
	percentage_basis := or_f32(inner_node_size.get(axis), axis_min_size)
	initialize_track_sizes(mut axis_tracks, percentage_basis)

	// 11.5.1 Shim item baselines
	if has_baseline_aligned_item {
		t.resolve_item_baselines(axis, mut items, inner_node_size)
	}

	// Tracks with a fixed min and base size == growth limit are already final.
	mut all_final := true
	for tr in axis_tracks {
		if !(tr.base_size == tr.growth_limit && is_some(tr.min.definite_value(percentage_basis))) {
			all_final = false
			break
		}
	}
	if all_final {
		return
	}

	// Extra size added to each spanned gutter of the other axis by its alignment.
	gutter_adjustment := compute_alignment_gutter_adjustment(other_axis_alignment, inner_node_size.get(axis.other()),
		by_base, other_axis_tracks)
	if other_axis_tracks.len > 3 {
		for i := 2; i < other_axis_tracks.len; i += 2 {
			other_axis_tracks[i].content_alignment_adjustment = gutter_adjustment
		}
	}

	// 11.5 Resolve Intrinsic Track Sizes
	t.resolve_intrinsic_track_sizes(axis, mut axis_tracks, other_axis_tracks, mut items,
		available_grid_space.get(axis), inner_node_size, by_base)

	// 11.6 Maximise Tracks
	maximise_tracks(mut axis_tracks, inner_node_size.get(axis), available_grid_space.get(axis))

	// The expansion steps only expand into space from the container's size, so
	// definite available space maps to max-content when the size is unknown.
	inner := inner_node_size.get(axis)
	expansion_space := if is_some(inner) {
		definite(inner)
	} else if available_grid_space.get(axis).kind == .min_content {
		min_content
	} else {
		max_content
	}

	// 11.7 Expand Flexible Tracks
	t.expand_flexible_tracks(axis, mut axis_tracks, mut items, axis_min_size, axis_max_size,
		expansion_space)

	// 11.8 Stretch auto Tracks
	if axis_alignment == content_stretch {
		stretch_auto_tracks(mut axis_tracks, axis_min_size, expansion_space)
	}
}

fn initialize_track_sizes(mut tracks []GridTrack, axis_inner_node_size f32) {
	for mut tr in tracks {
		// Fixed min: its size; intrinsic min: zero.
		tr.base_size = or_f32(tr.min.definite_value(axis_inner_node_size), 0)
		// Fixed max: its size; intrinsic or flexible max: infinity.
		tr.growth_limit = or_f32(tr.max.definite_value(axis_inner_node_size), inf_f32)
		if tr.growth_limit < tr.base_size {
			tr.growth_limit = tr.base_size
		}
	}
}

fn (mut t LayoutTree) resolve_item_baselines(axis AbstractAxis, mut items []GridItem, inner_node_size Size) {
	other := axis.other()
	if other == .block {
		stable_sort_items(mut items, fn (a &GridItem, b &GridItem) int {
			return a.row.start - b.row.start
		})
	} else {
		stable_sort_items(mut items, fn (a &GridItem, b &GridItem) int {
			return a.column.start - b.column.start
		})
	}
	mut start := 0
	for start < items.len {
		current := items[start].placement(other).start
		mut end := start
		for end < items.len && items[end].placement(other).start == current {
			end++
		}
		// One or zero baseline-aligned items in a row make alignment a no-op.
		mut count := 0
		for i in start .. end {
			if items[i].participates_in_baseline_alignment() {
				count++
			}
		}
		if count > 1 {
			for i in start .. end {
				if !items[i].participates_in_baseline_alignment() {
					continue
				}
				out := t.perform_child_layout(items[i].node, size_none, inner_node_size,
					available_min_content, .inherent_size, line_false)
				height := out.size.height
				// Scroll containers clamp their baseline to their border box.
				baseline := if items[i].overflow.y.is_scroll_container() {
					f32_max(f32_min(or_f32(out.first_baseline, height), height), 0)
				} else {
					or_f32(out.first_baseline, height)
				}
				items[i].baseline = baseline + items[i].margin.top.resolve_or_zero(inner_node_size.width)
			}
			mut row_max_baseline := f32(0)
			mut first := true
			for i in start .. end {
				if items[i].participates_in_baseline_alignment() {
					b := or_f32(items[i].baseline, 0)
					if first || b > row_max_baseline {
						row_max_baseline = b
					}
					first = false
				}
			}
			for i in start .. end {
				if items[i].participates_in_baseline_alignment() {
					items[i].baseline_shim = row_max_baseline - or_f32(items[i].baseline, 0)
				}
			}
		}
		start = end
	}
}

fn cmp_by_cross_flex_then_span_then_start_inline(a &GridItem, b &GridItem) int {
	return cmp_cross_flex_span_start(a, b, .inline)
}

fn cmp_by_cross_flex_then_span_then_start_block(a &GridItem, b &GridItem) int {
	return cmp_cross_flex_span_start(a, b, .block)
}

fn cmp_cross_flex_span_start(a &GridItem, b &GridItem, axis AbstractAxis) int {
	fa := a.crosses_flexible_track(axis)
	fb := b.crosses_flexible_track(axis)
	if !fa && fb {
		return -1
	}
	if fa && !fb {
		return 1
	}
	pa := a.placement(axis)
	pb := b.placement(axis)
	if pa.span() != pb.span() {
		return pa.span() - pb.span()
	}
	return pa.start - pb.start
}

enum TrackFilter {
	all
	intrinsic_min
	min_or_max_content_min
	max_content_min
	auto_min
	intrinsic_max
	max_content_max
	max_is_intrinsic
	max_is_max_or_fit_content
}

@[inline]
fn (f TrackFilter) matches(tr &GridTrack, inner f32) bool {
	return match f {
		.all { true }
		.intrinsic_min { is_none(tr.min.definite_value(inner)) }
		.min_or_max_content_min { tr.min.is_min_or_max_content() }
		.max_content_min { tr.min.kind == .max_content }
		.auto_min { tr.min.kind == .auto && tr.max.kind != .min_content }
		.intrinsic_max { !tr.max.has_definite_value(inner) }
		.max_content_max {
			tr.max.is_max_content_alike() || (tr.max.uses_percentage() && is_none(inner))
		}
		.max_is_intrinsic { tr.max.is_intrinsic() }
		.max_is_max_or_fit_content { tr.max.is_max_or_fit_content() }
	}
}

enum TrackLimit {
	growth_limit
	fit_content_limited_growth_limit
	infinity
	fit_content_limit
}

@[inline]
fn (l TrackLimit) value(tr &GridTrack, inner f32) f32 {
	return match l {
		.growth_limit { tr.growth_limit }
		.fit_content_limited_growth_limit { tr.fit_content_limited_growth_limit(inner) }
		.infinity { inf_f32 }
		.fit_content_limit { tr.fit_content_limit(inner) }
	}
}

// DistributionTarget selects which tracks get space and how much.
struct DistributionTarget {
	filter    TrackFilter
	flex_only bool
	extra     TrackFilter
	by_flex   bool
	// growth_property: the distributed-to property is the growth limit (or the base
	// size when infinite) instead of the base size.
	growth_property bool
	limit           TrackLimit
}

@[inline]
fn (d &DistributionTarget) affected(tr &GridTrack, inner f32) bool {
	return (!d.flex_only || tr.is_flexible()) && d.filter.matches(tr, inner)
		&& d.extra.matches(tr, inner)
}

@[inline]
fn (d &DistributionTarget) proportion(tr &GridTrack) f32 {
	return if d.by_flex { tr.flex_factor() } else { f32(1) }
}

@[inline]
fn (d &DistributionTarget) property(tr &GridTrack) f32 {
	if d.growth_property {
		return if tr.growth_limit == inf_f32 { tr.base_size } else { tr.growth_limit }
	}
	return tr.base_size
}

// distribute_space_up_to_limits grows the item-incurred increase of the affected
// tracks in [start, end) and returns the space left over.
fn distribute_space_up_to_limits(space_to_distribute f32, mut tracks []GridTrack, start int, end int, d DistributionTarget, inner f32) f32 {
	threshold := f32(0.01)
	mut space := space_to_distribute
	for _ in 0 .. end - start + 1 {
		if space <= threshold {
			break
		}
		mut proportion_sum := f32(0)
		mut min_increase_limit := inf_f32
		mut first := true
		for i in start .. end {
			tr := unsafe { &tracks[i] }
			if !(d.property(tr) + tr.item_incurred_increase < d.limit.value(tr, inner))
				|| !d.affected(tr, inner) {
				continue
			}
			p := d.proportion(tr)
			proportion_sum += p
			v := (d.limit.value(tr, inner) - d.property(tr) - tr.item_incurred_increase) / p
			if first || v < min_increase_limit {
				min_increase_limit = v
			}
			first = false
		}
		if proportion_sum == 0 {
			break
		}
		iteration_increase := f32_min(min_increase_limit, space / proportion_sum)
		for i in start .. end {
			mut tr := unsafe { &tracks[i] }
			if !d.affected(tr, inner) {
				continue
			}
			increase := iteration_increase * d.proportion(tr)
			if increase > 0
				&& d.property(tr) + tr.item_incurred_increase + increase <= d.limit.value(tr, inner) + threshold {
				tr.item_incurred_increase += increase
				space -= increase
			}
		}
	}
	return space
}

// distribute_item_space_to_base_size distributes an item's contribution to the
// base sizes of the affected spanned tracks. `maximum` selects max-content
// contributions (else minimum / min-content).
fn distribute_item_space_to_base_size(is_flex bool, space f32, mut tracks []GridTrack, start int, end int, filter TrackFilter, limit TrackLimit, maximum bool, inner f32) {
	mut d := DistributionTarget{
		filter: filter
		extra:  .all
		limit:  limit
	}
	if is_flex {
		// Distribute by flex factor ratios when the affected tracks' sum is non-zero
		// (as Chrome does), else equally.
		mut flex_factor_sum := f32(0)
		for i in start .. end {
			if tracks[i].is_flexible() && filter.matches(unsafe { &tracks[i] }, inner) {
				flex_factor_sum += tracks[i].flex_factor()
			}
		}
		d = DistributionTarget{
			...d
			flex_only: true
			by_flex:   flex_factor_sum > 0
		}
	}
	// Skip when there is no space or no affected track.
	mut any_affected := false
	for i in start .. end {
		if d.affected(unsafe { &tracks[i] }, inner) {
			any_affected = true
			break
		}
	}
	if space == 0 || !any_affected {
		return
	}
	// 1. Find the space to distribute
	mut track_sizes := f32(0)
	for i in start .. end {
		track_sizes += tracks[i].base_size
	}
	mut extra_space := f32_max(0, space - track_sizes)
	// 2. Distribute space up to limits
	extra_space = distribute_space_up_to_limits(extra_space, mut tracks, start, end, d,
		inner)
	// 3. Distribute space beyond limits: to affected tracks with an intrinsic
	// (minimum) or max-content / fit-content (maximum) max function, else to all
	// affected tracks. Growth limits are ignored but fit-content() still caps.
	if extra_space > 0.000001 {
		mut extra := if maximum {
			TrackFilter.max_is_max_or_fit_content
		} else {
			TrackFilter.max_is_intrinsic
		}
		mut count := 0
		for i in start .. end {
			if d.affected(unsafe { &tracks[i] }, inner) && extra.matches(unsafe { &tracks[i] }, inner) {
				count++
			}
		}
		if count == 0 {
			extra = .all
		}
		distribute_space_up_to_limits(extra_space, mut tracks, start, end, DistributionTarget{
			...d
			extra: extra
			limit: .fit_content_limit
		}, inner)
	}
	// 4. Record the planned increases
	for i in start .. end {
		mut tr := unsafe { &tracks[i] }
		if tr.item_incurred_increase > tr.base_size_planned_increase {
			tr.base_size_planned_increase = tr.item_incurred_increase
		}
		tr.item_incurred_increase = 0
	}
}

fn distribute_item_space_to_growth_limit(space f32, mut tracks []GridTrack, start int, end int, filter TrackFilter, inner f32) {
	mut any_affected := false
	for i in start .. end {
		if filter.matches(unsafe { &tracks[i] }, inner) {
			any_affected = true
			break
		}
	}
	if space == 0 || !any_affected {
		return
	}
	// 1. Find the space to distribute
	mut track_sizes := f32(0)
	for i in start .. end {
		tr := unsafe { &tracks[i] }
		track_sizes += if tr.growth_limit == inf_f32 { tr.base_size } else { tr.growth_limit }
	}
	extra_space := f32_max(0, space - track_sizes)
	// 2. All space goes to tracks with infinite limits, if any.
	mut growable := 0
	for i in start .. end {
		tr := unsafe { &tracks[i] }
		if filter.matches(tr, inner)
			&& (tr.infinitely_growable || tr.fit_content_limited_growth_limit(inner) == inf_f32) {
			growable++
		}
	}
	if growable > 0 {
		inc := extra_space / f32(growable)
		for i in start .. end {
			mut tr := unsafe { &tracks[i] }
			if filter.matches(tr, inner)
				&& (tr.infinitely_growable || tr.fit_content_limited_growth_limit(inner) == inf_f32) {
				tr.item_incurred_increase = inc
			}
		}
	} else {
		// 3. Distribute space beyond limits to all affected tracks.
		distribute_space_up_to_limits(extra_space, mut tracks, start, end, DistributionTarget{
			filter:          filter
			extra:           .all
			growth_property: true
			limit:           .fit_content_limit
		}, inner)
	}
	// 4. Record the planned increases
	for i in start .. end {
		mut tr := unsafe { &tracks[i] }
		if tr.item_incurred_increase > tr.growth_limit_planned_increase {
			tr.growth_limit_planned_increase = tr.item_incurred_increase
		}
		tr.item_incurred_increase = 0
	}
}

fn flush_planned_base_size_increases(mut tracks []GridTrack) {
	for mut tr in tracks {
		tr.base_size += tr.base_size_planned_increase
		tr.base_size_planned_increase = 0
	}
}

fn flush_planned_growth_limit_increases(mut tracks []GridTrack, set_infinitely_growable bool) {
	for mut tr in tracks {
		if tr.growth_limit_planned_increase > 0 {
			tr.growth_limit = if tr.growth_limit == inf_f32 {
				tr.base_size + tr.growth_limit_planned_increase
			} else {
				tr.growth_limit + tr.growth_limit_planned_increase
			}
			tr.infinitely_growable = set_infinitely_growable
		} else {
			tr.infinitely_growable = false
		}
		tr.growth_limit_planned_increase = 0
	}
}

fn crossed_flex_factor_sum(tracks []GridTrack, start int, end int) f32 {
	mut s := f32(0)
	for i in start .. end {
		if tracks[i].is_flexible() {
			s += tracks[i].flex_factor()
		}
	}
	return s
}

fn inflexible_base_sizes(tracks []GridTrack, start int, end int) f32 {
	mut s := f32(0)
	for i in start .. end {
		if !tracks[i].is_flexible() {
			s += tracks[i].base_size
		}
	}
	return s
}

// resolve_intrinsic_track_sizes is css-grid-1 §11.5.
fn (mut t LayoutTree) resolve_intrinsic_track_sizes(axis AbstractAxis, mut axis_tracks []GridTrack, other_axis_tracks []GridTrack, mut items []GridItem, axis_available_grid_space AvailableSpace, inner_node_size Size, by_base bool) {
	// Step 2: visit items by ascending span (items crossing flexible tracks last).
	if axis == .inline {
		stable_sort_items(mut items, cmp_by_cross_flex_then_span_then_start_inline)
	} else {
		stable_sort_items(mut items, cmp_by_cross_flex_then_span_then_start_block)
	}
	inner := inner_node_size.get(axis)
	m := IntrinsicSizeMeasurer{
		axis:            axis
		inner_node_size: inner_node_size
		by_base:         by_base
	}
	sizing_under_content_constraint := axis_available_grid_space.kind != .definite

	mut batch_start := 0
	for batch_start < items.len {
		// Batch: items with the same span, or all items crossing flexible tracks.
		is_flex := items[batch_start].crosses_flexible_track(axis)
		batch_span := items[batch_start].span(axis)
		mut batch_end := items.len
		if !is_flex {
			for i in batch_start .. items.len {
				if items[i].crosses_flexible_track(axis) || items[i].span(axis) > batch_span {
					batch_end = i
					break
				}
			}
		}

		if !is_flex && batch_span == 1 {
			// 2. Size tracks to fit non-spanning items
			for i in batch_start .. batch_end {
				mut item := unsafe { &items[i] }
				track_index := item.placement_indexes(axis).start + 1
				tr := axis_tracks[track_index]
				scroll := item.overflow.get(axis).is_scroll_container()
				new_base_size := match tr.min.kind {
					.min_content {
						f32_max(tr.base_size, t.measurer_min_content(&m, mut item, axis_tracks,
							other_axis_tracks))
					}
					// Percentages behave as min-content while the container size is unresolved.
					.percent {
						if is_none(inner) {
							f32_max(tr.base_size, t.measurer_min_content(&m, mut item,
								axis_tracks, other_axis_tracks))
						} else {
							tr.base_size
						}
					}
					.max_content {
						f32_max(tr.base_size, t.measurer_max_content(&m, mut item, axis_tracks,
							other_axis_tracks))
					}
					.auto {
						// QUIRK (as browsers): limited min-content contributions under a
						// content constraint, except for scroll containers.
						space := if sizing_under_content_constraint && !scroll {
							axis_minimum := t.measurer_minimum(&m, mut item, axis_tracks,
								other_axis_tracks)
							axis_min_content := t.measurer_min_content(&m, mut item,
								axis_tracks, other_axis_tracks)
							limit := tr.max.definite_limit(inner)
							f32_max(maybe_min(axis_min_content, limit), axis_minimum)
						} else {
							t.measurer_minimum(&m, mut item, axis_tracks, other_axis_tracks)
						}
						f32_max(tr.base_size, space)
					}
					else {
						tr.base_size
					}
				}
				gl_min_content := if !scroll {
					t.measurer_min_content(&m, mut item, axis_tracks, other_axis_tracks)
				} else {
					none_f32
				}
				gl_max_content := t.measurer_max_content(&m, mut item, axis_tracks,
					other_axis_tracks)
				gl_intrinsic_min_content := t.measurer_min_content(&m, mut item, axis_tracks,
					other_axis_tracks)
				mut trk := unsafe { &axis_tracks[track_index] }
				trk.base_size = new_base_size
				// Growth limits
				if trk.max.is_track_fit_content() {
					if is_some(gl_min_content) {
						trk.growth_limit_planned_increase = f32_max(trk.growth_limit_planned_increase,
							gl_min_content)
					}
					// At least the fit-content limited max-content contribution
					fit_limit := trk.fit_content_limit(inner)
					trk.growth_limit_planned_increase = f32_max(trk.growth_limit_planned_increase,
						f32_min(gl_max_content, fit_limit))
				} else if trk.max.is_max_content_alike()
					|| (trk.max.uses_percentage() && is_none(inner)) {
					trk.growth_limit_planned_increase = f32_max(trk.growth_limit_planned_increase,
						gl_max_content)
				} else if trk.max.is_intrinsic() {
					trk.growth_limit_planned_increase = f32_max(trk.growth_limit_planned_increase,
						gl_intrinsic_min_content)
				}
			}
			for mut tr in axis_tracks {
				if tr.growth_limit_planned_increase > 0 {
					tr.growth_limit = if tr.growth_limit == inf_f32 {
						tr.growth_limit_planned_increase
					} else {
						f32_max(tr.growth_limit, tr.growth_limit_planned_increase)
					}
				}
				tr.infinitely_growable = false
				tr.growth_limit_planned_increase = 0
				if tr.growth_limit < tr.base_size {
					tr.growth_limit = tr.base_size
				}
			}
			batch_start = batch_end
			continue
		}

		// 1. For intrinsic minimums
		for i in batch_start .. batch_end {
			mut item := unsafe { &items[i] }
			if !item.crosses_intrinsic_track(axis) {
				continue
			}
			s0, s1 := item.track_range_excluding_lines(axis)
			scroll := item.overflow.get(axis).is_scroll_container()
			space := if sizing_under_content_constraint && !scroll {
				axis_minimum := t.measurer_minimum(&m, mut item, axis_tracks, other_axis_tracks)
				axis_min_content := t.measurer_min_content(&m, mut item, axis_tracks,
					other_axis_tracks)
				limit := spanned_track_limit(item, axis, axis_tracks, inner, false)
				limited_min_content := f32_max(maybe_min(axis_min_content, limit), axis_minimum)
				// Items crossing flexible tracks give the space beyond the inflexible tracks
				// in proportion to the crossed flex factor sum (clamped at one), floored by
				// the minimum contribution.
				if is_flex {
					inflexible := inflexible_base_sizes(axis_tracks, s0, s1)
					scale := f32_min(crossed_flex_factor_sum(axis_tracks, s0, s1), 1)
					excess := f32_max(limited_min_content - inflexible, 0)
					f32_max(axis_minimum, inflexible + excess * scale)
				} else {
					limited_min_content
				}
			} else {
				t.measurer_minimum(&m, mut item, axis_tracks, other_axis_tracks)
			}
			if space > 0 {
				limit := if scroll {
					TrackLimit.fit_content_limited_growth_limit
				} else {
					TrackLimit.growth_limit
				}
				distribute_item_space_to_base_size(is_flex, space, mut axis_tracks, s0, s1,
					.intrinsic_min, limit, false, inner)
			}
		}
		flush_planned_base_size_increases(mut axis_tracks)

		// 2. For content-based minimums
		for i in batch_start .. batch_end {
			mut item := unsafe { &items[i] }
			space := t.measurer_min_content(&m, mut item, axis_tracks, other_axis_tracks)
			s0, s1 := item.track_range_excluding_lines(axis)
			if space > 0 {
				limit := if item.overflow.get(axis).is_scroll_container() {
					TrackLimit.fit_content_limited_growth_limit
				} else {
					TrackLimit.growth_limit
				}
				distribute_item_space_to_base_size(is_flex, space, mut axis_tracks, s0, s1,
					.min_or_max_content_min, limit, false, inner)
			}
		}
		flush_planned_base_size_increases(mut axis_tracks)

		// 3. For max-content minimums (under a max-content constraint)
		if axis_available_grid_space.kind == .max_content {
			for i in batch_start .. batch_end {
				mut item := unsafe { &items[i] }
				axis_max_content := t.measurer_max_content(&m, mut item, axis_tracks,
					other_axis_tracks)
				limit := spanned_track_limit(item, axis, axis_tracks, inner, false)
				mut space := maybe_min(axis_max_content, limit)
				s0, s1 := item.track_range_excluding_lines(axis)
				if is_flex {
					inflexible := inflexible_base_sizes(axis_tracks, s0, s1)
					scale := f32_min(crossed_flex_factor_sum(axis_tracks, s0, s1), 1)
					space = inflexible + f32_max(space - inflexible, 0) * scale
				}
				if space > 0 {
					// Max-content minimums take priority over auto minimums (as browsers).
					mut any_max_content_min := false
					for k in s0 .. s1 {
						if axis_tracks[k].min.kind == .max_content {
							any_max_content_min = true
							break
						}
					}
					if any_max_content_min {
						distribute_item_space_to_base_size(is_flex, space, mut axis_tracks,
							s0, s1, .max_content_min, .infinity, true, inner)
					} else {
						distribute_item_space_to_base_size(is_flex, space, mut axis_tracks,
							s0, s1, .auto_min, .fit_content_limited_growth_limit, true, inner)
					}
				}
			}
			flush_planned_base_size_increases(mut axis_tracks)
		}

		// In all cases: max-content minimums take the max-content contributions.
		for i in batch_start .. batch_end {
			mut item := unsafe { &items[i] }
			space := t.measurer_max_content(&m, mut item, axis_tracks, other_axis_tracks)
			s0, s1 := item.track_range_excluding_lines(axis)
			if space > 0 {
				distribute_item_space_to_base_size(is_flex, space, mut axis_tracks, s0, s1,
					.max_content_min, .growth_limit, true, inner)
			}
		}
		flush_planned_base_size_increases(mut axis_tracks)

		// 4. Growth limits are at least the base sizes.
		for mut tr in axis_tracks {
			if tr.growth_limit < tr.base_size {
				tr.growth_limit = tr.base_size
			}
		}

		// Flexible tracks cannot have an intrinsic max, so 5 and 6 do not apply.
		if !is_flex {
			// 5. For intrinsic maximums
			for i in batch_start .. batch_end {
				mut item := unsafe { &items[i] }
				space := t.measurer_min_content(&m, mut item, axis_tracks, other_axis_tracks)
				s0, s1 := item.track_range_excluding_lines(axis)
				if space > 0 {
					distribute_item_space_to_growth_limit(space, mut axis_tracks, s0, s1,
						.intrinsic_max, inner)
				}
			}
			flush_planned_growth_limit_increases(mut axis_tracks, true)

			// 6. For max-content maximums
			for i in batch_start .. batch_end {
				mut item := unsafe { &items[i] }
				space := t.measurer_max_content(&m, mut item, axis_tracks, other_axis_tracks)
				s0, s1 := item.track_range_excluding_lines(axis)
				if space > 0 {
					distribute_item_space_to_growth_limit(space, mut axis_tracks, s0, s1,
						.max_content_max, inner)
				}
			}
			flush_planned_growth_limit_increases(mut axis_tracks, false)
		}
		batch_start = batch_end
	}

	// Step 5. Remaining infinite growth limits become the base size (important so
	// that "Maximise Tracks" does not affect flexible tracks).
	for mut tr in axis_tracks {
		if tr.growth_limit == inf_f32 {
			tr.growth_limit = tr.base_size
		}
	}
}

fn maximise_tracks(mut tracks []GridTrack, axis_inner_node_size f32, axis_available_grid_space AvailableSpace) {
	free_space := axis_available_grid_space.compute_free_space(sum_base_sizes(tracks))
	if free_space == inf_f32 {
		for mut tr in tracks {
			tr.base_size = tr.growth_limit
		}
	} else if free_space > 0 {
		distribute_space_up_to_limits(free_space, mut tracks, 0, tracks.len, DistributionTarget{
			filter: .all
			extra:  .all
			limit:  .fit_content_limited_growth_limit
		}, axis_inner_node_size)
		for mut tr in tracks {
			tr.base_size += tr.item_incurred_increase
			tr.item_incurred_increase = 0
		}
	}
}

fn (mut t LayoutTree) expand_flexible_tracks(axis AbstractAxis, mut tracks []GridTrack, mut items []GridItem, axis_min_size f32, axis_max_size f32, expansion_space AvailableSpace) {
	flex_fraction := match expansion_space.kind {
		.definite {
			free_space := expansion_space.value - sum_base_sizes(tracks)
			if free_space <= 0 {
				f32(0)
			} else {
				find_size_of_fr(tracks, 0, tracks.len, expansion_space.value)
			}
		}
		.min_content {
			f32(0)
		}
		.max_content {
			// The maximum of each flexible track's base size per flex factor (when > 1)
			// and, for each item crossing a flexible track, the fr size that fits its
			// max-content contribution.
			mut track_max := f32(0)
			mut first := true
			for tr in tracks {
				if !tr.max.is_fr() {
					continue
				}
				ff := tr.flex_factor()
				v := if ff > 1 { tr.base_size / ff } else { tr.base_size }
				if first || v > track_max {
					track_max = v
				}
				first = false
			}
			mut item_max := f32(0)
			first = true
			for mut item in items {
				if !item.crosses_flexible_track(axis) {
					continue
				}
				s0, s1 := item.track_range_excluding_lines(axis)
				contribution := t.grid_item_max_content_contribution_cached(mut item, axis,
					size_none, size_none)
				v := find_size_of_fr(tracks, s0, s1, contribution)
				if first || v > item_max {
					item_max = v
				}
				first = false
			}
			ff := f32_max(track_max, item_max)
			// Redo with the min (or max) size when the grid would violate it.
			mut hypothetical := f32(0)
			for tr in tracks {
				hypothetical += if tr.max.is_fr() {
					f32_max(tr.base_size, tr.max.value * ff)
				} else {
					tr.base_size
				}
			}
			min := or_f32(axis_min_size, 0)
			max := or_f32(axis_max_size, inf_f32)
			if hypothetical < min {
				find_size_of_fr(tracks, 0, tracks.len, min)
			} else if hypothetical > max {
				find_size_of_fr(tracks, 0, tracks.len, max)
			} else {
				ff
			}
		}
	}
	for mut tr in tracks {
		if tr.max.is_fr() {
			tr.base_size = f32_max(tr.base_size, tr.max.value * flex_fraction)
		}
	}
}

// find_size_of_fr is css-grid-1 §11.7.1.
fn find_size_of_fr(tracks []GridTrack, start int, end int, space_to_fill f32) f32 {
	if space_to_fill == 0 {
		return 0
	}
	// Tracks whose flex share would fall below their base size are treated as
	// inflexible and the algorithm restarts (bounded for non-finite inputs).
	mut hypothetical_fr_size := inf_f32
	for _ in 0 .. end - start + 1 {
		mut used_space := f32(0)
		mut naive_flex_factor_sum := f32(0)
		for i in start .. end {
			tr := unsafe { &tracks[i] }
			if tr.max.is_fr() && tr.max.value * hypothetical_fr_size >= tr.base_size {
				naive_flex_factor_sum += tr.max.value
			} else {
				used_space += tr.base_size
			}
		}
		leftover_space := space_to_fill - used_space
		flex_factor := f32_max(naive_flex_factor_sum, 1)
		previous := hypothetical_fr_size
		hypothetical_fr_size = leftover_space / flex_factor
		mut valid := true
		for i in start .. end {
			tr := unsafe { &tracks[i] }
			if tr.max.is_fr() {
				ff := tr.max.value
				if !(ff * hypothetical_fr_size >= tr.base_size || ff * previous < tr.base_size) {
					valid = false
					break
				}
			}
		}
		if valid {
			break
		}
	}
	return hypothetical_fr_size
}

fn stretch_auto_tracks(mut tracks []GridTrack, axis_min_size f32, expansion_space AvailableSpace) {
	mut num_auto_tracks := 0
	for tr in tracks {
		if tr.max.is_auto() {
			num_auto_tracks++
		}
	}
	if num_auto_tracks == 0 {
		return
	}
	used := sum_base_sizes(tracks)
	// With indefinite free space a definite min size is used instead.
	free_space := if expansion_space.is_definite() {
		expansion_space.compute_free_space(used)
	} else if is_some(axis_min_size) {
		axis_min_size - used
	} else {
		f32(0)
	}
	if free_space > 0 {
		extra := free_space / f32(num_auto_tracks)
		for mut tr in tracks {
			if tr.max.is_auto() {
				tr.base_size += extra
			}
		}
	}
}
