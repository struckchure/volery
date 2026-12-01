module layout

// Helpers shared by the layout algorithms, ported from Taffy 0.14
// `compute/common/{alignment,scrollable_overflow,sizing_keyword}.rs`
// (https://github.com/DioxusLabs/taffy, MIT).

// resolve_self_alignment_safety falls back to `start` for a `safe` keyword whose
// subject overflows.
@[inline]
fn resolve_self_alignment_safety(alignment AlignItems, overflows bool) AlignItemsKeyword {
	return if alignment.safety == .safe && overflows { .start } else { alignment.keyword }
}

// apply_alignment_fallback applies the distributed-alignment and safety fallbacks
// of css-align-3.
fn apply_alignment_fallback(free_space f32, num_items int, mode AlignContent) AlignContentKeyword {
	mut keyword := mode.keyword
	mut is_safe := mode.safety == .safe
	// 1. A single item, or overflowing items, fall back from distributed keywords to a
	//    positional keyword with implicit `safe` semantics.
	if num_items <= 1 || free_space <= 0 {
		match keyword {
			.stretch, .space_between {
				keyword = .flex_start
				is_safe = true
			}
			.space_around, .space_evenly {
				keyword = .center
				is_safe = true
			}
			else {}
		}
	}
	// 2. Safe alignment falls back to `start` when the subject overflows.
	if free_space <= 0 && is_safe {
		keyword = .start
	}
	return keyword
}

// compute_alignment_offset is the offset of an item (or line) for content alignment.
fn compute_alignment_offset(free_space f32, num_items int, gap f32, mode AlignContentKeyword, layout_is_flex_reversed bool, is_first bool) f32 {
	if is_first {
		return match mode {
			.start {
				f32(0)
			}
			.flex_start {
				if layout_is_flex_reversed { free_space } else { f32(0) }
			}
			.end {
				free_space
			}
			.flex_end {
				if layout_is_flex_reversed { f32(0) } else { free_space }
			}
			.center {
				free_space / 2
			}
			.stretch, .space_between {
				f32(0)
			}
			.space_around {
				if free_space >= 0 { (free_space / f32(num_items)) / 2 } else { free_space / 2 }
			}
			.space_evenly {
				if free_space >= 0 { free_space / f32(num_items + 1) } else { free_space / 2 }
			}
		}
	}
	fs := f32_max(free_space, 0)
	return gap + match mode {
		.start, .flex_start, .end, .flex_end, .center, .stretch { f32(0) }
		.space_between { fs / f32(num_items - 1) }
		.space_around { fs / f32(num_items) }
		.space_evenly { fs / f32(num_items + 1) }
	}
}

// compute_scrollable_overflow_contribution is a child's contribution to its parent's
// scrollable overflow rect.
fn compute_scrollable_overflow_contribution(location Point, size Size, scrollable_overflow_rect Rect, overflow OverflowPoint, contain Contain, parent_is_scroll_container bool) Rect {
	is_scroll_container := overflow.is_scroll_container()
	contained := contain.contains_scrollable_overflow()
	propagates_x := !is_scroll_container && !contained && overflow.x == .visible
	propagates_y := !is_scroll_container && !contained && overflow.y == .visible
	end_w := if propagates_x {
		f32_max(size.width, scrollable_overflow_rect.right)
	} else {
		size.width
	}
	end_h := if propagates_y {
		f32_max(size.height, scrollable_overflow_rect.bottom)
	} else {
		size.height
	}
	if end_w <= 0 || end_h <= 0 {
		return rect_zero
	}
	start_x := if propagates_x { f32_min(0, scrollable_overflow_rect.left) } else { f32(0) }
	start_y := if propagates_y { f32_min(0, scrollable_overflow_rect.top) } else { f32(0) }
	contribution := Rect{
		left:   location.x + start_x
		right:  location.x + end_w
		top:    location.y + start_y
		bottom: location.y + end_h
	}
	if parent_is_scroll_container && (contribution.right <= 0 || contribution.bottom <= 0) {
		return rect_zero
	}
	return contribution
}

// SizingKeywordResolution is how a sizing keyword resolves: an exact size, or an
// available-space constraint to measure the node under.
enum SizingKeywordKind {
	unresolved
	measure
	exact
}

struct SizingKeywordResolution {
	kind      SizingKeywordKind
	available AvailableSpace
	exact     f32
}

// resolve_sizing_keyword resolves min-content, max-content, fit-content(…) and
// stretch. `stretch_size` and `percent_basis` may be `none_f32`.
fn resolve_sizing_keyword(style Dimension, stretch_size f32, percent_basis f32) SizingKeywordResolution {
	match style.kind {
		.min_content {
			return SizingKeywordResolution{
				kind:      .measure
				available: min_content
			}
		}
		.max_content {
			return SizingKeywordResolution{
				kind:      .measure
				available: max_content
			}
		}
		.fit_content_px {
			return SizingKeywordResolution{
				kind:      .measure
				available: definite(style.value)
			}
		}
		.fit_content_percent {
			if is_some(percent_basis) {
				return SizingKeywordResolution{
					kind:      .measure
					available: definite(percent_basis * style.value)
				}
			}
		}
		.fit_content {
			if is_some(stretch_size) {
				return SizingKeywordResolution{
					kind:      .measure
					available: definite(stretch_size)
				}
			}
		}
		.stretch {
			if is_some(stretch_size) {
				return SizingKeywordResolution{
					kind:  .exact
					exact: stretch_size
				}
			}
		}
		else {}
	}
	return SizingKeywordResolution{}
}

// resolve_absolute_sizing_keywords resolves sizing keywords of an absolutely
// positioned box against its containing block.
fn (mut t LayoutTree) resolve_absolute_sizing_keywords(node NodeId, mut known_dimensions Size, size_style DimensionSize, area_size Size, inset Rect, margin Rect, sizing_mode SizingMode) {
	stretch_size := Size{
		width:  f32_max(area_size.width - or_f32(inset.left, 0) - or_f32(inset.right, 0) - or_f32(margin.left,
			0) - or_f32(margin.right, 0), 0)
		height: f32_max(area_size.height - or_f32(inset.top, 0) - or_f32(inset.bottom, 0) - or_f32(margin.top,
			0) - or_f32(margin.bottom, 0), 0)
	}
	kw_w := if is_none(known_dimensions.width) {
		resolve_sizing_keyword(size_style.width, stretch_size.width, area_size.width)
	} else {
		SizingKeywordResolution{}
	}
	kw_h := if is_none(known_dimensions.height) {
		resolve_sizing_keyword(size_style.height, stretch_size.height, area_size.height)
	} else {
		SizingKeywordResolution{}
	}
	if kw_w.kind == .measure && kw_h.kind == .measure {
		// Both axes need measuring: resolve them with a single measure call.
		known_dimensions = t.measure_child_size_both(node, size_none, area_size, AvailableSize{kw_w.available, kw_h.available},
			sizing_mode, line_false)
		return
	}
	if kw_w.kind == .exact {
		known_dimensions.width = kw_w.exact
	} else if kw_w.kind == .measure {
		known_dimensions.width = t.measure_child_size(node, known_dimensions, area_size,
			AvailableSize{kw_w.available, definite(stretch_size.height)}, sizing_mode,
			.horizontal, line_false)
	}
	if kw_h.kind == .exact {
		known_dimensions.height = kw_h.exact
	} else if kw_h.kind == .measure {
		w := if is_some(known_dimensions.width) {
			definite(known_dimensions.width)
		} else {
			definite(stretch_size.width)
		}
		known_dimensions.height = t.measure_child_size(node, known_dimensions, area_size,
			AvailableSize{w, kw_h.available}, sizing_mode, .vertical, line_false)
	}
}
