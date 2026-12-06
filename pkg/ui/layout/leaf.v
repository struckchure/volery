module layout

// Leaf layout, ported from Taffy 0.14 `compute/leaf.rs`
// (https://github.com/DioxusLabs/taffy, MIT).

// LeafMeasure returns a leaf's content size from its known dimensions (either may
// be `none_f32`) and the available space for its content box.
pub type LeafMeasure = fn (known_dimensions Size, available_space AvailableSize) Size

// compute_leaf_layout applies padding, border, size styles and aspect ratio to a
// node without children, deferring to `measure` for the content size.
pub fn compute_leaf_layout(inputs LayoutInput, style &Style, measure LeafMeasure) LayoutOutput {
	return compute_leaf_layout_with[LeafMeasure](inputs, style, measure, call_leaf_measure)
}

fn call_leaf_measure(f LeafMeasure, known_dimensions Size, available_space AvailableSize) Size {
	return f(known_dimensions, available_space)
}

// compute_leaf_layout_with is `compute_leaf_layout` with the measurement as
// data and a plain function, for callers that would otherwise capture the data
// in a closure on every measured leaf (closures are a fixed pool on the web).
pub fn compute_leaf_layout_with[D](inputs LayoutInput, style &Style, data D, measure fn (data D, known_dimensions Size, available_space AvailableSize) Size) LayoutOutput {
	known_dimensions := inputs.known_dimensions
	parent_size := inputs.parent_size
	run_mode := inputs.run_mode

	// Both horizontal and vertical percentage padding/borders resolve against the
	// container's inline size (width), as CSS specifies.
	margin := style.margin.resolve_or_zero(parent_size.width)
	padding := style.padding.resolve_or_zero(parent_size.width)
	border := style.border.resolve_or_zero(parent_size.width)
	padding_border := padding + border
	pb_sum := padding_border.sum_axes()
	adjust := box_sizing_adjustment(style.box_sizing, pb_sum)

	// For ContentSize mode the node's size styles are ignored (the parent applied them).
	mut node_size := known_dimensions
	mut node_min_size := size_none
	mut node_max_size := size_none
	mut aspect_ratio := none_f32
	if inputs.sizing_mode == .inherent_size {
		aspect_ratio = style.aspect_ratio
		style_size := style.size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
		node_min_size = style.min_size.maybe_resolve(parent_size).maybe_apply_aspect_ratio(aspect_ratio).maybe_add(adjust)
		node_max_size = style.max_size.maybe_resolve(parent_size).maybe_add(adjust)
		node_size = known_dimensions.or(style_size)
	}

	// Scrollbar gutters are reserved when overflow is `scroll` (axes transposed).
	gutter := style.overflow.scrollbar_gutter(style.scrollbar_width)
	mut content_box_inset := padding_border
	content_box_inset.right += gutter.x
	content_box_inset.bottom += gutter.y

	has_styles_preventing_being_collapsed_through := !style.is_block()
		|| style.overflow.is_scroll_container() || style.position == .absolute
		|| style.contain.establishes_independent_formatting_context() || padding.top > 0
		|| padding.bottom > 0 || border.top > 0 || border.bottom > 0
		|| (is_some(node_size.height) && node_size.height > 0)
		|| (is_some(node_min_size.height) && node_min_size.height > 0)

	// Return early if both width and height are known
	if run_mode == .compute_size && has_styles_preventing_being_collapsed_through
		&& node_size.both_axis_defined() {
		size := node_size.maybe_clamp(node_min_size, node_max_size).maybe_max(pb_sum)
		return LayoutOutput{
			size: size
		}
	}

	// Compute available space
	available_space := AvailableSize{
		width:  leaf_available(inputs.available_space.width, known_dimensions.width,
			margin.horizontal_axis_sum(), node_size.width, node_min_size.width, node_max_size.width,
			content_box_inset.horizontal_axis_sum())
		height: leaf_available(inputs.available_space.height, known_dimensions.height,
			margin.vertical_axis_sum(), node_size.height, node_min_size.height, node_max_size.height,
			content_box_inset.vertical_axis_sum())
	}

	measured_size := measure(data, if run_mode == .compute_size {
		known_dimensions
	} else {
		size_none
	}, available_space)
	clamped_size := known_dimensions.or(node_size).or(measured_size + content_box_inset.sum_axes()).maybe_clamp(node_min_size,
		node_max_size)
	mut size := Size{
		width:  clamped_size.width
		height: f32_max(clamped_size.height, if is_some(aspect_ratio) {
			clamped_size.width / aspect_ratio
		} else {
			f32(0)
		})
	}
	size = size.maybe_max(padding_border.sum_axes())

	// A scroll container's own end padding is part of its scrollable overflow.
	is_scroll_container := style.overflow.is_scroll_container()
	is_rtl := style.direction.is_rtl()
	start_padding := if is_rtl { padding.right } else { padding.left }
	end_padding := if is_rtl { padding.left } else { padding.right }
	scrollable_overflow_rect := Rect{
		left:   0
		right:  start_padding + measured_size.width + if is_scroll_container {
			end_padding
		} else {
			f32(0)
		}
		top:    0
		bottom: padding.top + measured_size.height + if is_scroll_container {
			padding.bottom
		} else {
			f32(0)
		}
	}

	return LayoutOutput{
		size:                         size
		scrollable_overflow_rect:     scrollable_overflow_rect
		margins_can_collapse_through: !has_styles_preventing_being_collapsed_through
			&& size.height == 0 && measured_size.height == 0
	}
}

@[inline]
fn leaf_available(avail AvailableSpace, known f32, margin_sum f32, node_size f32, min f32, max f32, inset_sum f32) AvailableSpace {
	mut a := if is_some(known) { definite(known) } else { avail }
	a = a.maybe_sub(margin_sum).maybe_set(known).maybe_set(node_size)
	if a.kind == .definite {
		a = definite(maybe_clamp(a.value, min, max) - inset_sum)
	}
	return a
}
