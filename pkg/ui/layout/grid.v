module layout

// CSS Grid layout, ported from Taffy 0.14 `compute/grid/{mod,explicit_grid,
// implicit_grid,placement,alignment}.rs` (https://github.com/DioxusLabs/taffy, MIT),
// following https://www.w3.org/TR/css-grid-1/#layout-algorithm. Named lines and
// grid template areas are left out (Bevy never sets them).

// compute_grid_layout is Taffy's `compute_grid_layout`.
fn (mut t LayoutTree) compute_grid_layout(node NodeId, inputs LayoutInput) LayoutOutput {
	known_dimensions := inputs.known_dimensions
	parent_size := inputs.parent_size
	available_space := inputs.available_space
	run_mode := inputs.run_mode
	style := &t.nodes[node.index()].style
	direction := style.direction
	contain := style.contain

	// 1. Compute "available grid space"
	aspect_ratio := style.aspect_ratio
	padding := style.padding.resolve_or_zero(parent_size.width)
	border := style.border.resolve_or_zero(parent_size.width)
	padding_border := padding + border
	padding_border_size := padding_border.sum_axes()
	adjust := box_sizing_adjustment(style.box_sizing, padding_border_size)
	min_size := style.min_size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
	max_size := style.max_size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
	preferred_size := if inputs.sizing_mode == .inherent_size {
		style.size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
	} else {
		size_none
	}

	// Scrollbar gutters are reserved when overflow is `scroll` (axes transposed).
	scrollbar_gutter := style.overflow.scrollbar_gutter(style.scrollbar_width)
	is_scroll_container := style.overflow.is_scroll_container()
	mut content_box_inset := padding_border
	content_box_inset.bottom += scrollbar_gutter.y
	if direction == .ltr {
		content_box_inset.right += scrollbar_gutter.x
	} else {
		content_box_inset.left += scrollbar_gutter.x
	}

	align_content := style.align_content or { content_stretch }
	justify_content := style.justify_content or { content_stretch }
	align_items := style.align_items
	justify_items := style.justify_items

	kd_or_pref := known_dimensions.or(preferred_size)
	constrained_available_space := AvailableSize{
		width:  (if is_some(kd_or_pref.width) {
			definite(kd_or_pref.width)
		} else {
			available_space.width
		}).maybe_clamp(min_size.width, max_size.width).maybe_max(padding_border_size.width)
		height: (if is_some(kd_or_pref.height) {
			definite(kd_or_pref.height)
		} else {
			available_space.height
		}).maybe_clamp(min_size.height, max_size.height).maybe_max(padding_border_size.height)
	}
	available_grid_space := AvailableSize{
		width:  constrained_available_space.width.maybe_sub(content_box_inset.horizontal_axis_sum())
		height: constrained_available_space.height.maybe_sub(content_box_inset.vertical_axis_sum())
	}

	outer_node_size := kd_or_pref.maybe_clamp(min_size, max_size).maybe_max(padding_border_size)

	// The track sizing algorithm works on the content box.
	inner_min_size := min_size.maybe_sub(content_box_inset.sum_axes())
	inner_max_size := max_size.maybe_sub(content_box_inset.sum_axes())
	mut inner_node_size := Size{outer_node_size.width - content_box_inset.horizontal_axis_sum(), outer_node_size.height - content_box_inset.vertical_axis_sum()}

	// Short-circuit when the size is all that is needed and it is already known.
	if run_mode == .compute_size {
		if outer_node_size.both_axis_defined() {
			return layout_output_from_outer_size(outer_node_size)
		}
		if inputs.axis == .horizontal && is_some(outer_node_size.width) {
			return layout_output_from_outer_size(Size{outer_node_size.width, 0})
		}
	}

	// 2. Resolve the explicit grid
	auto_fit_container_size := outer_node_size.or(max_size).or(min_size).maybe_clamp(min_size,
		max_size).maybe_max(padding_border_size).maybe_sub(content_box_inset.sum_axes())
	// With a definite size or max size: the most repetitions that do not overflow.
	// With only a min size: the fewest that do overflow. Otherwise: one repetition.
	strategy := outer_node_size.or(max_size)
	col_auto_repetition_count, explicit_col_template := compute_explicit_grid_size_in_axis(style,
		auto_fit_container_size.width, is_some(strategy.width), .horizontal)
	row_auto_repetition_count, explicit_row_template := compute_explicit_grid_size_in_axis(style,
		auto_fit_container_size.height, is_some(strategy.height), .vertical)
	explicit_col_count := min_int(explicit_col_template, max_grid_tracks)
	explicit_row_count := min_int(explicit_row_template, max_grid_tracks)

	// 3. Implicit Grid: Estimate Track Counts
	children := t.nodes[node.index()].children
	est_col_counts, est_row_counts := t.compute_grid_size_estimate(children, explicit_col_count,
		explicit_row_count)

	// 4. Grid Item Placement
	mut items := []GridItem{cap: children.len}
	mut matrix := new_cell_occupancy_matrix(est_col_counts, est_row_counts)
	t.place_grid_items(mut matrix, mut items, children, style.grid_auto_flow, align_items or {
		align_stretch
	}, justify_items or { align_stretch })

	// Auto-placement can expand the number of tracks
	final_col_counts := matrix.columns
	final_row_counts := matrix.rows

	// 5. Initialize Tracks
	mut columns := initialize_grid_tracks(final_col_counts, style, .horizontal, col_auto_repetition_count,
		&matrix)
	mut rows := initialize_grid_tracks(final_row_counts, style, .vertical, row_auto_repetition_count,
		&matrix)

	// 6. Track Sizing
	resolve_item_track_indexes(mut items, final_col_counts, final_row_counts)
	determine_if_item_crosses_flexible_or_intrinsic_tracks(mut items, columns, rows)
	mut has_baseline_aligned_item := false
	for it in items {
		if it.participates_in_baseline_alignment() {
			has_baseline_aligned_item = true
			break
		}
	}

	// Inline axis
	t.track_sizing_algorithm(.inline, inner_min_size.get(.inline), inner_max_size.get(.inline),
		justify_content, align_content, available_grid_space, inner_node_size, mut columns, mut
		rows, mut items, false, has_baseline_aligned_item)
	initial_column_sum := sum_base_sizes(columns)
	inner_node_size.width = or_f32(inner_node_size.width, initial_column_sum)

	for mut it in items {
		it.has_grid_area_size_cache = false
	}

	// Block axis
	t.track_sizing_algorithm(.block, inner_min_size.get(.block), inner_max_size.get(.block),
		align_content, justify_content, available_grid_space, inner_node_size, mut rows, mut
		columns, mut items, true, false)
	initial_row_sum := sum_base_sizes(rows)
	inner_node_size.height = or_f32(inner_node_size.height, initial_row_sum)

	// 6. Compute container size
	resolved_style_size := known_dimensions.or(preferred_size)
	mut container_border_box := Size{
		width:  f32_max(maybe_clamp(or_f32(resolved_style_size.width, initial_column_sum +
			content_box_inset.horizontal_axis_sum()), min_size.width, max_size.width), padding_border_size.width)
		height: f32_max(maybe_clamp(or_f32(resolved_style_size.height, initial_row_sum +
			content_box_inset.vertical_axis_sum()), min_size.height, max_size.height), padding_border_size.height)
	}
	mut container_content_box := Size{
		width:  f32_max(0, container_border_box.width - content_box_inset.horizontal_axis_sum())
		height: f32_max(0, container_border_box.height - content_box_inset.vertical_axis_sum())
	}

	// If only the container's size has been requested
	if run_mode == .compute_size {
		return layout_output_from_outer_size(container_border_box)
	}

	// 7. Resolve percentage track base sizes (they resolved to zero against an
	// indefinite container during track initialisation).
	if !available_grid_space.width.is_definite() {
		for mut c in columns {
			c.base_size = maybe_clamp(c.base_size, c.min.resolved_percentage_size(container_content_box.width),
				c.max.resolved_percentage_size(container_content_box.width))
		}
	}
	if !available_grid_space.height.is_definite() {
		for mut r in rows {
			r.base_size = maybe_clamp(r.base_size, r.min.resolved_percentage_size(container_content_box.height),
				r.max.resolved_percentage_size(container_content_box.height))
		}
	}

	// Column sizing is re-run (once) if the container width was indefinite and some
	// column uses a percentage, or if the min-content contribution of an item
	// crossing an intrinsic column changed.
	mut has_percentage_column := false
	for c in columns {
		if c.uses_percentage() {
			has_percentage_column = true
			break
		}
	}
	mut has_percentage_row := false
	for r in rows {
		if r.uses_percentage() {
			has_percentage_row = true
			break
		}
	}
	mut rerun_column_sizing := !available_space.width.is_definite() && has_percentage_column
	mut intrinsic_column_contribution_changed := false
	mut intrinsic_row_contribution_changed := false

	if !rerun_column_sizing {
		for mut it in items {
			if !it.crosses_intrinsic_column {
				continue
			}
			grid_area_size := grid_area_size_for(it, .inline, columns, rows, inner_node_size,
				true)
			avail := grid_area_size.with(.inline, none_f32)
			new_min := t.grid_item_min_content_contribution(it, .inline, grid_area_size,
				avail)
			has_changed := new_min != it.min_content_contribution_cache.width
			it.has_grid_area_size_cache = true
			it.grid_area_size_cache = grid_area_size
			it.min_content_contribution_cache.width = new_min
			it.max_content_contribution_cache.width = none_f32
			it.minimum_contribution_cache.width = none_f32
			if has_changed {
				intrinsic_column_contribution_changed = true
				break
			}
		}
		rerun_column_sizing = intrinsic_column_contribution_changed
	} else {
		for mut it in items {
			it.has_grid_area_size_cache = false
			it.min_content_contribution_cache.width = none_f32
			it.max_content_contribution_cache.width = none_f32
			it.minimum_contribution_cache.width = none_f32
		}
	}

	if rerun_column_sizing {
		t.track_sizing_algorithm(.inline, inner_min_size.get(.inline), inner_max_size.get(.inline),
			justify_content, align_content, available_grid_space, inner_node_size, mut
			columns, mut rows, mut items, true, has_baseline_aligned_item)

		mut rerun_row_sizing := !available_space.height.is_definite() && has_percentage_row
		if !rerun_row_sizing {
			// Taffy filters on `crosses_intrinsic_column` here too.
			for mut it in items {
				if !it.crosses_intrinsic_column {
					continue
				}
				grid_area_size := grid_area_size_for(it, .block, rows, columns, inner_node_size,
					true)
				avail := grid_area_size.with(.block, none_f32)
				new_min := t.grid_item_min_content_contribution(it, .block, grid_area_size,
					avail)
				has_changed := new_min != it.min_content_contribution_cache.height
				it.has_grid_area_size_cache = true
				it.grid_area_size_cache = grid_area_size
				it.min_content_contribution_cache.height = new_min
				it.max_content_contribution_cache.height = none_f32
				it.minimum_contribution_cache.height = none_f32
				if has_changed {
					intrinsic_row_contribution_changed = true
					break
				}
			}
			rerun_row_sizing = intrinsic_row_contribution_changed
		} else {
			for mut it in items {
				it.has_grid_area_size_cache = false
				it.min_content_contribution_cache.height = none_f32
				it.max_content_contribution_cache.height = none_f32
				it.minimum_contribution_cache.height = none_f32
			}
		}
		if rerun_row_sizing {
			t.track_sizing_algorithm(.block, inner_min_size.get(.block), inner_max_size.get(.block),
				align_content, justify_content, available_grid_space, inner_node_size, mut
				rows, mut columns, mut items, true, false)
		}
	}

	if intrinsic_column_contribution_changed && !has_percentage_column {
		container_border_box.width = f32_max(maybe_clamp(or_f32(resolved_style_size.width,
			sum_base_sizes(columns) + content_box_inset.horizontal_axis_sum()), min_size.width,
			max_size.width), padding_border_size.width)
		container_content_box.width = f32_max(0, container_border_box.width - content_box_inset.horizontal_axis_sum())
	}
	if intrinsic_row_contribution_changed && !has_percentage_row {
		container_border_box.height = f32_max(maybe_clamp(or_f32(resolved_style_size.height,
			sum_base_sizes(rows) + content_box_inset.vertical_axis_sum()), min_size.height,
			max_size.height), padding_border_size.height)
		container_content_box.height = f32_max(0, container_border_box.height - content_box_inset.vertical_axis_sum())
	}

	// 8. Track Alignment
	inline_size_without_scrollbar := f32_max(container_border_box.width - padding_border_size.width,
		0)
	inline_gutter := f32_min(scrollbar_gutter.x, inline_size_without_scrollbar)
	align_tracks(container_content_box.width, padding.left + if direction.is_rtl() {
		inline_gutter
	} else {
		f32(0)
	}, border.left, mut columns, justify_content, direction.is_rtl())
	align_tracks(container_content_box.height, padding.top, border.top, mut rows, align_content,
		false)

	// 9. Size, Align, and Position Grid Items
	mut item_overflow_rect := rect_zero
	mut absolute_overflow_rect := rect_zero

	// Sort items back into original order to match them up with styles
	stable_sort_items(mut items, fn (a &GridItem, b &GridItem) int {
		return a.source_order - b.source_order
	})

	for index, mut it in items {
		// Tracks are stored in logical order; in RTL the physical left edge comes from
		// the logical end line.
		grid_area := Rect{
			top:    rows[it.row_indexes.start + 1].offset
			bottom: rows[it.row_indexes.end].offset
			left:   if direction.is_rtl() {
				columns[it.column_indexes.end - 1].offset
			} else {
				columns[it.column_indexes.start + 1].offset
			}
			right:  if direction.is_rtl() {
				columns[it.column_indexes.start].offset
			} else {
				columns[it.column_indexes.end].offset
			}
		}
		contribution, y, h := t.align_and_position_item(it.node, u32(index), grid_area,
			justify_items, align_items, it.baseline_shim, direction, container_border_box.width,
			border, is_scroll_container)
		it.y_position = y
		it.height = h
		item_overflow_rect = item_overflow_rect.union(contribution)
	}

	// Position hidden and absolutely positioned children
	mut order := u32(items.len)
	for child in children {
		cs := &t.nodes[child.index()].style
		if cs.display == .none {
			t.set_unrounded_layout(child, layout_with_order(order))
			t.perform_child_layout(child, size_none, size_none, available_max_content,
				.inherent_size, line_false)
			order++
			continue
		}
		if cs.position != .absolute {
			continue
		}
		hcs, cs_start, hce, cs_end := cs.grid_column.into_origin_zero(final_col_counts.explicit).resolve_absolutely_positioned_grid_tracks()
		hrs, rs_start, hre, rs_end := cs.grid_row.into_origin_zero(final_row_counts.explicit).resolve_absolutely_positioned_grid_tracks()
		col_start := if hcs { final_col_counts.try_into_track_vec_index(cs_start) } else { -1 }
		col_end := if hce { final_col_counts.try_into_track_vec_index(cs_end) } else { -1 }
		row_start := if hrs { final_row_counts.try_into_track_vec_index(rs_start) } else { -1 }
		row_end := if hre { final_row_counts.try_into_track_vec_index(rs_end) } else { -1 }

		// Lines used by absolutely positioned items resolve to the edges of the
		// adjacent tracks (in RTL the physical edges are mirrored).
		mut grid_area_left := f32(0)
		mut grid_area_right := f32(0)
		if direction.is_rtl() {
			grid_area_left = if col_end >= 0 {
				rtl_line_as_end_edge(columns, col_end)
			} else {
				border.left + scrollbar_gutter.x
			}
			grid_area_right = if col_start >= 0 {
				rtl_line_as_start_edge(columns, col_start)
			} else {
				container_border_box.width - border.right
			}
		} else {
			grid_area_left = if col_start >= 0 {
				line_as_start_edge(columns, col_start)
			} else {
				border.left
			}
			grid_area_right = if col_end >= 0 {
				line_as_end_edge(columns, col_end)
			} else {
				container_border_box.width - border.right - scrollbar_gutter.x
			}
		}
		grid_area := Rect{
			top:    if row_start >= 0 { line_as_start_edge(rows, row_start) } else { border.top }
			bottom: if row_end >= 0 {
				line_as_end_edge(rows, row_end)
			} else {
				container_border_box.height - border.bottom - scrollbar_gutter.y
			}
			left:   grid_area_left
			right:  grid_area_right
		}
		contribution, _, _ := t.align_and_position_item(child, order, grid_area, justify_items,
			align_items, 0, direction, container_border_box.width, border, is_scroll_container)
		absolute_overflow_rect = absolute_overflow_rect.union(contribution)
		order++
	}

	// A scroll container's own end padding is part of its scrollable overflow.
	mut overflow_rect := item_overflow_rect
	if is_scroll_container {
		overflow_rect.right += if direction.is_rtl() { padding.left } else { padding.right }
		overflow_rect.bottom += padding.bottom
	}
	overflow_rect = overflow_rect.union(absolute_overflow_rect)

	// Without in-flow items there is no baseline.
	if items.len == 0 {
		return LayoutOutput{
			size:                     container_border_box
			scrollable_overflow_rect: overflow_rect
		}
	}

	// The grid container's first baseline (layout containment suppresses it).
	mut grid_container_baseline := none_f32
	if !contain.suppresses_baseline() {
		stable_sort_items(mut items, fn (a &GridItem, b &GridItem) int {
			return a.row_indexes.start - b.row_indexes.start
		})
		first_row := items[0].row_indexes.start
		mut chosen := 0
		for i, it in items {
			if it.row_indexes.start != first_row {
				break
			}
			if it.participates_in_baseline_alignment() {
				chosen = i
				break
			}
		}
		it := items[chosen]
		grid_container_baseline = it.y_position + or_f32(it.baseline, it.height)
	}
	return LayoutOutput{
		size:                     container_border_box
		scrollable_overflow_rect: overflow_rect
		first_baseline:           grid_container_baseline
	}
}

@[inline]
fn sum_base_sizes(tracks []GridTrack) f32 {
	mut s := f32(0)
	for t in tracks {
		s += t.base_size
	}
	return s
}

fn line_as_start_edge(tracks []GridTrack, index int) f32 {
	return if index + 1 < tracks.len { tracks[index + 1].offset } else { tracks[index].offset }
}

fn line_as_end_edge(tracks []GridTrack, index int) f32 {
	if index == 0 {
		return if tracks.len > 1 { tracks[1].offset } else { tracks[0].offset }
	}
	return tracks[index].offset
}

fn rtl_line_as_start_edge(tracks []GridTrack, index int) f32 {
	if tracks.len > index + 1 {
		return tracks[index].offset
	} else if index == 0 {
		return tracks[0].offset
	}
	return tracks[index - 1].offset
}

fn rtl_line_as_end_edge(tracks []GridTrack, index int) f32 {
	return if index == 0 { tracks[0].offset } else { tracks[index - 1].offset }
}

// stable_sort_items is a stable merge sort (Rust's `sort_by` is stable; V's
// `sort_with_compare` is not).
fn stable_sort_items(mut items []GridItem, cmp fn (a &GridItem, b &GridItem) int) {
	if items.len < 2 {
		return
	}
	mut buf := []GridItem{len: items.len}
	mut width := 1
	for width < items.len {
		mut i := 0
		for i < items.len {
			mid := min_int(i + width, items.len)
			hi := min_int(i + 2 * width, items.len)
			mut a := i
			mut b := mid
			mut k := i
			for a < mid && b < hi {
				if cmp(unsafe { &items[b] }, unsafe { &items[a] }) < 0 {
					buf[k] = items[b]
					b++
				} else {
					buf[k] = items[a]
					a++
				}
				k++
			}
			for a < mid {
				buf[k] = items[a]
				a++
				k++
			}
			for b < hi {
				buf[k] = items[b]
				b++
				k++
			}
			i += 2 * width
		}
		for j in 0 .. items.len {
			items[j] = buf[j]
		}
		width *= 2
	}
}

// Explicit grid ----------------------------------------------------------------

// track_definite_value is the definite max (floored by the min) or the definite min.
fn track_definite_value(f TrackSizingFunction, parent_size f32) f32 {
	max := f.max.definite_value(parent_size)
	min := f.min.definite_value(parent_size)
	return if is_some(max) { maybe_max(max, min) } else { min }
}

// compute_explicit_grid_size_in_axis returns the auto-repetition count and the
// number of explicit tracks. `max_fit` selects "most repetitions that do not
// overflow" over "fewest that overflow".
fn compute_explicit_grid_size_in_axis(style &Style, auto_fit_container_size f32, max_fit bool, axis AbsoluteAxis) (int, int) {
	template := if axis == .horizontal {
		style.grid_template_columns
	} else {
		style.grid_template_rows
	}
	if template.len == 0 {
		return 0, 0
	}
	// A repetition without tracks invalidates the whole template.
	for c in template {
		if c is GridTemplateRepetition && c.tracks.len == 0 {
			return 0, 0
		}
	}
	mut non_auto_repeating_track_count := 0
	mut auto_repetition_count := 0
	mut all_fixed := true
	for c in template {
		match c {
			TrackSizingFunction {
				non_auto_repeating_track_count += 1
				all_fixed = all_fixed && c.has_fixed_component()
			}
			GridTemplateRepetition {
				if c.kind == .count {
					non_auto_repeating_track_count += c.count * c.tracks.len
				} else {
					auto_repetition_count++
				}
				for tr in c.tracks {
					all_fixed = all_fixed && tr.has_fixed_component()
				}
			}
		}
	}
	non_auto_repeating_track_count = min_int(non_auto_repeating_track_count, max_grid_tracks)
	// Several auto repetitions, or one with non-fixed tracks, invalidate the template.
	if !(auto_repetition_count == 0 || (auto_repetition_count == 1 && all_fixed)) {
		return 0, 0
	}
	if auto_repetition_count == 0 {
		return 0, non_auto_repeating_track_count
	}

	mut insertion_point := 0
	mut repetition := GridTemplateRepetition{}
	for c in template {
		match c {
			TrackSizingFunction {
				insertion_point++
			}
			GridTemplateRepetition {
				if c.kind == .count {
					insertion_point += c.count * c.tracks.len
				} else {
					repetition = c
					break
				}
			}
		}
	}
	repetition_track_count := repetition.tracks.len

	mut num_repetitions := 1
	if is_some(auto_fit_container_size) {
		inner := auto_fit_container_size
		mut non_repeating_used := f32(0)
		for c in template {
			match c {
				TrackSizingFunction {
					non_repeating_used += track_definite_value(c, inner)
				}
				GridTemplateRepetition {
					if c.kind == .count {
						mut sum := f32(0)
						for tr in c.tracks {
							sum += track_definite_value(tr, inner)
						}
						non_repeating_used += sum * f32(c.count)
					}
				}
			}
		}
		gap_dim := if axis == .horizontal { style.gap.width } else { style.gap.height }
		gap_size := gap_dim.resolve_or_zero(inner)
		mut per_repetition_track_used := f32(0)
		for tr in repetition.tracks {
			per_repetition_track_used += track_definite_value(tr, inner)
		}
		first := non_repeating_used + per_repetition_track_used +
			f32(max_int(non_auto_repeating_track_count + repetition_track_count - 1, 0)) * gap_size
		if first > inner {
			num_repetitions = 1
		} else {
			per_repetition_used := per_repetition_track_used + f32(repetition_track_count) * gap_size
			fit := (inner - first) / per_repetition_used
			n := if max_fit { f64_floor(fit) } else { f64_ceil(fit) }
			// Rust's float to int casts saturate.
			num_repetitions = if n != n || n < 0 {
				1
			} else if n >= f64(max_grid_tracks) {
				max_grid_tracks + 1
			} else {
				int(n) + 1
			}
		}
	}

	// Clamp the repetitions so tracks before the insertion point are preserved.
	remaining := max_int(max_grid_tracks - insertion_point, 0)
	num_repetitions = if remaining == 0 {
		0
	} else {
		clamp_int(num_repetitions, 1, (remaining + repetition_track_count - 1) / repetition_track_count)
	}
	count := min_int(non_auto_repeating_track_count + repetition_track_count * num_repetitions,
		max_grid_tracks)
	return num_repetitions, count
}

@[inline]
fn f64_floor(v f32) f64 {
	f := f64(v)
	i := f64(i64(f))
	return if i > f { i - 1 } else { i }
}

@[inline]
fn f64_ceil(v f32) f64 {
	f := f64(v)
	i := f64(i64(f))
	return if i < f { i + 1 } else { i }
}

// initialize_grid_tracks builds the track vector (gutters interleaved) for one axis.
fn initialize_grid_tracks(counts TrackCounts, style &Style, axis AbsoluteAxis, auto_repetition_count int, matrix &CellOccupancyMatrix) []GridTrack {
	template := if axis == .horizontal {
		style.grid_template_columns
	} else {
		style.grid_template_rows
	}
	auto_tracks := if axis == .horizontal { style.grid_auto_columns } else { style.grid_auto_rows }
	gap := if axis == .horizontal { style.gap.width } else { style.gap.height }

	mut tracks := []GridTrack{cap: counts.len() * 2 + 1}
	tracks << new_gutter(gap)
	auto_track_count := auto_tracks.len

	// Negative implicit tracks
	if counts.negative_implicit > 0 {
		if auto_track_count == 0 {
			for _ in 0 .. counts.negative_implicit {
				tracks << new_grid_track(track_auto)
				tracks << new_gutter(gap)
			}
		} else {
			offset := auto_track_count - (counts.negative_implicit % auto_track_count)
			for k in 0 .. counts.negative_implicit {
				tracks << new_grid_track(auto_tracks[(offset + k) % auto_track_count])
				tracks << new_gutter(gap)
			}
		}
	}

	mut current := counts.negative_implicit
	explicit_track_limit := counts.negative_implicit + counts.explicit

	// Explicit tracks (a zero count means the template was invalid)
	if counts.explicit > 0 {
		for c in template {
			match c {
				TrackSizingFunction {
					if current < explicit_track_limit {
						tracks << new_grid_track(c)
						tracks << new_gutter(gap)
						current++
					}
				}
				GridTemplateRepetition {
					if c.kind == .count {
						n := min_int(c.tracks.len * c.count, explicit_track_limit - current)
						for k in 0 .. n {
							tracks << new_grid_track(c.tracks[k % c.tracks.len])
							tracks << new_gutter(gap)
							current++
						}
					} else {
						n := min_int(c.tracks.len * auto_repetition_count, explicit_track_limit - current)
						for k in 0 .. n {
							mut tr := new_grid_track(c.tracks[k % c.tracks.len])
							mut gutter := new_gutter(gap)
							// Auto-fit tracks without items collapse.
							is_occupied := if axis == .horizontal {
								matrix.column_is_occupied(current)
							} else {
								matrix.row_is_occupied(current)
							}
							if c.kind == .auto_fit && !is_occupied {
								tr.collapse()
								gutter.collapse()
							}
							tracks << tr
							tracks << gutter
							current++
						}
						// An auto-fit repeat at the very end also collapses the gutter after
						// the last non-collapsed track.
						if c.kind == .auto_fit && current == counts.len() {
							for i := tracks.len - 1; i >= 0; i-- {
								if tracks[i].kind == .track && !tracks[i].is_collapsed {
									break
								}
								tracks[i].collapse()
							}
						}
					}
				}
			}
		}
	}

	grid_area_tracks := counts.negative_implicit + counts.explicit - current
	// Positive implicit tracks
	for k in 0 .. counts.positive_implicit + grid_area_tracks {
		f := if auto_track_count == 0 { track_auto } else { auto_tracks[k % auto_track_count] }
		tracks << new_grid_track(f)
		tracks << new_gutter(gap)
	}

	// The first and last grid lines are collapsed
	tracks[0].collapse()
	tracks[tracks.len - 1].collapse()
	return tracks
}

// Implicit grid ----------------------------------------------------------------

fn (t &LayoutTree) compute_grid_size_estimate(children []NodeId, explicit_col_count int, explicit_row_count int) (TrackCounts, TrackCounts) {
	mut col_min, mut col_max, mut col_max_span := 0, 0, 0
	mut row_min, mut row_max, mut row_max_span := 0, 0, 0
	for child in children {
		cs := &t.nodes[child.index()].style
		// Absolutely positioned children do not create implicit tracks.
		if cs.display == .none || cs.position == .absolute {
			continue
		}
		cmin, cmax, cspan := child_min_line_max_line_span(cs.grid_column, explicit_col_count)
		rmin, rmax, rspan := child_min_line_max_line_span(cs.grid_row, explicit_row_count)
		col_min = min_int(col_min, cmin)
		col_max = max_int(col_max, cmax)
		col_max_span = max_int(col_max_span, cspan)
		row_min = min_int(row_min, rmin)
		row_max = max_int(row_max, rmax)
		row_max_span = max_int(row_max_span, rspan)
	}
	neg_inline := implied_negative_implicit_tracks(col_min)
	mut pos_inline := implied_positive_implicit_tracks(col_max, explicit_col_count)
	neg_block := implied_negative_implicit_tracks(row_min)
	mut pos_block := implied_positive_implicit_tracks(row_max, explicit_row_count)
	if neg_inline + explicit_col_count + pos_inline < col_max_span {
		pos_inline = col_max_span - explicit_col_count - neg_inline
	}
	if neg_block + explicit_row_count + pos_block < row_max_span {
		pos_block = row_max_span - explicit_row_count - neg_block
	}
	return TrackCounts{neg_inline, explicit_col_count, pos_inline}, TrackCounts{neg_block, explicit_row_count, pos_block}
}

fn child_min_line_max_line_span(line GridPlacementLine, explicit_track_count int) (int, int, int) {
	oz := line.into_origin_zero(explicit_track_count)
	s := oz.start
	e := oz.end
	mut min := 0
	mut max := 0
	mut span := 1
	if s.kind == .line && e.kind == .line {
		if s.value == e.value {
			min = s.value
			max = s.value + 1
		} else {
			min = min_int(s.value, e.value)
			max = max_int(s.value, e.value)
		}
	} else if s.kind == .line {
		min = s.value
		max = if e.kind == .span { s.value + e.value } else { s.value + 1 }
	} else if e.kind == .line {
		min = if s.kind == .span { e.value - s.value } else { e.value }
		max = e.value
	} else {
		span = oz.indefinite_span()
	}
	return max_int(min, min_oz_line), min_int(max, max_oz_line), span
}

// Placement ------------------------------------------------------------------

struct PlacementCandidate {
	index int
	node  NodeId
	col   OzPlacementLine
	row   OzPlacementLine
}

@[inline]
fn (c PlacementCandidate) get(axis AbsoluteAxis) OzPlacementLine {
	return if axis == .horizontal { c.col } else { c.row }
}

fn (t &LayoutTree) place_grid_items(mut matrix CellOccupancyMatrix, mut items []GridItem, children []NodeId, auto_flow GridAutoFlow, align_items AlignItems, justify_items AlignItems) {
	primary_axis := auto_flow.primary_axis()
	secondary_axis := primary_axis.other_axis()
	explicit_col_count := matrix.columns.explicit
	explicit_row_count := matrix.rows.explicit

	mut candidates := []PlacementCandidate{cap: children.len}
	for index, child in children {
		cs := &t.nodes[child.index()].style
		if cs.display == .none || cs.position == .absolute {
			continue
		}
		candidates << PlacementCandidate{index, child, cs.grid_column.into_origin_zero(explicit_col_count), cs.grid_row.into_origin_zero(explicit_row_count)}
	}

	// 1. Place children with definite positions
	for c in candidates {
		if !(c.col.is_definite() && c.row.is_definite()) {
			continue
		}
		primary_span := c.get(primary_axis).resolve_definite_grid_lines()
		secondary_span := c.get(secondary_axis).resolve_definite_grid_lines()
		t.record_grid_placement(mut matrix, mut items, c, align_items, justify_items, primary_axis,
			primary_span, secondary_span, .definitely_placed)
	}

	// 2. Place remaining children with definite secondary axis positions
	for c in candidates {
		if !(c.get(secondary_axis).is_definite() && !c.get(primary_axis).is_definite()) {
			continue
		}
		primary_span, secondary_span := place_definite_secondary_axis_item(&matrix, c,
			auto_flow)
		t.record_grid_placement(mut matrix, mut items, c, align_items, justify_items, primary_axis,
			primary_span, secondary_span, .auto_placed)
	}

	// 3. The implicit grid size is already accounted for (estimate + expansion).

	// 4. Position the remaining grid items
	grid_start_primary := matrix.track_counts(primary_axis).implicit_start_line()
	grid_start_secondary := matrix.track_counts(secondary_axis).implicit_start_line()
	mut pos_primary := grid_start_primary
	mut pos_secondary := grid_start_secondary
	for c in candidates {
		if c.get(secondary_axis).is_definite() {
			continue
		}
		primary_span, secondary_span := place_indefinitely_positioned_item(&matrix, c,
			auto_flow, pos_primary, pos_secondary)
		t.record_grid_placement(mut matrix, mut items, c, align_items, justify_items, primary_axis,
			primary_span, secondary_span, .auto_placed)
		// Dense packing restarts from the grid start; otherwise continue after this item.
		if auto_flow.is_dense() {
			pos_primary = grid_start_primary
			pos_secondary = grid_start_secondary
		} else {
			pos_primary = primary_span.end
			pos_secondary = secondary_span.start
		}
	}
}

@[inline]
fn clamp_i16(v int) int {
	return clamp_int(v, -32768, 32767)
}

@[inline]
fn resolve_indefinite_grid_span(position int, span int) OzLine {
	return OzLine{clamp_i16(position), clamp_i16(position + span)}
}

@[inline]
fn advance_position(position int) int {
	return clamp_i16(position + 1)
}

fn place_definite_secondary_axis_item(matrix &CellOccupancyMatrix, c PlacementCandidate, auto_flow GridAutoFlow) (OzLine, OzLine) {
	primary_axis := auto_flow.primary_axis()
	secondary_axis := primary_axis.other_axis()
	primary_start := matrix.track_counts(primary_axis).implicit_start_line()
	secondary_placement := c.get(secondary_axis).resolve_definite_grid_lines()
	mut position := if auto_flow.is_dense() {
		primary_start
	} else {
		matrix.last_of_type(primary_axis, secondary_placement.start, .auto_placed) or {
			primary_start
		}
	}
	primary_span := c.get(primary_axis).indefinite_span()
	for {
		primary_placement := resolve_indefinite_grid_span(position, primary_span)
		next := matrix.line_area_collision_jump(primary_axis, primary_placement, secondary_placement) or {
			return primary_placement, secondary_placement
		}
		position = next
	}
	return OzLine{}, OzLine{}
}

fn place_indefinitely_positioned_item(matrix &CellOccupancyMatrix, c PlacementCandidate, auto_flow GridAutoFlow, grid_primary int, grid_secondary int) (OzLine, OzLine) {
	primary_axis := auto_flow.primary_axis()
	secondary_axis := primary_axis.other_axis()
	primary_style := c.get(primary_axis)
	secondary_style := c.get(secondary_axis)
	secondary_span_len := secondary_style.indefinite_span()
	primary_start := matrix.track_counts(primary_axis).implicit_start_line()
	primary_end := matrix.track_counts(primary_axis).implicit_end_line()
	secondary_start := matrix.track_counts(secondary_axis).implicit_start_line()
	mut primary_idx := grid_primary
	mut secondary_idx := grid_secondary

	if primary_style.is_definite() {
		primary_span := primary_style.resolve_definite_grid_lines()
		secondary_idx = if auto_flow.is_dense() {
			secondary_start
		} else if primary_span.start < primary_idx {
			advance_position(secondary_idx)
		} else {
			secondary_idx
		}
		// Fixed primary position: advance in the secondary axis until the item fits.
		for {
			secondary_span := resolve_indefinite_grid_span(secondary_idx, secondary_span_len)
			next := matrix.line_area_collision_jump(secondary_axis, secondary_span, primary_span) or {
				return primary_span, secondary_span
			}
			secondary_idx = next
		}
	}

	primary_span_len := primary_style.indefinite_span()
	// An item spanning every primary track only fits at the start, in a stripe of
	// unoccupied tracks.
	spans_all_primary_tracks := primary_span_len >= matrix.track_counts(primary_axis).len()
	for {
		primary_span := resolve_indefinite_grid_span(primary_idx, primary_span_len)
		secondary_span := resolve_indefinite_grid_span(secondary_idx, secondary_span_len)
		if primary_span.end > primary_end {
			// Out of bounds even at the start: it can never fit; let placement clamp it.
			if primary_idx == primary_start {
				return primary_span, secondary_span
			}
			secondary_idx = advance_position(secondary_idx)
			primary_idx = primary_start
			continue
		}
		if spans_all_primary_tracks {
			if next := matrix.occupied_track_jump(secondary_axis, secondary_span) {
				secondary_idx = next
				primary_idx = primary_start
				continue
			}
			return primary_span, secondary_span
		}
		if next := matrix.line_area_collision_jump(primary_axis, primary_span, secondary_span) {
			primary_idx = next
			continue
		}
		return primary_span, secondary_span
	}
	return OzLine{}, OzLine{}
}

@[inline]
fn clamp_span_to_limited_grid(span OzLine) OzLine {
	start := clamp_int(span.start, min_oz_line, max_oz_line - 1)
	end := clamp_int(span.end, start + 1, max_oz_line)
	return OzLine{start, end}
}

fn (t &LayoutTree) record_grid_placement(mut matrix CellOccupancyMatrix, mut items []GridItem, c PlacementCandidate, align_items AlignItems, justify_items AlignItems, primary_axis AbsoluteAxis, primary_span_in OzLine, secondary_span_in OzLine, state CellOccupancyState) {
	// Clamp into the limited grid (css-grid-1 overlarge grids)
	primary_span := clamp_span_to_limited_grid(primary_span_in)
	secondary_span := clamp_span_to_limited_grid(secondary_span_in)
	matrix.mark_area_as(primary_axis, primary_span, secondary_span, state)
	col_span := if primary_axis == .horizontal { primary_span } else { secondary_span }
	row_span := if primary_axis == .horizontal { secondary_span } else { primary_span }
	items << new_grid_item(c.node, col_span, row_span, &t.nodes[c.node.index()].style,
		align_items, justify_items, c.index)
}

// Alignment ------------------------------------------------------------------

// align_tracks positions the tracks (and gutters) of one axis.
fn align_tracks(content_box_size f32, padding_start f32, border_start f32, mut tracks []GridTrack, alignment AlignContent, axis_is_reversed bool) {
	used := sum_base_sizes(tracks)
	free_space := content_box_size - used
	origin := padding_start + border_start
	mut num_tracks := 0
	for i := 1; i < tracks.len; i += 2 {
		if !tracks[i].is_collapsed {
			num_tracks++
		}
	}
	// Gaps are tracks in grid layout, so the alignment gap is zero.
	mut keyword := apply_alignment_fallback(free_space, num_tracks, alignment)
	if axis_is_reversed {
		keyword = reversed_content_keyword(keyword)
	}
	// With every track collapsed the lines still align within the container.
	empty_grid_offset := if num_tracks == 0 {
		compute_alignment_offset(free_space, num_tracks, 0, keyword, false, true)
	} else {
		f32(0)
	}
	mut total_offset := origin + empty_grid_offset
	mut seen_non_collapsed_track := false
	n := tracks.len
	for i in 0 .. n {
		idx := if axis_is_reversed { n - 1 - i } else { i }
		// Odd tracks are gutters (zero-indexed: even indexes)
		is_gutter := i % 2 == 0
		is_non_collapsed_track := !is_gutter && !tracks[idx].is_collapsed
		is_first := is_non_collapsed_track && !seen_non_collapsed_track
		offset := if is_non_collapsed_track {
			compute_alignment_offset(free_space, num_tracks, 0, keyword, false, is_first)
		} else {
			f32(0)
		}
		tracks[idx].offset = total_offset + offset
		total_offset = total_offset + offset + tracks[idx].base_size
		if is_non_collapsed_track {
			seen_non_collapsed_track = true
		}
	}
}

fn reversed_content_keyword(k AlignContentKeyword) AlignContentKeyword {
	return match k {
		.start { .end }
		.end { .start }
		.flex_start { .flex_end }
		.flex_end { .flex_start }
		.stretch { .end }
		else { k }
	}
}

// align_and_position_item sizes, aligns and lays out one grid item, returning its
// scrollable overflow contribution, y position and height.
fn (mut t LayoutTree) align_and_position_item(node NodeId, order u32, grid_area Rect, container_justify_items ?AlignItems, container_align_items ?AlignItems, baseline_shim f32, direction Direction, container_border_box_width f32, container_border Rect, container_is_scroll_container bool) (Rect, f32, f32) {
	grid_area_size := Size{grid_area.right - grid_area.left, grid_area.bottom - grid_area.top}
	style := &t.nodes[node.index()].style
	overflow := style.overflow
	contain := style.contain
	scrollbar_width := style.scrollbar_width
	aspect_ratio := style.aspect_ratio
	item_direction := style.direction
	// Self-relative keywords resolve against the item's own direction (inline axis only).
	mut justify_self := ?AlignItems(none)
	if js := style.justify_self {
		justify_self = js.resolve_self_relative(item_direction, direction, true)
	}
	mut align_self := ?AlignItems(none)
	if as_ := style.align_self {
		align_self = as_.resolve_self_relative(item_direction, direction, false)
	}
	mut container_h := ?AlignItems(none)
	if ji := container_justify_items {
		container_h = ji.resolve_self_relative(item_direction, direction, true)
	}
	mut container_v := ?AlignItems(none)
	if ai := container_align_items {
		container_v = ai.resolve_self_relative(item_direction, direction, false)
	}

	position := style.position
	inset_h_start := style.inset.left.maybe_resolve(grid_area_size.width)
	inset_h_end := style.inset.right.maybe_resolve(grid_area_size.width)
	inset_v_start := style.inset.top.maybe_resolve(grid_area_size.height)
	inset_v_end := style.inset.bottom.maybe_resolve(grid_area_size.height)
	padding := style.padding.resolve_or_zero(grid_area_size.width)
	border := style.border.resolve_or_zero(grid_area_size.width)
	padding_border_size := (padding + border).sum_axes()
	adjust := box_sizing_adjustment(style.box_sizing, padding_border_size)
	size_style := style.size
	inherent_size := size_style.maybe_resolve(grid_area_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
	min_size := style.min_size.maybe_resolve(grid_area_size).maybe_add(adjust).or(padding_border_size).maybe_max(padding_border_size).maybe_apply_aspect_ratio(aspect_ratio)
	max_size := style.max_size.maybe_resolve(grid_area_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)

	// Default alignment when neither the item nor the container sets one: stretch,
	// unless the item has a size (or, vertically, an aspect ratio).
	align_h := justify_self or {
		container_h or {
			if is_some(inherent_size.width) || size_style.width.is_sizing_keyword() {
				AlignItems{.start, .unsafe}
			} else {
				align_stretch
			}
		}
	}
	align_v := align_self or {
		container_v or {
			if is_some(inherent_size.height) || size_style.height.is_sizing_keyword()
				|| is_some(aspect_ratio) {
				AlignItems{.start, .unsafe}
			} else {
				align_stretch
			}
		}
	}

	// Both horizontal and vertical margins resolve against the grid area's width.
	margin := style.margin.maybe_resolve(grid_area_size.width)

	area_minus_margins := Size{
		width:  maybe_sub(maybe_sub(grid_area_size.width, margin.left), margin.right)
		height: maybe_sub(maybe_sub(grid_area_size.height, margin.top), margin.bottom) - baseline_shim
	}

	// Sizing keywords resolve exactly or by measuring under a constraint.
	kw_w := if is_none(inherent_size.width) {
		resolve_sizing_keyword(size_style.width, area_minus_margins.width, grid_area_size.width)
	} else {
		SizingKeywordResolution{}
	}
	kw_h := if is_none(inherent_size.height) {
		resolve_sizing_keyword(size_style.height, area_minus_margins.height, grid_area_size.height)
	} else {
		SizingKeywordResolution{}
	}
	mut keyword_measured := size_none
	if kw_w.kind == .measure && kw_h.kind == .measure && position != .absolute {
		keyword_measured = t.measure_child_size_both(node, size_none, grid_area_size, AvailableSize{kw_w.available, kw_h.available},
			.inherent_size, line_false)
	}

	mut width := inherent_size.width
	if is_none(width) {
		if position == .absolute && is_some(inset_h_start) && is_some(inset_h_end) {
			width = f32_max(area_minus_margins.width - inset_h_start - inset_h_end, 0)
		} else if kw_w.kind == .exact {
			width = kw_w.exact
		} else if kw_w.kind == .measure {
			width = if is_some(keyword_measured.width) {
				keyword_measured.width
			} else {
				t.measure_child_size(node, size_none, grid_area_size, AvailableSize{kw_w.available, definite(area_minus_margins.height)},
					.inherent_size, .horizontal, line_false)
			}
		} else if is_some(margin.left) && is_some(margin.right) && align_h == align_stretch
			&& position != .absolute {
			width = area_minus_margins.width
		}
	}
	// Reapply aspect ratio after stretch and absolute position width adjustments
	mut s1 := Size{width, inherent_size.height}.maybe_apply_aspect_ratio(aspect_ratio)
	width = s1.width
	mut height := s1.height
	if is_none(height) {
		if position == .absolute && is_some(inset_v_start) && is_some(inset_v_end) {
			height = f32_max(area_minus_margins.height - inset_v_start - inset_v_end, 0)
		} else if kw_h.kind == .exact {
			height = kw_h.exact
		} else if kw_h.kind == .measure {
			height = if is_some(keyword_measured.height) {
				keyword_measured.height
			} else {
				w := if is_some(width) {
					definite(width)
				} else {
					definite(area_minus_margins.width)
				}
				t.measure_child_size(node, Size{width, none_f32}, grid_area_size, AvailableSize{w, kw_h.available},
					.inherent_size, .vertical, line_false)
			}
		} else if is_some(margin.top) && is_some(margin.bottom) && align_v == align_stretch
			&& position != .absolute {
			height = area_minus_margins.height
		}
	}
	s1 = Size{width, height}.maybe_apply_aspect_ratio(aspect_ratio).maybe_clamp(min_size,
		max_size)

	// Layout node
	avail := AvailableSize{definite(area_minus_margins.width), definite(area_minus_margins.height)}
	size := if position == .absolute && !s1.both_axis_defined() {
		t.measure_child_size_both(node, s1, grid_area_size, avail, .inherent_size, line_false)
	} else {
		s1
	}
	layout_output := t.perform_child_layout(node, size, grid_area_size, avail, .inherent_size,
		line_false)
	final := size.or(layout_output.size).maybe_clamp(min_size, max_size)

	x, x_margin_start, x_margin_end := align_item_within_area(grid_area.left, grid_area.right,
		justify_self or { align_h }, final.width, position, inset_h_start, inset_h_end, margin.left,
		margin.right, 0, direction)
	y, y_margin_start, y_margin_end := align_item_within_area(grid_area.top, grid_area.bottom,
		align_self or { align_v }, final.height, position, inset_v_start, inset_v_end, margin.top,
		margin.bottom, baseline_shim, .ltr)

	scrollbar_size := Size{
		width:  if overflow.y == .scroll { scrollbar_width } else { f32(0) }
		height: if overflow.x == .scroll { scrollbar_width } else { f32(0) }
	}
	t.set_unrounded_layout(node, Layout{
		order:                    order
		location:                 Point{x, y}
		size:                     final
		scrollable_overflow_rect: layout_output.scrollable_overflow_rect
		scrollbar_size:           scrollbar_size
		padding:                  padding
		border:                   border
		margin:                   Rect{x_margin_start, x_margin_end, y_margin_start, y_margin_end}
	})
	// Contributions are measured from the container's padding-box origin (mirrored in RTL).
	contribution_location := if direction.is_rtl() {
		Point{container_border_box_width - (x + final.width) - container_border.right, y - container_border.top}
	} else {
		Point{x - container_border.left, y - container_border.top}
	}
	contribution := compute_scrollable_overflow_contribution(contribution_location, final,
		layout_output.scrollable_overflow_rect, overflow, contain, container_is_scroll_container)
	return contribution, y, final.height
}

// align_item_within_area returns the item's start position and resolved margins
// in one axis.
fn align_item_within_area(area_start f32, area_end f32, alignment AlignItems, resolved_size f32, position Position, inset_start f32, inset_end f32, margin_start f32, margin_end f32, baseline_shim f32, direction Direction) (f32, f32, f32) {
	non_auto_start := or_f32(margin_start, 0) + baseline_shim
	non_auto_end := or_f32(margin_end, 0)
	area_size := f32_max(area_end - area_start, 0)
	free_space := f32_max(area_size - resolved_size - non_auto_start - non_auto_end, 0)
	// Expand auto margins to fill available space
	auto_count := int(is_none(margin_start)) + int(is_none(margin_end))
	auto_size := if auto_count > 0 { free_space / f32(auto_count) } else { f32(0) }
	resolved_start := or_f32(margin_start, auto_size) + baseline_shim
	resolved_end := or_f32(margin_end, auto_size)

	overflows := resolved_size + non_auto_start + non_auto_end > area_size
	keyword := resolve_self_alignment_safety(alignment, overflows)
	alignment_based_offset := match keyword {
		// Baseline alignment is treated as start (as Taffy does).
		.start, .flex_start, .baseline, .stretch, .self_start {
			if direction.is_rtl() {
				area_size - resolved_size - resolved_end
			} else {
				resolved_start
			}
		}
		.end, .flex_end, .self_end {
			if direction.is_rtl() {
				resolved_start
			} else {
				area_size - resolved_size - resolved_end
			}
		}
		.center {
			(area_size - resolved_size + resolved_start - resolved_end) / 2
		}
	}
	offset_within_area := if position == .absolute {
		if is_some(inset_start) && is_some(inset_end) {
			if direction.is_rtl() {
				area_size - inset_end - resolved_size - non_auto_end
			} else {
				inset_start + non_auto_start
			}
		} else if is_some(inset_start) {
			inset_start + non_auto_start
		} else if is_some(inset_end) {
			area_size - inset_end - resolved_size - non_auto_end
		} else {
			alignment_based_offset
		}
	} else {
		alignment_based_offset
	}
	mut start := area_start + offset_within_area
	if position == .relative {
		relative_inset := if direction.is_rtl() {
			or_f32(-inset_end, inset_start)
		} else {
			or_f32(inset_start, -inset_end)
		}
		start += or_f32(relative_inset, 0)
	}
	return start, resolved_start, resolved_end
}
