module layout

// Flexbox layout, ported from Taffy 0.14 `compute/flexbox.rs`
// (https://github.com/DioxusLabs/taffy, MIT), following
// https://www.w3.org/TR/css-flexbox-1/#layout-algorithm. Taffy's `flexbox_balance`
// feature (not enabled by Bevy) is left out. Flex lines are index ranges into the
// item array instead of Rust slices.

struct FlexItem {
mut:
	node                       NodeId
	order                      u32
	size                       Size
	size_style                 DimensionSize
	min_size                   Size
	max_size                   Size
	aspect_ratio               f32
	align_self                 AlignItems
	overflow                   OverflowPoint
	contain                    Contain
	scrollbar_width            f32
	flex_shrink                f32
	flex_grow                  f32
	flex_basis_is_definite     bool
	resolved_minimum_main_size f32
	inset                      Rect
	margin                     Rect
	margin_is_auto             RectBool
	padding                    Rect
	border                     Rect
	flex_basis                 f32
	inner_flex_basis           f32
	violation                  f32
	frozen                     bool
	content_flex_fraction      f32
	hypothetical_inner_size    Size
	hypothetical_outer_size    Size
	target_size                Size
	outer_target_size          Size
	baseline                   f32
	offset_main                f32
	offset_cross               f32
}

@[inline]
fn (i &FlexItem) is_scroll_container() bool {
	return i.overflow.is_scroll_container()
}

@[inline]
fn (i &FlexItem) participates_in_baseline_alignment(dir FlexDirection) bool {
	return i.align_self == align_baseline && !i.margin_is_auto.cross_start(dir)
		&& !i.margin_is_auto.cross_end(dir)
}

struct FlexLine {
mut:
	start        int
	end          int
	cross_size   f32
	offset_cross f32
}

@[inline]
fn (l &FlexLine) len() int {
	return l.end - l.start
}

struct AlgoConstants {
mut:
	dir                                    FlexDirection
	layout_direction                       Direction
	is_row                                 bool
	is_column                              bool
	is_wrap                                bool
	is_wrap_reverse                        bool
	min_size                               Size
	max_size                               Size
	margin                                 Rect
	border                                 Rect
	content_box_inset                      Rect
	scrollbar_gutter                       Point
	is_scroll_container                    bool
	gap                                    Size
	align_items                            AlignItems
	align_content                          AlignContent
	justify_content                        ?AlignContent
	node_outer_size                        Size
	node_inner_size                        Size
	known_main_size_is_definite            bool
	has_definite_main_size                 bool
	has_definite_cross_size                bool
	cross_axis_available_space_is_definite bool
	container_size                         Size
	inner_container_size                   Size
}

// compute_flexbox_layout is Taffy's `compute_flexbox_layout`.
fn (mut t LayoutTree) compute_flexbox_layout(node NodeId, inputs LayoutInput) LayoutOutput {
	known_dimensions := inputs.known_dimensions
	parent_size := inputs.parent_size
	style := &t.nodes[node.index()].style

	contain := style.contain
	aspect_ratio := style.aspect_ratio
	padding := style.padding.resolve_or_zero(parent_size.width)
	border := style.border.resolve_or_zero(parent_size.width)
	padding_border_sum := padding.sum_axes() + border.sum_axes()
	adjust := box_sizing_adjustment(style.box_sizing, padding_border_sum)
	min_size := style.min_size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
	max_size := style.max_size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
	clamped_style_size := if inputs.sizing_mode == .inherent_size {
		style.size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust).maybe_clamp(min_size,
			max_size)
	} else {
		size_none
	}
	// The size of the container is floored by the padding and border
	styled_based_known_dimensions := known_dimensions.or(min_max_definite(min_size, max_size).or(clamped_style_size).maybe_max(padding_border_sum))

	// Short-circuit when the size is all that is needed and it is already known.
	if inputs.run_mode == .compute_size {
		if styled_based_known_dimensions.both_axis_defined() {
			return layout_output_from_outer_size(styled_based_known_dimensions)
		}
		if inputs.axis == .horizontal && is_some(styled_based_known_dimensions.width) {
			return layout_output_from_outer_size(Size{styled_based_known_dimensions.width, 0})
		}
	}

	// Definiteness flags only apply to dimensions the parent passed as known.
	known_dimensions_are_definite := SizeBool{inputs.known_dimensions_are_definite.width
		|| is_none(known_dimensions.width), inputs.known_dimensions_are_definite.height
		|| is_none(known_dimensions.height)}
	mut prelim := inputs
	prelim.known_dimensions = styled_based_known_dimensions
	prelim.known_dimensions_are_definite = known_dimensions_are_definite
	mut output := t.compute_flexbox_preliminary(node, prelim)
	if contain.suppresses_baseline() {
		output.first_baseline = none_f32
	}
	return output
}

fn (mut t LayoutTree) compute_flexbox_preliminary(node NodeId, inputs LayoutInput) LayoutOutput {
	known_dimensions := inputs.known_dimensions
	parent_size := inputs.parent_size
	run_mode := inputs.run_mode

	// Define some general constants we will need for the remainder of the algorithm.
	mut constants := t.compute_flex_constants(&t.nodes[node.index()].style, known_dimensions,
		inputs.known_dimensions_are_definite, parent_size, inputs.available_space)

	// 9.1. Initial Setup
	// 1. Generate anonymous flex items as described in §4 Flex Items.
	mut items := t.generate_anonymous_flex_items(node, &constants)

	// 9.2. Line Length Determination
	// 2. Determine the available main and cross space for the flex items
	available_space := determine_available_space(known_dimensions, inputs.available_space,
		&constants)

	// 3. Determine the flex base size and hypothetical main size of each item.
	t.determine_flex_base_size(&constants, available_space, mut items)

	// 9.3. Main Size Determination
	// 5. Collect flex items into flex lines.
	mut lines := collect_flex_lines(&constants, available_space, items)

	// If container size is undefined, determine the container's main size and then
	// re-resolve gaps based on the newly determined size.
	inner_main := constants.node_inner_size.main(constants.dir)
	if is_some(inner_main) {
		outer_main_size := inner_main + constants.content_box_inset.main_axis_sum(constants.dir)
		constants.inner_container_size.set_main(constants.dir, inner_main)
		constants.container_size.set_main(constants.dir, outer_main_size)
	} else {
		t.determine_container_main_size(available_space, lines, mut items, mut constants)
		constants.node_inner_size.set_main(constants.dir, constants.inner_container_size.main(constants.dir))
		constants.node_outer_size.set_main(constants.dir, constants.container_size.main(constants.dir))
		// Re-resolve percentage gaps
		style := &t.nodes[node.index()].style
		inner_container_size := constants.inner_container_size.main(constants.dir)
		new_gap := style.gap.main(constants.dir).resolve_or_zero(inner_container_size)
		constants.gap.set_main(constants.dir, new_gap)
	}

	// 6. Resolve the flexible lengths of all the flex items to find their used main size.
	for line in lines {
		resolve_flexible_lengths(line, mut items, &constants)
	}

	// 9.4. Cross Size Determination
	// 7. Determine the hypothetical cross size of each item.
	for line in lines {
		t.determine_hypothetical_cross_size(line, mut items, &constants, available_space)
	}

	// Calculate child baselines (only when needed).
	t.calculate_children_base_lines(known_dimensions, available_space, lines, mut items,
		&constants)

	// 8. Calculate the cross size of each flex line.
	calculate_cross_size(mut lines, items, known_dimensions, &constants)

	// 9. Handle 'align-content: stretch'.
	handle_align_content_stretch(mut lines, known_dimensions, &constants)

	// 10. visibility:collapse is not supported.

	// 11. Determine the used cross size of each flex item.
	t.determine_used_cross_size(lines, mut items, &constants)

	// 9.5. Main-Axis Alignment
	// 12. Distribute any remaining free space.
	distribute_remaining_free_space(lines, mut items, &constants)

	// 9.6. Cross-Axis Alignment
	// 13. Resolve cross-axis auto margins (also includes 14).
	resolve_cross_axis_auto_margins(lines, mut items, &constants)

	// 15. Determine the flex container's used cross size.
	total_line_cross_size := determine_container_cross_size(lines, known_dimensions, mut
		constants)

	// If our caller does not care about performing layout we are done now.
	if run_mode == .compute_size {
		return layout_output_from_outer_size(constants.container_size)
	}

	// 16. Align all flex lines per align-content.
	align_flex_lines_per_align_content(mut lines, &constants, total_line_cross_size)

	// Do a final layout pass and gather the resulting layouts
	inflow_overflow_rect := t.final_layout_pass(lines, mut items, &constants)

	// Before returning we perform absolute layout on all absolutely positioned children
	absolute_overflow_rect := t.perform_flex_absolute_layout(node, &constants)

	len := t.nodes[node.index()].children.len
	for order in 0 .. len {
		child := t.nodes[node.index()].children[order]
		if t.nodes[child.index()].style.display == .none {
			t.set_unrounded_layout(child, layout_with_order(u32(order)))
			t.perform_child_layout(child, size_none, size_none, available_max_content,
				.content_size, line_false)
		}
	}

	// 8.5. Flex Container Baselines: from the startmost flex line (the last one for
	// wrap-reverse containers).
	mut first_vertical_baseline := none_f32
	if lines.len > 0 {
		line := if constants.is_wrap_reverse { lines[lines.len - 1] } else { lines[0] }
		if line.len() > 0 {
			if constants.is_column {
				idx := if constants.dir.is_reverse() { line.end - 1 } else { line.start }
				first_vertical_baseline = items[idx].baseline
			} else {
				mut found := line.start
				for i in line.start .. line.end {
					if items[i].participates_in_baseline_alignment(constants.dir) {
						found = i
						break
					}
				}
				first_vertical_baseline = items[found].baseline
			}
		}
	}

	return LayoutOutput{
		size:                     constants.container_size
		scrollable_overflow_rect: inflow_overflow_rect.union(absolute_overflow_rect)
		first_baseline:           first_vertical_baseline
	}
}

fn (t &LayoutTree) compute_flex_constants(style &Style, known_dimensions Size, known_dimensions_are_definite SizeBool, parent_size Size, available_space AvailableSize) AlgoConstants {
	dir := style.flex_direction
	is_row := dir.is_row()
	is_column := dir.is_column()
	is_wrap := style.flex_wrap != .no_wrap
	is_wrap_reverse := style.flex_wrap == .wrap_reverse

	aspect_ratio := style.aspect_ratio
	margin := style.margin.resolve_or_zero(parent_size.width)
	padding := style.padding.resolve_or_zero(parent_size.width)
	border := style.border.resolve_or_zero(parent_size.width)
	padding_border_sum := padding.sum_axes() + border.sum_axes()
	adjust := box_sizing_adjustment(style.box_sizing, padding_border_sum)

	align_items := style.align_items or { align_stretch }
	align_content := style.align_content or { content_stretch }
	layout_direction := style.direction

	// Scrollbar gutters are reserved when overflow is `scroll` (axes transposed).
	scrollbar_gutter := style.overflow.scrollbar_gutter(style.scrollbar_width)
	mut content_box_inset := padding + border
	content_box_inset.bottom += scrollbar_gutter.y
	if layout_direction == .ltr {
		content_box_inset.right += scrollbar_gutter.x
	} else {
		content_box_inset.left += scrollbar_gutter.x
	}

	node_outer_size := known_dimensions
	node_inner_size := node_outer_size.maybe_sub(content_box_inset.sum_axes())
	known_main_size_is_definite := known_dimensions_are_definite.main(dir)
	has_definite_main_size := known_main_size_is_definite && is_some(known_dimensions.main(dir))
	has_definite_cross_size := known_dimensions_are_definite.cross(dir)
		&& is_some(known_dimensions.cross(dir))
	cross_axis_available_space_is_definite := has_definite_cross_size
		|| available_space.cross(dir).kind == .definite
	gap := style.gap.resolve_or_zero(node_inner_size.or(size_zero))

	return AlgoConstants{
		dir:                                    dir
		layout_direction:                       layout_direction
		is_row:                                 is_row
		is_column:                              is_column
		is_wrap:                                is_wrap
		is_wrap_reverse:                        is_wrap_reverse
		min_size:                               style.min_size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
		max_size:                               style.max_size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
		margin:                                 margin
		border:                                 border
		gap:                                    gap
		content_box_inset:                      content_box_inset
		scrollbar_gutter:                       scrollbar_gutter
		is_scroll_container:                    style.overflow.is_scroll_container()
		align_items:                            align_items
		align_content:                          align_content
		justify_content:                        style.justify_content
		node_outer_size:                        node_outer_size
		node_inner_size:                        node_inner_size
		known_main_size_is_definite:            known_main_size_is_definite
		has_definite_main_size:                 has_definite_main_size
		has_definite_cross_size:                has_definite_cross_size
		cross_axis_available_space_is_definite: cross_axis_available_space_is_definite
		container_size:                         size_zero
		inner_container_size:                   size_zero
	}
}

fn (t &LayoutTree) generate_anonymous_flex_items(node NodeId, constants &AlgoConstants) []FlexItem {
	// Percentage sizes of items resolve against the container's inner size, but only
	// if that size is definite.
	percent_resolution_size := if constants.known_main_size_is_definite {
		constants.node_inner_size
	} else {
		constants.node_inner_size.with_main(constants.dir, none_f32)
	}
	children := t.nodes[node.index()].children
	mut items := []FlexItem{cap: children.len}
	for index, child in children {
		cs := &t.nodes[child.index()].style
		if cs.position == .absolute || cs.display == .none {
			continue
		}
		aspect_ratio := cs.aspect_ratio
		inner_w := constants.node_inner_size.width
		padding := cs.padding.resolve_or_zero(inner_w)
		border := cs.border.resolve_or_zero(inner_w)
		pb_sum := (padding + border).sum_axes()
		adjust := box_sizing_adjustment(cs.box_sizing, pb_sum)
		align_self := cs.align_self or { constants.align_items }
		items << FlexItem{
			node:            child
			order:           u32(index)
			size:            cs.size.maybe_resolve(percent_resolution_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
			size_style:      cs.size
			min_size:        cs.min_size.maybe_resolve(percent_resolution_size).maybe_add(adjust)
			max_size:        cs.max_size.maybe_resolve(percent_resolution_size).maybe_add(adjust)
			aspect_ratio:    aspect_ratio
			inset:           cs.inset.maybe_resolve_size(constants.node_inner_size)
			margin:          cs.margin.resolve_or_zero(inner_w)
			margin_is_auto:  cs.margin.is_auto()
			padding:         padding
			border:          border
			align_self:      align_self.resolve_self_relative(cs.direction, constants.layout_direction,
				constants.is_column)
			overflow:        cs.overflow
			contain:         cs.contain
			scrollbar_width: cs.scrollbar_width
			flex_grow:       cs.flex_grow
			flex_shrink:     cs.flex_shrink
		}
	}
	return items
}

fn determine_available_space(known_dimensions Size, outer_available_space AvailableSize, constants &AlgoConstants) AvailableSize {
	// min/max/preferred size styles have already been applied to known_dimensions.
	width := if is_some(known_dimensions.width) {
		definite(known_dimensions.width - constants.content_box_inset.horizontal_axis_sum())
	} else {
		outer_available_space.width.maybe_sub(constants.margin.horizontal_axis_sum()).maybe_sub(constants.content_box_inset.horizontal_axis_sum())
	}
	height := if is_some(known_dimensions.height) {
		definite(known_dimensions.height - constants.content_box_inset.vertical_axis_sum())
	} else {
		outer_available_space.height.maybe_sub(constants.margin.vertical_axis_sum()).maybe_sub(constants.content_box_inset.vertical_axis_sum())
	}
	return AvailableSize{width, height}
}

fn (mut t LayoutTree) determine_flex_base_size(constants &AlgoConstants, available_space AvailableSize, mut items []FlexItem) {
	dir := constants.dir
	for mut child in items {
		cs := &t.nodes[child.node.index()].style

		// Parent size for child sizing
		cross_axis_parent_size := constants.node_inner_size.cross(dir)
		child_parent_size := size_from_cross(dir, cross_axis_parent_size)

		// Available space for child sizing. Min/max sizes transferred through the
		// aspect ratio are taken into account (csswg-drafts#10997).
		cross_axis_margin_sum := constants.margin.cross_axis_sum(dir)
		transferred_min_size := child.min_size.maybe_apply_aspect_ratio(child.aspect_ratio)
		transferred_max_size := child.max_size.maybe_apply_aspect_ratio(child.aspect_ratio)
		child_min_cross := maybe_add(transferred_min_size.cross(dir), cross_axis_margin_sum)
		child_max_cross := maybe_add(transferred_max_size.cross(dir), cross_axis_margin_sum)

		// Clamp available space by min- and max- size
		ac := available_space.cross(dir)
		cross_axis_available_space := match ac.kind {
			.definite {
				definite(maybe_clamp(or_f32(cross_axis_parent_size, ac.value), child_min_cross,
					child_max_cross))
			}
			.min_content {
				if is_some(child_min_cross) { definite(child_min_cross) } else { min_content }
			}
			.max_content {
				if is_some(child_max_cross) { definite(child_max_cross) } else { max_content }
			}
		}

		// Known dimensions for child sizing
		mut child_cross_size_is_definite := is_some(child.size.cross(dir))
		mut ckd := child.size.with_main(dir, none_f32)
		// Clamp the definite cross size by the cross min/max sizes so that sizes
		// transferred through an intrinsic aspect ratio are based on the used cross size.
		ckd.set_cross(dir, maybe_clamp(ckd.cross(dir), transferred_min_size.cross(dir),
			transferred_max_size.cross(dir)))
		if child.align_self == align_stretch && !child.margin_is_auto.cross_start(dir)
			&& !child.margin_is_auto.cross_end(dir) && is_none(ckd.cross(dir)) {
			ckd.set_cross(dir, maybe_sub(cross_axis_available_space.into_option(), child.margin.cross_axis_sum(dir)))
			// A stretched item's cross size is definite if the container's is.
			child_cross_size_is_definite = !constants.is_wrap && constants.has_definite_cross_size
				&& is_some(cross_axis_parent_size)
		}
		child_known_dimensions := ckd

		container_width := constants.node_inner_size.main(dir)
		box_sizing_main := if cs.box_sizing == .content_box {
			p := cs.padding.resolve_or_zero(container_width)
			b := cs.border.resolve_or_zero(container_width)
			(p + b).sum_axes().main(dir)
		} else {
			f32(0)
		}
		// Percentage flex basis values resolve against a definite inner main size only.
		percent_resolution_main_size := if constants.known_main_size_is_definite {
			constants.node_inner_size.main(dir)
		} else {
			none_f32
		}
		flex_basis_style := cs.flex_basis
		flex_basis := maybe_add(flex_basis_style.maybe_resolve(percent_resolution_main_size),
			box_sizing_main)

		child.flex_basis = t.flex_base_size(mut child, constants, available_space, flex_basis_style,
			flex_basis, percent_resolution_main_size, child_cross_size_is_definite, child_known_dimensions,
			child_parent_size, cross_axis_available_space)

		// Floor flex-basis by the padding_border_sum (matches Chrome and Firefox).
		padding_border_sum := child.padding.main_axis_sum(dir) + child.border.main_axis_sum(dir)
		child.flex_basis = f32_max(child.flex_basis, padding_border_sum)

		// The hypothetical main size is the item's flex base size clamped according to
		// its used min and max main sizes (and flooring the content box size at zero).
		child.inner_flex_basis = child.flex_basis - child.padding.main_axis_sum(dir) - child.border.main_axis_sum(dir)

		padding_border_axes_sums := (child.padding + child.border).sum_axes()

		// The main-axis parent size is not set here: a percentage size in an axis must
		// not contribute to a min-content contribution in that axis.
		auto_min := Size{child.overflow.x.maybe_into_automatic_min_size(), child.overflow.y.maybe_into_automatic_min_size()}
		style_min_main_size := child.min_size.or(auto_min).main(dir)

		child.resolved_minimum_main_size = if is_some(style_min_main_size) {
			style_min_main_size
		} else {
			child_available_space := available_min_content.with_cross(dir, cross_axis_available_space)
			min_content_main_size := t.measure_child_size(child.node, child_known_dimensions,
				child_parent_size, child_available_space, .content_size, dir.main_axis(),
				line_false)
			// 4.5. Automatic Minimum Size of Flex Items
			clamped := maybe_min(maybe_min(min_content_main_size, child.size.main(dir)),
				transferred_max_size.main(dir))
			maybe_max(clamped, padding_border_axes_sums.main(dir))
		}

		// Sizes transferred through the aspect ratio clamp the hypothetical main size only.
		hypothetical_inner_min_main := maybe_max(maybe_max(child.resolved_minimum_main_size,
			transferred_min_size.main(dir)), padding_border_axes_sums.main(dir))
		hypothetical_inner_size := maybe_clamp(child.flex_basis, hypothetical_inner_min_main,
			transferred_max_size.main(dir))
		hypothetical_outer_size := hypothetical_inner_size + child.margin.main_axis_sum(dir)
		child.hypothetical_inner_size.set_main(dir, hypothetical_inner_size)
		child.hypothetical_outer_size.set_main(dir, hypothetical_outer_size)
	}
}

// flex_base_size is the labelled `'flex_basis` block of Taffy's
// `determine_flex_base_size`.
fn (mut t LayoutTree) flex_base_size(mut child FlexItem, constants &AlgoConstants, available_space AvailableSize, flex_basis_style Dimension, flex_basis f32, percent_resolution_main_size f32, child_cross_size_is_definite bool, child_known_dimensions Size, child_parent_size Size, cross_axis_available_space AvailableSpace) f32 {
	dir := constants.dir
	// A. If the item has a definite used flex basis, that's the flex base size.
	// B. An aspect ratio, content flex basis and definite cross size: `child.size` was
	//    already resolved against the aspect ratio, so the main size covers it.
	main_size := child.size.main(dir)
	main_stretch_size := maybe_sub(percent_resolution_main_size, child.margin.main_axis_sum(dir))

	// A sizing-keyword flex basis is used in place of the main size property: stretch
	// resolves exactly, the others set the measuring constraint. Unresolvable keywords
	// behave as `content`.
	mut keyword_main_available_space := AvailableSpace{}
	mut has_keyword_space := false
	if flex_basis_style.is_content() {
		// Measure under the default constraint below.
	} else if flex_basis_style.is_sizing_keyword() {
		r := resolve_sizing_keyword(flex_basis_style, main_stretch_size, percent_resolution_main_size)
		if r.kind == .exact {
			child.flex_basis_is_definite = true
			return r.exact
		} else if r.kind == .measure {
			keyword_main_available_space = r.available
			has_keyword_space = true
		}
	} else {
		fb := or_f32(flex_basis, main_size)
		if is_some(fb) {
			child.flex_basis_is_definite = true
			return fb
		}
		r := resolve_sizing_keyword(child.size_style.main(dir), main_stretch_size, percent_resolution_main_size)
		if r.kind == .exact {
			child.flex_basis_is_definite = true
			return r.exact
		} else if r.kind == .measure {
			keyword_main_available_space = r.available
			has_keyword_space = true
		}
	}

	// C/D: covered by E below (vertical writing modes are not supported).

	// An aspect ratio and a definite cross size transfer to a definite base size (B).
	if child_cross_size_is_definite {
		cross := child_known_dimensions.cross(dir)
		if is_some(child.aspect_ratio) && is_some(cross) {
			child.flex_basis_is_definite = true
			return if dir.is_row() {
				cross * child.aspect_ratio
			} else {
				cross / child.aspect_ratio
			}
		}
	}

	// E. Otherwise, size the item into the available space using its used flex basis
	//    in place of its main size, treating a value of content as max-content.
	main_space := if has_keyword_space {
		keyword_main_available_space
	} else if available_space.main(dir).kind == .min_content {
		min_content
	} else {
		max_content
	}
	child_available_space := available_max_content.with_main(dir, main_space).with_cross(dir,
		cross_axis_available_space)
	return t.measure_child_size(child.node, child_known_dimensions, child_parent_size,
		child_available_space, .content_size, dir.main_axis(), line_false)
}

fn collect_flex_lines(constants &AlgoConstants, available_space AvailableSize, items []FlexItem) []FlexLine {
	// Wrapping requires a definite main size; otherwise all items share one line.
	if !constants.is_wrap || !constants.known_main_size_is_definite {
		return [FlexLine{
			start: 0
			end:   items.len
		}]
	}
	dir := constants.dir
	max_main := constants.max_size.main(dir)
	main_axis_available_space := if is_some(max_main) {
		mut available := available_space.main(dir).unwrap_or(max_main)
		// Without a definite main size the max size is the wrapping limit.
		if !constants.has_definite_main_size {
			available = f32_min(available, max_main)
		}
		definite(maybe_max(available, constants.min_size.main(dir)))
	} else {
		available_space.main(dir)
	}
	match main_axis_available_space.kind {
		// Under a max-content constraint items never wrap.
		.max_content {
			return [FlexLine{
				start: 0
				end:   items.len
			}]
		}
		// Under a min-content constraint every item gets its own line.
		.min_content {
			mut lines := []FlexLine{cap: items.len}
			for i in 0 .. items.len {
				lines << FlexLine{
					start: i
					end:   i + 1
				}
			}
			return lines
		}
		.definite {
			limit := main_axis_available_space.value
			main_axis_gap := constants.gap.main(dir)
			mut lines := []FlexLine{}
			mut start := 0
			for start < items.len {
				// Find the first item of the next line. Gaps only occur between items.
				mut line_length := f32(0)
				mut end := items.len
				for idx in start .. items.len {
					gap_contribution := if idx == start { f32(0) } else { main_axis_gap }
					line_length += items[idx].hypothetical_outer_size.main(dir) + gap_contribution
					if line_length > limit && idx != start {
						end = idx
						break
					}
				}
				lines << FlexLine{
					start: start
					end:   end
				}
				start = end
			}
			return lines
		}
	}
}

fn item_known_dimension_definiteness(constants &AlgoConstants, item &FlexItem) SizeBool {
	dir := constants.dir
	main_is_definite := constants.has_definite_main_size || item.flex_basis_is_definite
	// A cross size is definite if stretched, resolved from a definite style, or (for
	// cross widths) fit-content sized against definite available space.
	has_cross_auto_margins := item.margin_is_auto.cross_start(dir)
		|| item.margin_is_auto.cross_end(dir)
	cross_size := item.size_style.cross(dir)
	is_stretched := !has_cross_auto_margins
		&& (cross_size.is_stretch() || (item.align_self == align_stretch && cross_size.is_auto()))
	cross_is_definite := is_stretched || is_some(item.size.cross(dir))
		|| (!dir.is_row() && constants.cross_axis_available_space_is_definite)
	return SizeBool{true, true}.with_main(dir, main_is_definite).with_cross(dir, cross_is_definite)
}

@[inline]
fn flex_item_main_length(child &FlexItem, dir FlexDirection) f32 {
	padding_border_sum := (child.padding + child.border).main_axis_sum(dir)
	return f32_max(maybe_max(child.flex_basis, child.min_size.main(dir)) + child.margin.main_axis_sum(dir),
		padding_border_sum)
}

fn (mut t LayoutTree) determine_container_main_size(available_space AvailableSize, lines []FlexLine, mut items []FlexItem, mut constants AlgoConstants) {
	dir := constants.dir
	main_content_box_inset := constants.content_box_inset.main_axis_sum(dir)

	mut outer_main_size := constants.node_outer_size.main(dir)
	if is_none(outer_main_size) {
		am := available_space.main(dir)
		if am.kind == .definite {
			main_axis_gap := constants.gap.main(dir)
			mut longest_line_length := f32(0)
			for li, line in lines {
				mut total := f32(0)
				for i in line.start .. line.end {
					total += flex_item_main_length(unsafe { &items[i] }, dir)
				}
				l := total + sum_axis_gaps(main_axis_gap, line.len())
				if li == 0 || l > longest_line_length {
					longest_line_length = l
				}
			}
			size := longest_line_length + main_content_box_inset
			outer_main_size = if lines.len > 1 { f32_max(size, am.value) } else { size }
		} else if am.kind == .min_content && constants.is_wrap {
			mut longest_line_length := f32(0)
			for li, line in lines {
				mut total := f32(0)
				for i in line.start .. line.end {
					total += flex_item_main_length(unsafe { &items[i] }, dir)
				}
				l := total + sum_axis_gaps(constants.gap.main(dir), line.len())
				if li == 0 || l > longest_line_length {
					longest_line_length = l
				}
			}
			outer_main_size = longest_line_length + main_content_box_inset
		} else {
			// The flex container's max-content size is the largest sum of the item
			// contributions within a single line.
			mut main_size := f32(0)
			for line in lines {
				for i in line.start .. line.end {
					t.compute_content_flex_fraction(mut items[i], available_space, constants)
				}
				// The spec says to scale by the line's max flex fraction, but neither
				// Chrome nor Firefox do, so neither does Taffy.
				mut item_main_size_sum := f32(0)
				for i in line.start .. line.end {
					mut item := unsafe { &items[i] }
					flex_fraction := item.content_flex_fraction
					flex_contribution := if item.content_flex_fraction > 0 {
						f32_max(1, item.flex_grow) * flex_fraction
					} else if item.content_flex_fraction < 0 {
						scaled_shrink_factor := f32_max(1, item.flex_shrink) * item.inner_flex_basis
						if scaled_shrink_factor == 0 {
							f32(0)
						} else {
							scaled_shrink_factor * flex_fraction
						}
					} else {
						f32(0)
					}
					size := item.flex_basis + flex_contribution
					item.outer_target_size.set_main(dir, size)
					item.target_size.set_main(dir, size)
					item_main_size_sum += size
				}
				gap_sum := sum_axis_gaps(constants.gap.main(dir), line.len())
				main_size = f32_max(main_size, item_main_size_sum + gap_sum)
			}
			outer_main_size = main_size + main_content_box_inset
		}
	}

	outer_main_size = f32_max(maybe_clamp(outer_main_size, constants.min_size.main(dir),
		constants.max_size.main(dir)), main_content_box_inset - constants.scrollbar_gutter.main(dir))
	inner_main_size := f32_max(outer_main_size - main_content_box_inset, 0)
	constants.container_size.set_main(dir, outer_main_size)
	constants.inner_container_size.set_main(dir, inner_main_size)
	constants.node_inner_size.set_main(dir, inner_main_size)
}

// compute_content_flex_fraction computes an item's max-content flex fraction for
// `determine_container_main_size`.
fn (mut t LayoutTree) compute_content_flex_fraction(mut item FlexItem, available_space AvailableSize, constants &AlgoConstants) {
	dir := constants.dir
	style_min := item.min_size.main(dir)
	style_preferred := item.size.main(dir)
	style_max := item.max_size.main(dir)

	// Matches Chrome and Firefox (gentest padding_border_overrides_size_flex_basis_0).
	clamping_basis := maybe_max(item.flex_basis, style_preferred)
	flex_basis_min := if item.flex_shrink == 0 { clamping_basis } else { none_f32 }
	flex_basis_max := if item.flex_grow == 0 { clamping_basis } else { none_f32 }

	min_main_size := f32_max(or_f32(or_f32(maybe_max(style_min, flex_basis_min), flex_basis_min),
		item.resolved_minimum_main_size), item.resolved_minimum_main_size)
	max_main_size := or_f32(or_f32(maybe_min(style_max, flex_basis_max), flex_basis_max),
		inf_f32)
	margin_main := item.margin.main_axis_sum(dir)

	content_contribution := if is_some(style_preferred)
		&& (max_main_size <= min_main_size || max_main_size <= style_preferred) {
		// The clamping values override the content size anyway.
		f32_max(f32_min(style_preferred, max_main_size), min_main_size) + margin_main
	} else if max_main_size <= min_main_size {
		min_main_size + margin_main
	} else if item.is_scroll_container() {
		item.flex_basis + margin_main
	} else if is_some(style_preferred) {
		// A definite preferred main size is the content contribution (floored by
		// padding+border), so measuring the item can be skipped.
		item_pb_main := item.padding.main_axis_sum(dir) + item.border.main_axis_sum(dir)
		content_main_size := f32_max(style_preferred, item_pb_main) + margin_main
		if constants.is_row {
			maybe_clamp(content_main_size, style_min, style_max)
		} else {
			maybe_clamp(f32_max(content_main_size, item.flex_basis), style_min, style_max)
		}
	} else {
		cross_axis_parent_size := constants.node_inner_size.cross(dir)
		cross_axis_margin_sum := constants.margin.cross_axis_sum(dir)
		child_min_cross := maybe_add(item.min_size.cross(dir), cross_axis_margin_sum)
		child_max_cross := maybe_add(item.max_size.cross(dir), cross_axis_margin_sum)
		mut ac := available_space.cross(dir)
		if ac.kind == .definite {
			ac = definite(or_f32(cross_axis_parent_size, ac.value))
		}
		cross_axis_available_space := ac.maybe_clamp(child_min_cross, child_max_cross)
		child_available_space := available_space.with_cross(dir, cross_axis_available_space)

		mut ckd := item.size.with_main(dir, none_f32)
		if item.align_self == align_stretch && is_none(ckd.cross(dir)) {
			ckd.set_cross(dir, maybe_sub(cross_axis_available_space.into_option(), item.margin.cross_axis_sum(dir)))
		}
		measured_main_size := t.measure_child_size(item.node, ckd, constants.node_inner_size,
			child_available_space, .content_size, dir.main_axis(), line_false)
		// A known cross size transferred through the aspect ratio floors the content size.
		cross := ckd.cross(dir)
		transferred_main_size := if is_some(item.aspect_ratio) && is_some(cross) {
			if constants.is_row { cross * item.aspect_ratio } else { cross / item.aspect_ratio }
		} else {
			none_f32
		}
		content_main_size := maybe_max(measured_main_size, transferred_main_size) + margin_main
		// Asymmetric between rows and columns, matching WebKit and Firefox.
		if constants.is_row {
			maybe_clamp(content_main_size, style_min, style_max)
		} else {
			maybe_clamp(f32_max(content_main_size, item.flex_basis), style_min, style_max)
		}
	}
	diff := content_contribution - item.flex_basis
	item.content_flex_fraction = if diff > 0 {
		diff / f32_max(1, item.flex_grow)
	} else if diff < 0 {
		diff / (f32_max(1, item.flex_shrink) * item.inner_flex_basis)
	} else {
		f32(0)
	}
}

fn resolve_flexible_lengths(line FlexLine, mut items []FlexItem, constants &AlgoConstants) {
	dir := constants.dir
	total_main_axis_gap := sum_axis_gaps(constants.gap.main(dir), line.len())

	// 1. Determine the used flex factor.
	mut total_hypothetical_outer_main_size := f32(0)
	for i in line.start .. line.end {
		total_hypothetical_outer_main_size += items[i].hypothetical_outer_size.main(dir)
	}
	used_flex_factor := total_main_axis_gap + total_hypothetical_outer_main_size
	inner_main := constants.node_inner_size.main(dir)
	growing := used_flex_factor < or_f32(inner_main, 0)
	shrinking := used_flex_factor > or_f32(inner_main, 0)
	exactly_sized := !growing && !shrinking

	// 2. Size inflexible items.
	for i in line.start .. line.end {
		mut child := unsafe { &items[i] }
		inner_target_size := child.hypothetical_inner_size.main(dir)
		child.target_size.set_main(dir, inner_target_size)
		if exactly_sized || (child.flex_grow == 0 && child.flex_shrink == 0)
			|| (growing && child.flex_basis > child.hypothetical_inner_size.main(dir))
			|| (shrinking && child.flex_basis < child.hypothetical_inner_size.main(dir)) {
			child.frozen = true
			child.outer_target_size.set_main(dir, inner_target_size + child.margin.main_axis_sum(dir))
		}
	}
	if exactly_sized {
		return
	}

	// 3. Calculate initial free space.
	mut used_space := total_main_axis_gap
	for i in line.start .. line.end {
		c := unsafe { &items[i] }
		used_space += if c.frozen {
			c.outer_target_size.main(dir)
		} else {
			c.flex_basis + c.margin.main_axis_sum(dir)
		}
	}
	initial_free_space := or_f32(maybe_sub(inner_main, used_space), 0)

	// 4. Loop
	for {
		// a. Check for flexible items.
		mut all_frozen := true
		for i in line.start .. line.end {
			if !items[i].frozen {
				all_frozen = false
				break
			}
		}
		if all_frozen {
			break
		}

		// b. Calculate the remaining free space.
		mut used := total_main_axis_gap
		mut sum_flex_grow := f32(0)
		mut sum_flex_shrink := f32(0)
		for i in line.start .. line.end {
			c := unsafe { &items[i] }
			if c.frozen {
				used += c.outer_target_size.main(dir)
			} else {
				used += c.flex_basis + c.margin.main_axis_sum(dir)
				sum_flex_grow += c.flex_grow
				sum_flex_shrink += c.flex_shrink
			}
		}
		free_space := if growing && sum_flex_grow < 1 {
			maybe_min(initial_free_space * sum_flex_grow - total_main_axis_gap, maybe_sub(inner_main,
				used))
		} else if shrinking && sum_flex_shrink < 1 {
			maybe_max(initial_free_space * sum_flex_shrink - total_main_axis_gap, maybe_sub(inner_main,
				used))
		} else {
			or_f32(maybe_sub(inner_main, used), used_flex_factor - used)
		}

		// c. Distribute free space proportional to the flex factors.
		if is_normal(free_space) {
			if growing && sum_flex_grow > 0 {
				for i in line.start .. line.end {
					mut c := unsafe { &items[i] }
					if !c.frozen {
						c.target_size.set_main(dir, c.flex_basis + free_space * (c.flex_grow / sum_flex_grow))
					}
				}
			} else if shrinking && sum_flex_shrink > 0 {
				mut sum_scaled_shrink_factor := f32(0)
				for i in line.start .. line.end {
					if !items[i].frozen {
						sum_scaled_shrink_factor += items[i].inner_flex_basis * items[i].flex_shrink
					}
				}
				if sum_scaled_shrink_factor > 0 {
					for i in line.start .. line.end {
						mut c := unsafe { &items[i] }
						if !c.frozen {
							scaled_shrink_factor := c.inner_flex_basis * c.flex_shrink
							c.target_size.set_main(dir, c.flex_basis +
								free_space * (scaled_shrink_factor / sum_scaled_shrink_factor))
						}
					}
				}
			}
		}

		// d. Fix min/max violations.
		mut total_violation := f32(0)
		for i in line.start .. line.end {
			mut c := unsafe { &items[i] }
			if c.frozen {
				continue
			}
			clamped := f32_max(maybe_clamp(c.target_size.main(dir), c.resolved_minimum_main_size,
				c.max_size.main(dir)), 0)
			c.violation = clamped - c.target_size.main(dir)
			c.target_size.set_main(dir, clamped)
			c.outer_target_size.set_main(dir, c.target_size.main(dir) + c.margin.main_axis_sum(dir))
			total_violation += c.violation
		}

		// e. Freeze over-flexed items.
		for i in line.start .. line.end {
			mut c := unsafe { &items[i] }
			if c.frozen {
				continue
			}
			if total_violation > 0 {
				c.frozen = c.violation > 0
			} else if total_violation < 0 {
				c.frozen = c.violation < 0
			} else {
				c.frozen = true
			}
		}
	}
}

fn (mut t LayoutTree) determine_hypothetical_cross_size(line FlexLine, mut items []FlexItem, constants &AlgoConstants, available_space AvailableSize) {
	dir := constants.dir
	for i in line.start .. line.end {
		mut child := unsafe { &items[i] }
		padding_border_sum := (child.padding + child.border).cross_axis_sum(dir)
		child_known_main := definite(constants.container_size.main(dir))

		// Sizes transferred through the aspect ratio clamp the hypothetical cross size.
		transferred_min_cross := child.min_size.maybe_apply_aspect_ratio(child.aspect_ratio).cross(dir)
		transferred_max_cross := child.max_size.maybe_apply_aspect_ratio(child.aspect_ratio).cross(dir)

		child_cross := maybe_max(maybe_clamp(child.size.cross(dir), transferred_min_cross,
			transferred_max_cross), padding_border_sum)
		mut child_available_cross := available_space.cross(dir).maybe_clamp(transferred_min_cross,
			transferred_max_cross).maybe_max(padding_border_sum)

		// A sizing-keyword cross size sets the measuring constraint (stretch is handled
		// in determine_used_cross_size).
		cross_stretch_size := maybe_sub(constants.node_inner_size.cross(dir), child.margin.cross_axis_sum(dir))
		r := resolve_sizing_keyword(child.size_style.cross(dir), cross_stretch_size, constants.node_inner_size.cross(dir))
		if r.kind == .measure {
			child_available_cross = r.available
		}

		child_inner_cross := if is_some(child_cross) {
			child_cross
		} else {
			out := t.compute_child_layout(child.node, LayoutInput{
				run_mode:                      .compute_size
				sizing_mode:                   .content_size
				axis:                          requested_axis(dir.cross_axis())
				known_dimensions:              Size{
					width:  if constants.is_row { child.target_size.width } else { child_cross }
					height: if constants.is_row { child_cross } else { child.target_size.height }
				}
				known_dimensions_are_definite: item_known_dimension_definiteness(constants, child)
				parent_size:                   constants.node_inner_size
				available_space:               AvailableSize{
					width:  if constants.is_row { child_known_main } else { child_available_cross }
					height: if constants.is_row { child_available_cross } else { child_known_main }
				}
			})
			f32_max(maybe_clamp(out.size.get_abs(dir.cross_axis()), transferred_min_cross,
				transferred_max_cross), padding_border_sum)
		}
		child.hypothetical_inner_size.set_cross(dir, child_inner_cross)
		child.hypothetical_outer_size.set_cross(dir, child_inner_cross + child.margin.cross_axis_sum(dir))
	}
}

fn (mut t LayoutTree) calculate_children_base_lines(node_size Size, available_space AvailableSize, lines []FlexLine, mut items []FlexItem, constants &AlgoConstants) {
	// Baseline alignment is only supported where the cross axis is the block axis.
	if !constants.is_row {
		return
	}
	dir := constants.dir
	for line in lines {
		// With one or zero participating items baseline alignment is a no-op.
		mut count := 0
		for i in line.start .. line.end {
			if items[i].participates_in_baseline_alignment(dir) {
				count++
			}
		}
		if count <= 1 {
			continue
		}
		for i in line.start .. line.end {
			mut child := unsafe { &items[i] }
			if !child.participates_in_baseline_alignment(dir) {
				continue
			}
			out := t.compute_child_layout(child.node, LayoutInput{
				run_mode:                      .perform_layout
				sizing_mode:                   .content_size
				axis:                          .both
				known_dimensions:              Size{
					width:  if constants.is_row {
						child.target_size.width
					} else {
						child.hypothetical_inner_size.width
					}
					height: if constants.is_row {
						child.hypothetical_inner_size.height
					} else {
						child.target_size.height
					}
				}
				known_dimensions_are_definite: item_known_dimension_definiteness(constants, child)
				parent_size:                   constants.node_inner_size
				available_space:               AvailableSize{
					width:  if constants.is_row {
						definite(constants.container_size.width)
					} else {
						available_space.width.maybe_set(node_size.width)
					}
					height: if constants.is_row {
						available_space.height.maybe_set(node_size.height)
					} else {
						definite(constants.container_size.height)
					}
				}
			})
			height := out.size.height
			// Scroll containers clamp their baseline to their border box.
			baseline := if child.overflow.y.is_scroll_container() {
				f32_max(f32_min(or_f32(out.first_baseline, height), height), 0)
			} else {
				or_f32(out.first_baseline, height)
			}
			child.baseline = baseline + child.margin.top
		}
	}
}

fn calculate_cross_size(mut lines []FlexLine, items []FlexItem, node_size Size, constants &AlgoConstants) {
	dir := constants.dir
	// A single-line container with a definite cross size gives its line that size.
	if !constants.is_wrap && is_some(node_size.cross(dir)) {
		cross_axis_padding_border := constants.content_box_inset.cross_axis_sum(dir)
		v := maybe_max(maybe_sub(maybe_clamp(node_size.cross(dir), constants.min_size.cross(dir),
			constants.max_size.cross(dir)), cross_axis_padding_border), 0)
		lines[0].cross_size = or_f32(v, 0)
		return
	}
	// Otherwise the largest of the baseline-aligned extent and the outer hypothetical
	// cross sizes of the other items.
	for mut line in lines {
		mut max_baseline := f32(0)
		for i in line.start .. line.end {
			max_baseline = f32_max(max_baseline, items[i].baseline)
		}
		mut cross := f32(0)
		for i in line.start .. line.end {
			c := unsafe { &items[i] }
			v := if c.participates_in_baseline_alignment(dir) {
				max_baseline - c.baseline + c.hypothetical_outer_size.cross(dir)
			} else {
				c.hypothetical_outer_size.cross(dir)
			}
			cross = f32_max(cross, v)
		}
		line.cross_size = cross
	}
	// A single-line container clamps its line within its min and max cross sizes.
	if !constants.is_wrap {
		cross_axis_padding_border := constants.content_box_inset.cross_axis_sum(dir)
		lines[0].cross_size = maybe_clamp(lines[0].cross_size, maybe_sub(constants.min_size.cross(dir),
			cross_axis_padding_border), maybe_sub(constants.max_size.cross(dir), cross_axis_padding_border))
	}
}

fn handle_align_content_stretch(mut lines []FlexLine, node_size Size, constants &AlgoConstants) {
	if constants.align_content != content_stretch {
		return
	}
	dir := constants.dir
	cross_axis_padding_border := constants.content_box_inset.cross_axis_sum(dir)
	cross_min_size := constants.min_size.cross(dir)
	cross_max_size := constants.max_size.cross(dir)
	container_min_inner_cross := or_f32(maybe_max(maybe_sub(maybe_clamp(or_f32(node_size.cross(dir),
		cross_min_size), cross_min_size, cross_max_size), cross_axis_padding_border), 0), 0)
	total_cross_axis_gap := sum_axis_gaps(constants.gap.cross(dir), lines.len)
	mut lines_total_cross := total_cross_axis_gap
	for line in lines {
		lines_total_cross += line.cross_size
	}
	if lines_total_cross < container_min_inner_cross {
		addition := (container_min_inner_cross - lines_total_cross) / f32(lines.len)
		for mut line in lines {
			line.cross_size += addition
		}
	}
}

fn (t &LayoutTree) determine_used_cross_size(lines []FlexLine, mut items []FlexItem, constants &AlgoConstants) {
	dir := constants.dir
	for line in lines {
		line_cross_size := line.cross_size
		for i in line.start .. line.end {
			mut child := unsafe { &items[i] }
			cs := &t.nodes[child.node.index()].style
			// A `stretch` cross size stretches to the line like align-self: stretch.
			cross_is_stretch := child.size_style.cross(dir).is_stretch()
			v := if !child.margin_is_auto.cross_start(dir) && !child.margin_is_auto.cross_end(dir)
				&& (cross_is_stretch
					|| (child.align_self == align_stretch && cs.size.cross(dir).is_auto())) {
				// This use of max size ignores the aspect ratio (Chrome and Firefox agree).
				p := cs.padding.resolve_or_zero_size(constants.node_inner_size)
				b := cs.border.resolve_or_zero_size(constants.node_inner_size)
				adjust := box_sizing_adjustment(cs.box_sizing, (p + b).sum_axes())
				max_size_ignoring_aspect_ratio := cs.max_size.maybe_resolve(constants.node_inner_size).maybe_add(adjust)
				maybe_clamp(line_cross_size - child.margin.cross_axis_sum(dir), child.min_size.cross(dir),
					max_size_ignoring_aspect_ratio.cross(dir))
			} else {
				child.hypothetical_inner_size.cross(dir)
			}
			child.target_size.set_cross(dir, v)
			child.outer_target_size.set_cross(dir, v + child.margin.cross_axis_sum(dir))
		}
	}
}

fn distribute_remaining_free_space(lines []FlexLine, mut items []FlexItem, constants &AlgoConstants) {
	dir := constants.dir
	for line in lines {
		total_main_axis_gap := sum_axis_gaps(constants.gap.main(dir), line.len())
		mut used_space := total_main_axis_gap
		for i in line.start .. line.end {
			used_space += items[i].outer_target_size.main(dir)
		}
		mut free_space := constants.inner_container_size.main(dir) - used_space
		mut num_auto_margins := 0
		for i in line.start .. line.end {
			if items[i].margin_is_auto.main_start(dir) {
				num_auto_margins++
			}
			if items[i].margin_is_auto.main_end(dir) {
				num_auto_margins++
			}
		}
		if free_space > 0 && num_auto_margins > 0 {
			margin := free_space / f32(num_auto_margins)
			for i in line.start .. line.end {
				mut c := unsafe { &items[i] }
				if c.margin_is_auto.main_start(dir) {
					if constants.is_row {
						c.margin.left = margin
					} else {
						c.margin.top = margin
					}
				}
				if c.margin_is_auto.main_end(dir) {
					if constants.is_row {
						c.margin.right = margin
					} else {
						c.margin.bottom = margin
					}
				}
			}
			// The auto margins absorbed all of the free space.
			free_space = 0
		}

		num_items := line.len()
		layout_reverse := dir.is_reverse()
		gap := constants.gap.main(dir)
		raw := constants.justify_content or { content_flex_start }
		mode := apply_alignment_fallback(free_space, num_items, raw)
		for k in 0 .. num_items {
			idx := if layout_reverse { line.end - 1 - k } else { line.start + k }
			items[idx].offset_main = compute_alignment_offset(free_space, num_items, gap, mode,
				layout_reverse, k == 0)
		}
	}
}

fn resolve_cross_axis_auto_margins(lines []FlexLine, mut items []FlexItem, constants &AlgoConstants) {
	dir := constants.dir
	for line in lines {
		line_cross_size := line.cross_size
		mut max_baseline := f32(0)
		mut max_baseline_to_bottom_distance := f32(0)
		for i in line.start .. line.end {
			max_baseline = f32_max(max_baseline, items[i].baseline)
			if items[i].participates_in_baseline_alignment(dir) {
				max_baseline_to_bottom_distance = f32_max(max_baseline_to_bottom_distance,
					items[i].outer_target_size.cross(dir) - items[i].baseline)
			}
		}
		for i in line.start .. line.end {
			mut child := unsafe { &items[i] }
			free_space := line_cross_size - child.outer_target_size.cross(dir)
			start_auto := child.margin_is_auto.cross_start(dir)
			end_auto := child.margin_is_auto.cross_end(dir)
			if start_auto && end_auto {
				if constants.is_row {
					child.margin.top = free_space / 2
					child.margin.bottom = free_space / 2
				} else {
					child.margin.left = free_space / 2
					child.margin.right = free_space / 2
				}
			} else if start_auto {
				if constants.is_row {
					child.margin.top = free_space
				} else {
					child.margin.left = free_space
				}
			} else if end_auto {
				if constants.is_row {
					child.margin.bottom = free_space
				} else {
					child.margin.right = free_space
				}
			} else {
				// 14. Align all flex items along the cross-axis.
				child.offset_cross = align_flex_items_along_cross_axis(child, free_space,
					max_baseline, max_baseline_to_bottom_distance, constants)
			}
		}
	}
}

fn align_flex_items_along_cross_axis(child &FlexItem, free_space f32, max_baseline f32, max_baseline_to_bottom_distance f32, constants &AlgoConstants) f32 {
	cross_axis_should_reverse := constants.is_column && constants.layout_direction == .rtl
	// A `safe` keyword whose item overflows the line falls back to start.
	keyword := if child.align_self.is_safe() && free_space < 0 {
		AlignItemsKeyword.start
	} else {
		child.align_self.keyword
	}
	flip := constants.is_wrap_reverse != cross_axis_should_reverse
	return match keyword {
		.start {
			if cross_axis_should_reverse { free_space } else { f32(0) }
		}
		.flex_start, .stretch {
			if flip { free_space } else { f32(0) }
		}
		.end {
			if cross_axis_should_reverse { f32(0) } else { free_space }
		}
		.flex_end {
			if flip { f32(0) } else { free_space }
		}
		.center {
			free_space / 2
		}
		.baseline {
			if constants.is_row {
				if constants.is_wrap_reverse {
					// The baseline group aligns to the cross-start edge: the line's bottom.
					line_cross_size := free_space + child.outer_target_size.cross(constants.dir)
					line_cross_size - max_baseline_to_bottom_distance - child.baseline
				} else {
					max_baseline - child.baseline
				}
			} else {
				// Baseline alignment in columns is treated as flex-start.
				baseline_column_should_reverse := cross_axis_should_reverse && !constants.is_wrap
				if constants.is_wrap_reverse != baseline_column_should_reverse {
					free_space
				} else {
					f32(0)
				}
			}
		}
		// Resolved to start/end when the items were generated.
		.self_start, .self_end {
			f32(0)
		}
	}
}

fn determine_container_cross_size(lines []FlexLine, node_size Size, mut constants AlgoConstants) f32 {
	dir := constants.dir
	total_cross_axis_gap := sum_axis_gaps(constants.gap.cross(dir), lines.len)
	mut total_line_cross_size := f32(0)
	for line in lines {
		total_line_cross_size += line.cross_size
	}
	padding_border_sum := constants.content_box_inset.cross_axis_sum(dir)
	cross_scrollbar_gutter := constants.scrollbar_gutter.cross(dir)
	outer_container_size := f32_max(maybe_clamp(or_f32(node_size.cross(dir), total_line_cross_size +
		total_cross_axis_gap + padding_border_sum), constants.min_size.cross(dir), constants.max_size.cross(dir)),
		padding_border_sum - cross_scrollbar_gutter)
	inner_container_size := f32_max(outer_container_size - padding_border_sum, 0)
	constants.container_size.set_cross(dir, outer_container_size)
	constants.inner_container_size.set_cross(dir, inner_container_size)
	return total_line_cross_size
}

fn align_flex_lines_per_align_content(mut lines []FlexLine, constants &AlgoConstants, total_cross_size f32) {
	num_lines := lines.len
	gap := constants.gap.cross(constants.dir)
	total_cross_axis_gap := sum_axis_gaps(gap, num_lines)
	free_space := constants.inner_container_size.cross(constants.dir) - total_cross_size - total_cross_axis_gap
	mode := apply_alignment_fallback(free_space, num_lines, constants.align_content)
	for k in 0 .. num_lines {
		idx := if constants.is_wrap_reverse { num_lines - 1 - k } else { k }
		lines[idx].offset_cross = compute_alignment_offset(free_space, num_lines, gap, mode,
			constants.is_wrap_reverse, k == 0)
	}
}

fn (mut t LayoutTree) calculate_flex_item(mut item FlexItem, total_offset_main_in f32, total_offset_cross f32, line_offset_cross f32, mut total_overflow_rect Rect, border Rect, constants &AlgoConstants) f32 {
	mut total_offset_main := total_offset_main_in
	container_size := constants.container_size
	node_inner_size := constants.node_inner_size
	direction := constants.dir
	layout_direction := constants.layout_direction
	out := t.compute_child_layout(item.node, LayoutInput{
		run_mode:                      .perform_layout
		sizing_mode:                   .content_size
		axis:                          .both
		known_dimensions:              item.target_size
		known_dimensions_are_definite: item_known_dimension_definiteness(constants, item)
		parent_size:                   node_inner_size
		available_space:               AvailableSize{definite(container_size.width), definite(container_size.height)}
	})
	size := out.size

	is_rtl_row := direction.is_row() && layout_direction.is_rtl()
	is_rtl_column := direction.is_column() && layout_direction.is_rtl()
	main_relative_inset := if is_rtl_row {
		or_f32(or_f32(item.inset.main_end(direction), -item.inset.main_start(direction)), 0)
	} else {
		or_f32(or_f32(item.inset.main_start(direction), -item.inset.main_end(direction)), 0)
	}
	cross_relative_inset := if is_rtl_column {
		or_f32(or_f32(-item.inset.cross_end(direction), item.inset.cross_start(direction)), 0)
	} else {
		or_f32(or_f32(item.inset.cross_start(direction), -item.inset.cross_end(direction)), 0)
	}
	effective_line_offset_cross := if is_rtl_column { f32(0) } else { line_offset_cross }

	offset_main := if is_rtl_row {
		total_offset_main - item.offset_main - item.margin.main_end(direction) - main_relative_inset - size.width
	} else {
		total_offset_main + item.offset_main + item.margin.main_start(direction) + main_relative_inset
	}
	offset_cross := total_offset_cross + item.offset_cross + effective_line_offset_cross +
		item.margin.cross_start(direction) + cross_relative_inset

	if direction.is_row() {
		baseline_offset_cross := total_offset_cross + item.offset_cross +
			effective_line_offset_cross + item.margin.cross_start(direction)
		// Scroll containers clamp their baseline to their border box.
		mut inner_baseline := or_f32(out.first_baseline, size.height)
		if item.overflow.y.is_scroll_container() {
			inner_baseline = f32_max(f32_min(inner_baseline, size.height), 0)
		}
		item.baseline = baseline_offset_cross + inner_baseline
	} else {
		baseline_offset_main := total_offset_main + item.offset_main + item.margin.main_start(direction)
		item.baseline = baseline_offset_main + or_f32(out.first_baseline, size.height)
	}

	location := if direction.is_row() {
		Point{offset_main, offset_cross}
	} else {
		Point{offset_cross, offset_main}
	}
	scrollbar_size := Size{
		width:  if item.overflow.y == .scroll { item.scrollbar_width } else { f32(0) }
		height: if item.overflow.x == .scroll { item.scrollbar_width } else { f32(0) }
	}
	t.set_unrounded_layout(item.node, Layout{
		order:                    item.order
		size:                     size
		scrollable_overflow_rect: out.scrollable_overflow_rect
		scrollbar_size:           scrollbar_size
		location:                 location
		padding:                  item.padding
		border:                   item.border
		margin:                   item.margin
	})

	if is_rtl_row {
		total_offset_main -= item.offset_main + item.margin.main_axis_sum(direction) +
			size.main(direction)
	} else {
		total_offset_main += item.offset_main + item.margin.main_axis_sum(direction) +
			size.main(direction)
	}

	contribution_location := if layout_direction.is_rtl() {
		Point{container_size.width - (location.x + size.width) - border.right, location.y - border.top}
	} else {
		Point{location.x - border.left, location.y - border.top}
	}
	total_overflow_rect = total_overflow_rect.union(compute_scrollable_overflow_contribution(contribution_location,
		size, out.scrollable_overflow_rect, item.overflow, item.contain, constants.is_scroll_container))
	return total_offset_main
}

fn (mut t LayoutTree) calculate_layout_line(line FlexLine, mut items []FlexItem, total_offset_cross_in f32, mut overflow_rect Rect, border Rect, constants &AlgoConstants) f32 {
	mut total_offset_cross := total_offset_cross_in
	container_size := constants.container_size
	padding_border := constants.content_box_inset
	direction := constants.dir
	layout_direction := constants.layout_direction
	mut total_offset_main := if layout_direction.is_rtl() && direction.is_row() {
		container_size.width - padding_border.main_end(direction)
	} else {
		padding_border.main_start(direction)
	}
	line_offset_cross := line.offset_cross
	is_rtl_column := layout_direction.is_rtl() && direction.is_column()
	if is_rtl_column {
		total_offset_cross -= line_offset_cross + line.cross_size
	}
	n := line.len()
	for k in 0 .. n {
		idx := if direction.is_reverse() { line.end - 1 - k } else { line.start + k }
		total_offset_main = t.calculate_flex_item(mut items[idx], total_offset_main, total_offset_cross,
			line_offset_cross, mut overflow_rect, border, constants)
	}
	if !is_rtl_column {
		total_offset_cross += line_offset_cross + line.cross_size
	}
	return total_offset_cross
}

fn (mut t LayoutTree) final_layout_pass(lines []FlexLine, mut items []FlexItem, constants &AlgoConstants) Rect {
	mut total_offset_cross := if constants.is_column && constants.layout_direction.is_rtl() {
		constants.container_size.width - constants.content_box_inset.cross_end(constants.dir)
	} else {
		constants.content_box_inset.cross_start(constants.dir)
	}
	mut overflow_rect := rect_zero
	for k in 0 .. lines.len {
		idx := if constants.is_wrap_reverse { lines.len - 1 - k } else { k }
		total_offset_cross = t.calculate_layout_line(lines[idx], mut items, total_offset_cross, mut overflow_rect,
			constants.border, constants)
	}
	// A scroll container's own end padding is part of its scrollable overflow.
	if constants.is_scroll_container {
		overflow_rect.right += if constants.layout_direction.is_rtl() {
			constants.content_box_inset.left - constants.border.left - constants.scrollbar_gutter.x
		} else {
			constants.content_box_inset.right - constants.border.right - constants.scrollbar_gutter.x
		}
		overflow_rect.bottom += constants.content_box_inset.bottom - constants.border.bottom - constants.scrollbar_gutter.y
	}
	return overflow_rect
}

fn (mut t LayoutTree) perform_flex_absolute_layout(node NodeId, constants &AlgoConstants) Rect {
	dir := constants.dir
	container_width := constants.container_size.width
	container_height := constants.container_size.height
	inset_relative_size := constants.container_size - constants.border.sum_axes() - Size{constants.scrollbar_gutter.x, constants.scrollbar_gutter.y}
	mut overflow_rect := rect_zero

	child_count := t.nodes[node.index()].children.len
	for order in 0 .. child_count {
		child := t.nodes[node.index()].children[order]
		cs := &t.nodes[child.index()].style
		// Skip items that are display:none or are not position:absolute
		if cs.display == .none || cs.position != .absolute {
			continue
		}
		overflow := cs.overflow
		contain := cs.contain
		scrollbar_width := cs.scrollbar_width
		aspect_ratio := cs.aspect_ratio
		align_self_raw := cs.align_self or { constants.align_items }
		align_self := align_self_raw.resolve_self_relative(cs.direction, constants.layout_direction,
			constants.is_column)
		margin := cs.margin.maybe_resolve(inset_relative_size.width)
		padding := cs.padding.resolve_or_zero(inset_relative_size.width)
		border := cs.border.resolve_or_zero(inset_relative_size.width)
		padding_border_sum := (padding + border).sum_axes()
		adjust := box_sizing_adjustment(cs.box_sizing, padding_border_sum)

		// Insets are resolved against the container size minus border
		left := cs.inset.left.maybe_resolve(inset_relative_size.width)
		right := cs.inset.right.maybe_resolve(inset_relative_size.width)
		top := cs.inset.top.maybe_resolve(inset_relative_size.height)
		bottom := cs.inset.bottom.maybe_resolve(inset_relative_size.height)

		// Compute known dimensions from min/max/inherent size styles
		size_style := cs.size
		style_size := size_style.maybe_resolve(inset_relative_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
		min_size := cs.min_size.maybe_resolve(inset_relative_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust).or(padding_border_sum).maybe_max(padding_border_sum)
		max_size := cs.max_size.maybe_resolve(inset_relative_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
		mut known_dimensions := style_size.maybe_clamp(min_size, max_size)

		// Resolve sizing keywords; an explicitly sized axis wins over insets.
		if size_style.width.is_sizing_keyword() || size_style.height.is_sizing_keyword() {
			t.resolve_absolute_sizing_keywords(child, mut known_dimensions, size_style, inset_relative_size,
				Rect{left, right, top, bottom}, margin, .content_size)
			known_dimensions = known_dimensions.maybe_apply_aspect_ratio(aspect_ratio).maybe_clamp(min_size,
				max_size)
		}

		// Fill in width from left/right and reapply aspect ratio
		if is_none(known_dimensions.width) && is_some(left) && is_some(right) {
			new_width_raw := maybe_sub(maybe_sub(inset_relative_size.width, margin.left), margin.right) - left - right
			known_dimensions.width = f32_max(new_width_raw, 0)
			known_dimensions = known_dimensions.maybe_apply_aspect_ratio(aspect_ratio).maybe_clamp(min_size,
				max_size)
		}
		// Fill in height from top/bottom and reapply aspect ratio
		if is_none(known_dimensions.height) && is_some(top) && is_some(bottom) {
			new_height_raw := maybe_sub(maybe_sub(inset_relative_size.height, margin.top), margin.bottom) - top - bottom
			known_dimensions.height = f32_max(new_height_raw, 0)
			known_dimensions = known_dimensions.maybe_apply_aspect_ratio(aspect_ratio).maybe_clamp(min_size,
				max_size)
		}

		avail := AvailableSize{definite(maybe_clamp(container_width, min_size.width, max_size.width)), definite(maybe_clamp(container_height,
			min_size.height, max_size.height))}
		mut final_size := known_dimensions
		if !known_dimensions.both_axis_defined() {
			measured_size := t.measure_child_size_both(child, known_dimensions, constants.node_inner_size,
				avail, .content_size, line_false)
			final_size = known_dimensions.or(measured_size)
		}
		final_size = final_size.maybe_clamp(min_size, max_size)

		layout_output := t.perform_child_layout(child, final_size, constants.node_inner_size,
			avail, .content_size, line_false)

		non_auto_margin := margin.unwrap_or_zero()
		free_space := Size{
			width:  constants.container_size.width - final_size.width - non_auto_margin.horizontal_axis_sum()
			height: constants.container_size.height - final_size.height - non_auto_margin.vertical_axis_sum()
		}.f32_max(size_zero)

		// Auto margins only absorb free space when the box is inset-constrained in that
		// axis (CSS2 §10.3.7 / §10.6.4).
		count_w := int(is_none(margin.left)) + int(is_none(margin.right))
		count_h := int(is_none(margin.top)) + int(is_none(margin.bottom))
		auto_w := if count_w > 0 && is_some(left) && is_some(right) {
			free_space.width / f32(count_w)
		} else {
			f32(0)
		}
		auto_h := if count_h > 0 && is_some(top) && is_some(bottom) {
			free_space.height / f32(count_h)
		} else {
			f32(0)
		}
		resolved_margin := Rect{
			left:   or_f32(margin.left, auto_w)
			right:  or_f32(margin.right, auto_w)
			top:    or_f32(margin.top, auto_h)
			bottom: or_f32(margin.bottom, auto_h)
		}

		// Determine flex-relative insets
		start_main := if constants.is_row { left } else { top }
		end_main := if constants.is_row { right } else { bottom }
		start_cross := if constants.is_row { top } else { left }
		end_cross := if constants.is_row { bottom } else { right }
		main_is_rtl := constants.is_row && constants.layout_direction.is_rtl()
		cross_is_rtl := !constants.is_row && constants.layout_direction.is_rtl()
		main_axis_flex_start_reversed := dir.is_reverse() != main_is_rtl
		cross_axis_flex_start_reversed := constants.is_wrap_reverse != cross_is_rtl
		main_start_scrollbar_offset := if main_is_rtl {
			constants.scrollbar_gutter.main(dir)
		} else {
			f32(0)
		}
		cross_start_scrollbar_offset := if cross_is_rtl {
			constants.scrollbar_gutter.cross(dir)
		} else {
			f32(0)
		}
		main_end_scrollbar_offset := if main_is_rtl {
			f32(0)
		} else {
			constants.scrollbar_gutter.main(dir)
		}
		cross_end_scrollbar_offset := if cross_is_rtl {
			f32(0)
		} else {
			constants.scrollbar_gutter.cross(dir)
		}

		cmain := constants.container_size.main(dir)
		ccross := constants.container_size.cross(dir)
		inset_start := constants.content_box_inset.main_start(dir) + resolved_margin.main_start(dir)
		inset_end := cmain - constants.content_box_inset.main_end(dir) - final_size.main(dir) - resolved_margin.main_end(dir)

		// Apply main-axis alignment
		offset_main := if is_some(start_main) || is_some(end_main) {
			if main_is_rtl && is_some(end_main) {
				cmain - constants.border.main_end(dir) - main_end_scrollbar_offset - final_size.main(dir) - or_f32(end_main,
					0) - resolved_margin.main_end(dir)
			} else if is_some(start_main) {
				start_main + constants.border.main_start(dir) + main_start_scrollbar_offset +
					resolved_margin.main_start(dir)
			} else {
				cmain - constants.border.main_end(dir) - main_end_scrollbar_offset - final_size.main(dir) - or_f32(end_main,
					0) - resolved_margin.main_end(dir)
			}
		} else {
			// Stretch is invalid for justify-content and behaves as flex-start. `safe` is
			// not applied here (Chrome does not either). start/end flip for RTL but not for
			// reversed directions; flex-start/flex-end are flex-relative.
			jc := (constants.justify_content or { content_flex_start }).keyword
			start_position := match jc {
				.start { !main_is_rtl }
				.end { main_is_rtl }
				else { true }
			}
			match jc {
				.start, .end {
					if start_position { inset_start } else { inset_end }
				}
				.space_between, .stretch, .flex_start {
					if main_axis_flex_start_reversed { inset_end } else { inset_start }
				}
				.flex_end {
					if main_axis_flex_start_reversed { inset_start } else { inset_end }
				}
				.space_evenly, .space_around, .center {
					(cmain + constants.content_box_inset.main_start(dir) - constants.content_box_inset.main_end(dir) - final_size.main(dir) +
						resolved_margin.main_start(dir) - resolved_margin.main_end(dir)) / 2
				}
			}
		}

		// Apply cross-axis alignment
		cross_inset_start := constants.content_box_inset.cross_start(dir) + resolved_margin.cross_start(dir)
		cross_inset_end := ccross - constants.content_box_inset.cross_end(dir) - final_size.cross(dir) - resolved_margin.cross_end(dir)
		offset_cross := if is_some(start_cross) || is_some(end_cross) {
			if cross_is_rtl && is_some(end_cross) {
				ccross - constants.border.cross_end(dir) - cross_end_scrollbar_offset - final_size.cross(dir) - or_f32(end_cross,
					0) - resolved_margin.cross_end(dir)
			} else if is_some(start_cross) {
				start_cross + constants.border.cross_start(dir) + cross_start_scrollbar_offset +
					resolved_margin.cross_start(dir)
			} else {
				ccross - constants.border.cross_end(dir) - cross_end_scrollbar_offset - final_size.cross(dir) - or_f32(end_cross,
					0) - resolved_margin.cross_end(dir)
			}
		} else {
			cross_overflows := final_size.cross(dir) + resolved_margin.cross_axis_sum(dir) > ccross - constants.content_box_inset.cross_axis_sum(dir)
			cross_keyword := resolve_self_alignment_safety(align_self, cross_overflows)
			// start/end/baseline flip for RTL but not for wrap-reverse; flex-start,
			// flex-end and the stretch fallback are flex-relative.
			start_position := match cross_keyword {
				.start, .baseline { !cross_is_rtl }
				.end { cross_is_rtl }
				else { true }
			}
			match cross_keyword {
				// Stretch does not apply to absolutely positioned items.
				.start, .end, .baseline {
					if start_position { cross_inset_start } else { cross_inset_end }
				}
				.stretch, .flex_start {
					if cross_axis_flex_start_reversed { cross_inset_end } else { cross_inset_start }
				}
				.flex_end {
					if cross_axis_flex_start_reversed { cross_inset_start } else { cross_inset_end }
				}
				.center {
					(ccross + constants.content_box_inset.cross_start(dir) - constants.content_box_inset.cross_end(dir) - final_size.cross(dir) +
						resolved_margin.cross_start(dir) - resolved_margin.cross_end(dir)) / 2
				}
				// Resolved to start/end above.
				.self_start, .self_end {
					cross_inset_start
				}
			}
		}

		location := if constants.is_row {
			Point{offset_main, offset_cross}
		} else {
			Point{offset_cross, offset_main}
		}
		scrollbar_size := Size{
			width:  if overflow.y == .scroll { scrollbar_width } else { f32(0) }
			height: if overflow.x == .scroll { scrollbar_width } else { f32(0) }
		}
		t.set_unrounded_layout(child, Layout{
			order:                    u32(order)
			size:                     final_size
			scrollable_overflow_rect: layout_output.scrollable_overflow_rect
			scrollbar_size:           scrollbar_size
			location:                 location
			padding:                  padding
			border:                   border
			margin:                   resolved_margin
		})

		// Location is measured from the scroll origin (the right side in RTL)
		area_x := constants.border.left + if constants.layout_direction.is_rtl() {
			constants.scrollbar_gutter.x
		} else {
			f32(0)
		}
		rel := Point{location.x - area_x, location.y - constants.border.top}
		contribution_location := if constants.layout_direction.is_rtl() {
			Point{inset_relative_size.width - rel.x - final_size.width, rel.y}
		} else {
			rel
		}
		overflow_rect = overflow_rect.union(compute_scrollable_overflow_contribution(contribution_location,
			final_size, layout_output.scrollable_overflow_rect, overflow, contain, constants.is_scroll_container))
	}
	return overflow_rect
}

@[inline]
fn sum_axis_gaps(gap f32, num_items int) f32 {
	// Gaps only exist between items.
	return if num_items <= 1 { f32(0) } else { gap * f32(num_items - 1) }
}
