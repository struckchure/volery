module layout

// Block layout with margin collapsing, ported from Taffy 0.14 `compute/block.rs`
// (https://github.com/DioxusLabs/taffy, MIT). Float layout (Taffy's `float_layout`
// feature, which Bevy does not enable) is left out, so Taffy's `BlockContext`
// reduces to whether the node is the root of its block formatting context.

struct BlockItem {
mut:
	node_id                  NodeId
	order                    u32
	is_replaced              bool
	is_in_same_bfc           bool
	size_style               DimensionSize
	size                     Size
	min_size                 Size
	max_size                 Size
	overflow                 OverflowPoint
	contain                  Contain
	scrollbar_width          f32
	position                 Position
	inset                    DimensionRect
	margin                   DimensionRect
	padding                  Rect
	border                   Rect
	padding_border_sum       Size
	computed_size            Size
	static_position          Point
	can_be_collapsed_through bool
	has_final_layout         bool
	final_layout             Layout
}

// compute_block_layout is Taffy's `compute_block_layout`. `in_parent_bfc` is set
// when a parent block passed its block context (the child is in the same BFC).
fn (mut t LayoutTree) compute_block_layout(node NodeId, inputs LayoutInput, in_parent_bfc bool) LayoutOutput {
	known_dimensions := inputs.known_dimensions
	parent_size := inputs.parent_size
	style := &t.nodes[node.index()].style

	is_scroll_container := style.overflow.is_scroll_container()
	contain := style.contain
	// A non-normal align-content, layout/paint containment or being a scroll container
	// establishes an independent formatting context.
	establishes_new_bfc := is_scroll_container || style.align_content != none
		|| contain.establishes_independent_formatting_context()
	aspect_ratio := style.aspect_ratio
	padding := style.padding.resolve_or_zero(parent_size.width)
	border := style.border.resolve_or_zero(parent_size.width)
	padding_border_size := (padding + border).sum_axes()
	adjust := box_sizing_adjustment(style.box_sizing, padding_border_size)
	min_size := style.min_size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
	max_size := style.max_size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
	clamped_style_size := if inputs.sizing_mode == .inherent_size {
		style.size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust).maybe_clamp(min_size,
			max_size)
	} else {
		size_none
	}
	styled_based_known_dimensions := known_dimensions.or(min_max_definite(min_size, max_size)).or(clamped_style_size).maybe_max(padding_border_size)

	// Short-circuit when the size is all that is needed and it is already known.
	if inputs.run_mode == .compute_size {
		if styled_based_known_dimensions.both_axis_defined() {
			return layout_output_from_outer_size(styled_based_known_dimensions)
		}
		if inputs.axis == .horizontal && is_some(styled_based_known_dimensions.width) {
			return layout_output_from_outer_size(Size{styled_based_known_dimensions.width, 0})
		}
	}

	mut inner_inputs := inputs
	inner_inputs.known_dimensions = styled_based_known_dimensions
	// An inherited block context is used unless this node establishes a new BFC.
	is_bfc_root := !(in_parent_bfc && !establishes_new_bfc)
	mut output := t.compute_block_inner(node, inner_inputs, is_bfc_root)

	// Layout containment suppresses the box's baseline.
	if contain.suppresses_baseline() {
		output.first_baseline = none_f32
	}
	return output
}

fn (mut t LayoutTree) compute_block_inner(node NodeId, inputs LayoutInput, is_bfc_root bool) LayoutOutput {
	parent_size := inputs.parent_size
	available_space := inputs.available_space
	run_mode := inputs.run_mode
	vertical_margins_are_collapsible := inputs.vertical_margins_are_collapsible

	style := &t.nodes[node.index()].style
	raw_padding := style.padding
	raw_border := style.border
	raw_margin := style.margin
	aspect_ratio := style.aspect_ratio
	padding := raw_padding.resolve_or_zero(parent_size.width)
	border := raw_border.resolve_or_zero(parent_size.width)
	direction := style.direction

	// Scrollbar gutters are reserved when overflow is `scroll` (axes transposed).
	offsets := style.overflow.scrollbar_gutter(style.scrollbar_width)
	scrollbar_gutter := if direction == .ltr {
		Rect{
			top:    0
			left:   0
			right:  offsets.x
			bottom: offsets.y
		}
	} else {
		Rect{
			top:    0
			left:   offsets.x
			right:  0
			bottom: offsets.y
		}
	}
	padding_border := padding + border
	padding_border_size := padding_border.sum_axes()
	content_box_inset := padding_border + scrollbar_gutter

	adjust := box_sizing_adjustment(style.box_sizing, padding_border_size)
	size := style.size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
	min_size := style.min_size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
	max_size := style.max_size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)

	// css-sizing-4: a definite size in one axis transfers through aspect-ratio to the
	// other. Only a newly filled axis is adopted (and clamped).
	derived := inputs.known_dimensions.maybe_apply_aspect_ratio(aspect_ratio).maybe_clamp(min_size,
		max_size)
	known_dimensions := Size{or_f32(inputs.known_dimensions.width, derived.width), or_f32(inputs.known_dimensions.height,
		derived.height)}
	percentage_basis_dimensions := Size{
		width:  known_dimensions.width
		height: if inputs.known_dimensions_are_definite.height {
			known_dimensions.height
		} else {
			none_f32
		}
	}
	container_content_box_size := percentage_basis_dimensions.maybe_sub(content_box_inset.sum_axes())

	is_scroll_container := style.overflow.is_scroll_container()
	establishes_new_bfc := is_scroll_container || style.align_content != none
		|| style.contain.establishes_independent_formatting_context()

	// Determine margin collapsing behaviour
	own_margins_collapse_with_children := LineBool{
		start: vertical_margins_are_collapsible.start && !establishes_new_bfc
			&& style.position == .relative && padding.top == 0 && border.top == 0
		end:   vertical_margins_are_collapsible.end && !establishes_new_bfc
			&& style.position == .relative && padding.bottom == 0 && border.bottom == 0
			&& is_none(size.height)
	}
	has_styles_preventing_being_collapsed_through := !style.is_block() || is_bfc_root
		|| establishes_new_bfc || style.position == .absolute || padding.top > 0
		|| padding.bottom > 0 || border.top > 0 || border.bottom > 0
		|| (is_some(size.height) && size.height > 0)
		|| (is_some(min_size.height) && min_size.height > 0)

	text_align := style.text_align
	align_content := style.align_content

	// 1. Generate items
	mut items := t.generate_block_item_list(node, container_content_box_size)

	// 2. Compute container width
	container_outer_width := if is_some(known_dimensions.width) {
		known_dimensions.width
	} else {
		available_width := available_space.width.maybe_sub(content_box_inset.horizontal_axis_sum())
		intrinsic_width := t.determine_content_based_container_width(items, available_width) +
			content_box_inset.horizontal_axis_sum()
		maybe_max(maybe_clamp(intrinsic_width, min_size.width, max_size.width), padding_border_size.width)
	}

	// Short-circuit if computing size and both dimensions known
	if run_mode == .compute_size && is_some(known_dimensions.height) {
		return layout_output_from_outer_size(Size{container_outer_width, known_dimensions.height})
	}
	// Also short-circuit if only the width has been requested.
	if run_mode == .compute_size && inputs.axis == .horizontal {
		return layout_output_from_outer_size(Size{container_outer_width, 0})
	}

	container_percentage_resolution_height := or_f32(percentage_basis_dimensions.height,
		maybe_max(size.height, min_size.height))

	// 3. Perform final item layout and return content height. Percentage padding and
	// borders resolve against the containing block's width.
	percentage_resolution_width := or_f32(parent_size.width, container_outer_width)
	resolved_padding := raw_padding.resolve_or_zero(percentage_resolution_width)
	resolved_border := raw_border.resolve_or_zero(percentage_resolution_width)
	resolved_content_box_inset := resolved_padding + resolved_border + scrollbar_gutter
	fl := t.perform_final_layout_on_in_flow_children(run_mode, mut items, container_outer_width,
		container_percentage_resolution_height, resolved_content_box_inset,
		resolved_border, text_align, direction, own_margins_collapse_with_children, is_scroll_container)
	mut inflow_overflow_rect := fl.overflow_rect
	intrinsic_outer_height := fl.content_height
	mut first_baseline := fl.first_baseline

	container_outer_height := maybe_max(if is_some(known_dimensions.height) {
		known_dimensions.height
	} else {
		maybe_clamp(intrinsic_outer_height, min_size.height, max_size.height)
	}, padding_border_size.height)
	final_outer_size := Size{container_outer_width, container_outer_height}

	// CSS2 §8.3.1: when min-height determines the used height the last child's bottom
	// margin no longer adjoins the box's bottom edge.
	height_constrained_by_min_height := is_some(min_size.height) && min_size.height > 0
		&& min_size.height >= container_outer_height
	own_bottom_margin_collapses_with_children := own_margins_collapse_with_children.end
		&& !height_constrained_by_min_height

	// Apply align-content to the in-flow children as a single alignment subject.
	if ac := align_content {
		container_inner_height := container_outer_height - resolved_content_box_inset.vertical_axis_sum()
		inflow_content_height := intrinsic_outer_height - resolved_content_box_inset.vertical_axis_sum()
		free_space := container_inner_height - inflow_content_height
		mut any_in_flow := false
		for item in items {
			if item.has_final_layout {
				any_in_flow = true
				break
			}
		}
		if any_in_flow {
			keyword := apply_alignment_fallback(free_space, 1, ac)
			group_offset := compute_alignment_offset(free_space, 1, 0, keyword, false, true)
			first_baseline = first_baseline + group_offset
			for mut item in items {
				if item.has_final_layout {
					item.final_layout.location.y += group_offset
				}
			}
			inflow_overflow_rect = rect_zero
			for item in items {
				if item.has_final_layout {
					l := item.final_layout
					contribution_location := if direction.is_rtl() {
						Point{container_outer_width - (l.location.x + l.size.width) - resolved_border.right, l.location.y - resolved_border.top}
					} else {
						Point{l.location.x - resolved_border.left, l.location.y - resolved_border.top}
					}
					inflow_overflow_rect = inflow_overflow_rect.union(compute_scrollable_overflow_contribution(contribution_location,
						l.size, l.scrollable_overflow_rect, item.overflow, item.contain,
						is_scroll_container))
				}
			}
		}
	}

	// Determine whether this node can be collapsed through
	mut all_in_flow_children_can_be_collapsed_through := true
	for item in items {
		if !(item.position == .absolute || item.can_be_collapsed_through) {
			all_in_flow_children_can_be_collapsed_through = false
			break
		}
	}
	can_be_collapsed_through := !has_styles_preventing_being_collapsed_through
		&& all_in_flow_children_can_be_collapsed_through

	mut output := LayoutOutput{
		size:                         final_outer_size
		first_baseline:               first_baseline
		top_margin:                   if own_margins_collapse_with_children.start {
			fl.first_child_top_margin_set
		} else {
			margin_set_from(raw_margin.top.resolve_or_zero(parent_size.width))
		}
		bottom_margin:                if own_bottom_margin_collapses_with_children {
			fl.last_child_bottom_margin_set
		} else {
			margin_set_from(raw_margin.bottom.resolve_or_zero(parent_size.width))
		}
		margins_can_collapse_through: can_be_collapsed_through
	}

	// Parents rely on the margin-collapsing outputs to size themselves.
	if run_mode == .compute_size {
		return output
	}

	// Commit deferred child layouts.
	for item in items {
		if item.has_final_layout {
			t.set_unrounded_layout(item.node_id, item.final_layout)
		}
	}

	// 4. Layout absolutely positioned children
	absolute_position_inset := resolved_border + scrollbar_gutter
	absolute_position_area := final_outer_size - absolute_position_inset.sum_axes()
	absolute_position_offset := Point{absolute_position_inset.left, absolute_position_inset.top}
	absolute_overflow_rect := t.perform_block_absolute_layout(items, absolute_position_area,
		absolute_position_offset, direction, is_scroll_container)

	// A scroll container's own end padding is part of its scrollable overflow.
	if is_scroll_container {
		inflow_overflow_rect.right += if direction.is_rtl() {
			resolved_padding.left
		} else {
			resolved_padding.right
		}
		inflow_overflow_rect.bottom += resolved_padding.bottom
	}
	output.scrollable_overflow_rect = inflow_overflow_rect.union(absolute_overflow_rect)

	// 5. Perform hidden layout on hidden children
	len := t.nodes[node.index()].children.len
	for order in 0 .. len {
		child := t.nodes[node.index()].children[order]
		if t.nodes[child.index()].style.display == .none {
			t.set_unrounded_layout(child, layout_with_order(u32(order)))
			t.perform_child_layout(child, size_none, size_none, available_max_content,
				.inherent_size, line_false)
		}
	}
	return output
}

fn (t &LayoutTree) generate_block_item_list(node NodeId, node_inner_size Size) []BlockItem {
	children := t.nodes[node.index()].children
	mut items := []BlockItem{cap: children.len}
	mut order := u32(0)
	for child in children {
		cs := &t.nodes[child.index()].style
		if cs.display == .none {
			continue
		}
		aspect_ratio := cs.aspect_ratio
		padding := cs.padding.resolve_or_zero_size(node_inner_size)
		border := cs.border.resolve_or_zero_size(node_inner_size)
		pb_sum := (padding + border).sum_axes()
		adjust := box_sizing_adjustment(cs.box_sizing, pb_sum)
		is_in_same_bfc := cs.is_block() && cs.position != .absolute
			&& !cs.overflow.is_scroll_container()
			&& !cs.contain.establishes_independent_formatting_context()
		items << BlockItem{
			node_id:            child
			order:              order
			is_replaced:        cs.item_is_replaced
			is_in_same_bfc:     is_in_same_bfc
			size_style:         cs.size
			size:               cs.size.maybe_resolve(node_inner_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
			min_size:           cs.min_size.maybe_resolve(node_inner_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
			max_size:           cs.max_size.maybe_resolve(node_inner_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
			overflow:           cs.overflow
			contain:            cs.contain
			scrollbar_width:    cs.scrollbar_width
			position:           cs.position
			inset:              cs.inset
			margin:             cs.margin
			padding:            padding
			border:             border
			padding_border_sum: pb_sum
		}
		order++
	}
	return items
}

@[inline]
fn resolve_stretch_height(height_style Dimension, container_inner_height f32, item_y_margin_sum f32) f32 {
	r := resolve_sizing_keyword(height_style, maybe_sub(container_inner_height, item_y_margin_sum),
		container_inner_height)
	return if r.kind == .exact { r.exact } else { none_f32 }
}

fn (mut t LayoutTree) determine_content_based_container_width(items []BlockItem, available_width AvailableSpace) f32 {
	available_space := AvailableSize{available_width, min_content}
	mut max_child_width := f32(0)
	for item in items {
		if item.position == .absolute {
			continue
		}
		known_dimensions := item.size.maybe_clamp(item.min_size, item.max_size)
		item_x_margin_sum := item.margin.resolve_or_zero(available_space.width.into_option()).horizontal_axis_sum()
		mut width := known_dimensions.width
		if is_none(width) {
			r := resolve_sizing_keyword(item.size_style.width, none_f32, none_f32)
			item_available_width := match r.kind {
				.measure { r.available }
				.exact { definite(r.exact) }
				.unresolved { available_space.width.maybe_sub(item_x_margin_sum) }
			}
			width = t.measure_child_size(item.node_id, known_dimensions, size_none, AvailableSize{item_available_width, available_space.height},
				.inherent_size, .horizontal, line_true)
		}
		w := f32_max(width, item.padding_border_sum.width) + item_x_margin_sum
		max_child_width = f32_max(max_child_width, w)
	}
	return max_child_width
}

struct InFlowResult {
	overflow_rect                Rect
	content_height               f32
	first_child_top_margin_set   CollapsibleMarginSet
	last_child_bottom_margin_set CollapsibleMarginSet
	first_baseline               f32
}

fn (mut t LayoutTree) perform_final_layout_on_in_flow_children(run_mode RunMode, mut items []BlockItem, container_outer_width f32, container_percentage_resolution_height_in f32, resolved_content_box_inset Rect, resolved_border Rect, text_align TextAlign, direction Direction, own_margins_collapse_with_children LineBool, is_scroll_container bool) InFlowResult {
	container_inner_width := container_outer_width - resolved_content_box_inset.horizontal_axis_sum()
	container_percentage_resolution_height := maybe_sub(container_percentage_resolution_height_in,
		resolved_content_box_inset.vertical_axis_sum())
	parent_size := Size{container_inner_width, container_percentage_resolution_height}
	// Vertical available space in block flow is indefinite (max-content), not a
	// min-content constraint.
	available_space := AvailableSize{definite(container_inner_width), max_content}

	mut inflow_overflow_rect := rect_zero
	mut committed_y_offset := resolved_content_box_inset.top
	mut y_offset_for_absolute := resolved_content_box_inset.top
	mut first_child_top_margin_set := margin_set_zero
	mut active_collapsible_margin_set := margin_set_zero
	mut is_collapsing_with_first_margin_set := true
	mut first_baseline := none_f32

	for mut item in items {
		if item.position == .absolute {
			x := if direction == .ltr {
				resolved_content_box_inset.left
			} else {
				container_outer_width - resolved_content_box_inset.right
			}
			item.static_position = Point{x, y_offset_for_absolute}
			continue
		}
		item_margin := item.margin.maybe_resolve(container_inner_width)
		item_non_auto_margin := item_margin.unwrap_or_zero()
		item_non_auto_x_margin_sum := item_non_auto_margin.horizontal_axis_sum()
		scrollbar_size := Size{
			width:  if item.overflow.y == .scroll { item.scrollbar_width } else { f32(0) }
			height: if item.overflow.x == .scroll { item.scrollbar_width } else { f32(0) }
		}

		mut y_margin_offset := f32(0)
		stretch_width := container_inner_width - item_non_auto_x_margin_sum
		mut float_avoiding_position := Point{0, 0}
		mut float_avoiding_width := f32(0)
		if !item.is_in_same_bfc {
			// Set y_margin_offset (different bfc child)
			if !is_collapsing_with_first_margin_set || !own_margins_collapse_with_children.start {
				y_margin_offset = active_collapsible_margin_set.collapse_with_margin(item_non_auto_margin.top).resolve()
			}
			min_y := committed_y_offset + y_margin_offset
			float_avoiding_position = Point{resolved_content_box_inset.left, min_y}
			float_avoiding_width = container_inner_width
		}

		// Replaced elements are not stretch-sized: they resolve their own size.
		known_dimensions := if item.is_replaced {
			size_none
		} else {
			// Sizing keyword widths resolve directly or by measuring under a constraint.
			r := resolve_sizing_keyword(item.size_style.width, stretch_width, container_inner_width)
			keyword_width := match r.kind {
				.exact {
					r.exact
				}
				.measure {
					t.measure_child_size(item.node_id, size_none, parent_size, AvailableSize{r.available, max_content},
						.inherent_size, .horizontal, line_true)
				}
				.unresolved {
					none_f32
				}
			}
			keyword_height := resolve_stretch_height(item.size_style.height, container_percentage_resolution_height,
				item_non_auto_margin.vertical_axis_sum())
			w := maybe_clamp(or_f32(or_f32(item.size.width, keyword_width), stretch_width),
				item.min_size.width, item.max_size.width)
			h := or_f32(item.size.height, keyword_height)
			Size{w, h}.maybe_clamp(item.min_size, item.max_size)
		}

		inputs := LayoutInput{
			run_mode:                         run_mode
			sizing_mode:                      .inherent_size
			axis:                             .both
			known_dimensions:                 known_dimensions
			parent_size:                      parent_size
			available_space:                  AvailableSize{definite(stretch_width), available_space.height}
			vertical_margins_are_collapsible: if item.is_in_same_bfc {
				line_true
			} else {
				line_false
			}
		}
		item_layout := if item.is_in_same_bfc {
			t.compute_node_layout(item.node_id, inputs, true)
		} else {
			t.compute_child_layout(item.node_id, inputs)
		}
		final_size := item_layout.size

		top_margin_set := item_layout.top_margin.collapse_with_margin(or_f32(item_margin.top,
			0))
		bottom_margin_set := item_layout.bottom_margin.collapse_with_margin(or_f32(item_margin.bottom,
			0))

		// Expand auto margins to fill available space (vertical auto margins resolve to 0).
		free_x_space := f32_max(0, stretch_width - final_size.width)
		auto_margin_count := int(is_none(item_margin.left)) + int(is_none(item_margin.right))
		x_axis_auto_margin_size := if auto_margin_count > 0 {
			free_x_space / f32(auto_margin_count)
		} else {
			f32(0)
		}
		resolved_margin := Rect{
			left:   or_f32(item_margin.left, x_axis_auto_margin_size)
			right:  or_f32(item_margin.right, x_axis_auto_margin_size)
			top:    top_margin_set.resolve()
			bottom: bottom_margin_set.resolve()
		}

		// Resolve item inset
		inset := item.inset.maybe_resolve_size(Size{container_inner_width, container_percentage_resolution_height})
		inset_offset := Point{
			x: if direction.is_rtl() {
				or_f32(or_f32(-inset.right, inset.left), 0)
			} else {
				or_f32(or_f32(inset.left, -inset.right), 0)
			}
			y: or_f32(or_f32(inset.top, -inset.bottom), 0)
		}

		// Set y_margin_offset (same bfc child)
		if item.is_in_same_bfc
			&& (!is_collapsing_with_first_margin_set || !own_margins_collapse_with_children.start) {
			y_margin_offset = active_collapsible_margin_set.collapse_with_set(top_margin_set).resolve()
		}

		item.computed_size = item_layout.size
		item.can_be_collapsed_through = item_layout.margins_can_collapse_through
		item.static_position = if item.is_in_same_bfc {
			Point{
				x: if direction == .ltr {
					resolved_content_box_inset.left
				} else {
					container_outer_width - resolved_content_box_inset.right - final_size.width
				}
				y: f32_max(committed_y_offset + active_collapsible_margin_set.resolve(), neg_inf_f32)
			}
		} else {
			Point{
				x: if direction == .ltr {
					float_avoiding_position.x
				} else {
					float_avoiding_position.x + float_avoiding_width - final_size.width
				}
				y: float_avoiding_position.y
			}
		}
		mut location := if item.is_in_same_bfc {
			Point{
				x: if direction == .ltr {
					resolved_content_box_inset.left + inset_offset.x + resolved_margin.left
				} else {
					container_outer_width - resolved_content_box_inset.right - final_size.width - resolved_margin.right +
						inset_offset.x
				}
				y: committed_y_offset + y_margin_offset + inset_offset.y
			}
		} else {
			Point{
				x: if direction == .ltr {
					float_avoiding_position.x + resolved_margin.left + inset_offset.x
				} else {
					float_avoiding_position.x + float_avoiding_width - final_size.width - resolved_margin.right +
						inset_offset.x
				}
				y: float_avoiding_position.y + inset_offset.y
			}
		}

		// Apply alignment
		item_outer_width := item_layout.size.width + resolved_margin.horizontal_axis_sum()
		if item_outer_width < container_inner_width {
			free_x := container_inner_width - item_outer_width
			match text_align {
				.auto {}
				.legacy_left {
					if direction == .rtl {
						location.x -= free_x
					}
				}
				.legacy_right {
					if direction == .ltr {
						location.x += free_x
					}
				}
				.legacy_center {
					if direction == .ltr {
						location.x += free_x / 2
					} else {
						location.x -= free_x / 2
					}
				}
			}
		}

		// A block container's first baseline is that of its first in-flow child with one.
		// Scroll containers clamp it to their border box (synthesizing from the bottom edge).
		if is_none(first_baseline) {
			child_baseline := if item.overflow.y.is_scroll_container() {
				f32_max(f32_min(or_f32(item_layout.first_baseline, item_layout.size.height),
					item_layout.size.height), 0)
			} else {
				item_layout.first_baseline
			}
			first_baseline = location.y + child_baseline
		}

		// Deferred so align-content can shift location.y before the commit.
		item.has_final_layout = true
		item.final_layout = Layout{
			order:                    item.order
			size:                     item_layout.size
			scrollable_overflow_rect: item_layout.scrollable_overflow_rect
			scrollbar_size:           scrollbar_size
			location:                 location
			padding:                  item.padding
			border:                   item.border
			margin:                   resolved_margin
		}

		contribution_location := if direction.is_rtl() {
			Point{container_outer_width - (location.x + final_size.width) - resolved_border.right, location.y - resolved_border.top}
		} else {
			Point{location.x - resolved_border.left, location.y - resolved_border.top}
		}
		inflow_overflow_rect = inflow_overflow_rect.union(compute_scrollable_overflow_contribution(contribution_location,
			final_size, item_layout.scrollable_overflow_rect, item.overflow, item.contain,
			is_scroll_container))

		// Update first_child_top_margin_set
		if is_collapsing_with_first_margin_set {
			if item.can_be_collapsed_through {
				first_child_top_margin_set = first_child_top_margin_set.collapse_with_set(top_margin_set).collapse_with_set(bottom_margin_set)
			} else {
				first_child_top_margin_set = first_child_top_margin_set.collapse_with_set(top_margin_set)
				is_collapsing_with_first_margin_set = false
			}
		}

		// Update active_collapsible_margin_set
		if item.can_be_collapsed_through {
			active_collapsible_margin_set = active_collapsible_margin_set.collapse_with_set(top_margin_set).collapse_with_set(bottom_margin_set)
			y_offset_for_absolute = committed_y_offset + item_layout.size.height + y_margin_offset
		} else {
			committed_y_offset = location.y - inset_offset.y + item_layout.size.height
			active_collapsible_margin_set = bottom_margin_set
			y_offset_for_absolute = committed_y_offset + active_collapsible_margin_set.resolve()
		}
	}

	last_child_bottom_margin_set := active_collapsible_margin_set
	bottom_y_margin_offset := if own_margins_collapse_with_children.end {
		f32(0)
	} else {
		last_child_bottom_margin_set.resolve()
	}
	committed_y_offset += resolved_content_box_inset.bottom + bottom_y_margin_offset
	return InFlowResult{
		overflow_rect:                inflow_overflow_rect
		content_height:               f32_max(0, committed_y_offset)
		first_child_top_margin_set:   first_child_top_margin_set
		last_child_bottom_margin_set: last_child_bottom_margin_set
		first_baseline:               first_baseline
	}
}

fn (mut t LayoutTree) perform_block_absolute_layout(items []BlockItem, area_size Size, area_offset Point, direction Direction, is_scroll_container bool) Rect {
	area_width := area_size.width
	area_height := area_size.height
	mut absolute_overflow_rect := rect_zero

	for item in items {
		if item.position != .absolute {
			continue
		}
		cs := &t.nodes[item.node_id.index()].style
		if cs.display == .none || cs.position != .absolute {
			continue
		}
		aspect_ratio := cs.aspect_ratio
		margin := cs.margin.maybe_resolve(area_width)
		padding := cs.padding.resolve_or_zero(area_width)
		border := cs.border.resolve_or_zero(area_width)
		padding_border_sum := (padding + border).sum_axes()
		adjust := box_sizing_adjustment(cs.box_sizing, padding_border_sum)

		// Resolve inset
		left := cs.inset.left.maybe_resolve(area_width)
		right := cs.inset.right.maybe_resolve(area_width)
		top := cs.inset.top.maybe_resolve(area_height)
		bottom := cs.inset.bottom.maybe_resolve(area_height)

		// Compute known dimensions from min/max/inherent size styles
		size_style := cs.size
		style_size := size_style.maybe_resolve(area_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
		min_size := cs.min_size.maybe_resolve(area_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust).or(padding_border_sum).maybe_max(padding_border_sum)
		max_size := cs.max_size.maybe_resolve(area_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
		mut known_dimensions := style_size.maybe_clamp(min_size, max_size)

		// Resolve sizing keywords; an explicitly sized axis wins over insets.
		if size_style.width.is_sizing_keyword() || size_style.height.is_sizing_keyword() {
			t.resolve_absolute_sizing_keywords(item.node_id, mut known_dimensions, size_style,
				area_size, Rect{left, right, top, bottom}, margin, .content_size)
			known_dimensions = known_dimensions.maybe_apply_aspect_ratio(aspect_ratio).maybe_clamp(min_size,
				max_size)
		}

		// Fill in width from left/right and reapply aspect ratio
		if is_none(known_dimensions.width) && is_some(left) && is_some(right) {
			new_width_raw := maybe_sub(maybe_sub(area_width, margin.left), margin.right) - left - right
			known_dimensions.width = f32_max(new_width_raw, 0)
			known_dimensions = known_dimensions.maybe_apply_aspect_ratio(aspect_ratio).maybe_clamp(min_size,
				max_size)
		}
		// Fill in height from top/bottom and reapply aspect ratio
		if is_none(known_dimensions.height) && is_some(top) && is_some(bottom) {
			new_height_raw := maybe_sub(maybe_sub(area_height, margin.top), margin.bottom) - top - bottom
			known_dimensions.height = f32_max(new_height_raw, 0)
			known_dimensions = known_dimensions.maybe_apply_aspect_ratio(aspect_ratio).maybe_clamp(min_size,
				max_size)
		}

		avail := AvailableSize{definite(maybe_clamp(area_width, min_size.width, max_size.width)), definite(maybe_clamp(area_height,
			min_size.height, max_size.height))}
		mut final_size := known_dimensions
		if !known_dimensions.both_axis_defined() {
			measured_size := t.measure_child_size_both(item.node_id, known_dimensions,
				area_size, avail, .content_size, line_false)
			final_size = known_dimensions.or(measured_size)
		}
		final_size = final_size.maybe_clamp(min_size, max_size)

		layout_output := t.perform_child_layout(item.node_id, final_size, area_size, avail,
			.content_size, line_false)

		non_auto_margin := Rect{
			left:   if is_some(left) { or_f32(margin.left, 0) } else { f32(0) }
			right:  if is_some(right) { or_f32(margin.right, 0) } else { f32(0) }
			top:    if is_some(top) { or_f32(margin.top, 0) } else { f32(0) }
			bottom: if is_some(bottom) { or_f32(margin.bottom, 0) } else { f32(0) }
		}

		// Expand auto margins to fill available space. In block containers they only
		// resolve when the inset is set; otherwise they are zero.
		space_x := if is_some(right) {
			area_size.width - right - or_f32(left, 0)
		} else {
			final_size.width
		}
		space_y := if is_some(bottom) {
			area_size.height - bottom - or_f32(top, 0)
		} else {
			final_size.height
		}
		free_w := space_x - final_size.width - non_auto_margin.horizontal_axis_sum()
		free_h := space_y - final_size.height - non_auto_margin.vertical_axis_sum()
		count_w := int(is_none(margin.left)) + int(is_none(margin.right))
		count_h := int(is_none(margin.top)) + int(is_none(margin.bottom))
		auto_w := if count_w == 2 && free_w <= 0 {
			f32(0)
		} else if count_w > 0 {
			free_w / f32(count_w)
		} else {
			f32(0)
		}
		auto_h := if count_h == 2 && free_h <= 0 {
			f32(0)
		} else if count_h > 0 {
			free_h / f32(count_h)
		} else {
			f32(0)
		}
		resolved_margin := Rect{
			left:   or_f32(margin.left, auto_w)
			right:  or_f32(margin.right, auto_w)
			top:    or_f32(margin.top, auto_h)
			bottom: or_f32(margin.bottom, auto_h)
		}

		x_offset := if is_some(left) && is_some(right) {
			if direction.is_rtl() {
				area_size.width - final_size.width - right - resolved_margin.right
			} else {
				left + resolved_margin.left
			}
		} else if is_some(left) {
			left + resolved_margin.left
		} else if is_some(right) {
			area_size.width - final_size.width - right - resolved_margin.right
		} else if direction.is_rtl() {
			item.static_position.x - final_size.width - resolved_margin.right - area_offset.x
		} else {
			item.static_position.x + resolved_margin.left - area_offset.x
		}
		y := if is_some(top) {
			top + resolved_margin.top + area_offset.y
		} else if is_some(bottom) {
			area_size.height - final_size.height - bottom - resolved_margin.bottom + area_offset.y
		} else {
			item.static_position.y + resolved_margin.top
		}
		location := Point{x_offset + area_offset.x, y}
		scrollbar_size := Size{
			width:  if item.overflow.y == .scroll { item.scrollbar_width } else { f32(0) }
			height: if item.overflow.x == .scroll { item.scrollbar_width } else { f32(0) }
		}
		t.set_unrounded_layout(item.node_id, Layout{
			order:                    item.order
			size:                     final_size
			scrollable_overflow_rect: layout_output.scrollable_overflow_rect
			scrollbar_size:           scrollbar_size
			location:                 location
			padding:                  padding
			border:                   border
			margin:                   resolved_margin
		})

		// Location is measured from the scroll origin (the right side in RTL)
		relative_location := if direction.is_rtl() {
			Point{area_size.width - (location.x - area_offset.x) - final_size.width, location.y - area_offset.y}
		} else {
			Point{location.x - area_offset.x, location.y - area_offset.y}
		}
		absolute_overflow_rect = absolute_overflow_rect.union(compute_scrollable_overflow_contribution(relative_location,
			final_size, layout_output.scrollable_overflow_rect, item.overflow, item.contain,
			is_scroll_container))
	}
	return absolute_overflow_rect
}
