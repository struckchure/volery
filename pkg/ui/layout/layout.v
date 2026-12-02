module layout

import math

// Layout inputs and outputs, ported from Taffy 0.14 `tree/layout.rs`
// (https://github.com/DioxusLabs/taffy, MIT).

// RunMode is whether a layout pass computes a size only or performs full layout.
pub enum RunMode {
	perform_layout
	compute_size
	perform_hidden_layout
}

// SizingMode is whether a node's own size styles apply (inherent) or are ignored
// because the parent already applied them (content).
pub enum SizingMode {
	content_size
	inherent_size
}

// RequestedAxis is the axis (or both) a size computation is interested in.
pub enum RequestedAxis {
	horizontal
	vertical
	both
}

// requested_axis converts an absolute axis.
@[inline]
fn requested_axis(axis AbsoluteAxis) RequestedAxis {
	return if axis == .horizontal { .horizontal } else { .vertical }
}

// CollapsibleMarginSet tracks the largest positive and most negative margins of a
// set of adjoining (collapsing) margins.
pub struct CollapsibleMarginSet {
pub mut:
	positive f32
	negative f32
}

// margin_set_zero is the empty margin set.
pub const margin_set_zero = CollapsibleMarginSet{0, 0}

// margin_set_from creates a margin set from a single margin.
@[inline]
pub fn margin_set_from(margin f32) CollapsibleMarginSet {
	return if margin >= 0 {
		CollapsibleMarginSet{margin, 0}
	} else {
		CollapsibleMarginSet{0, margin}
	}
}

// collapse_with_margin adds a margin to the set.
@[inline]
pub fn (s CollapsibleMarginSet) collapse_with_margin(margin f32) CollapsibleMarginSet {
	mut r := s
	if margin >= 0 {
		r.positive = f32_max(r.positive, margin)
	} else {
		r.negative = f32_min(r.negative, margin)
	}
	return r
}

// collapse_with_set merges two margin sets.
@[inline]
pub fn (s CollapsibleMarginSet) collapse_with_set(o CollapsibleMarginSet) CollapsibleMarginSet {
	return CollapsibleMarginSet{f32_max(s.positive, o.positive), f32_min(s.negative, o.negative)}
}

// resolve is the collapsed margin.
@[inline]
pub fn (s CollapsibleMarginSet) resolve() f32 {
	return s.positive + s.negative
}

// LayoutInput is what a parent asks of a child layout.
pub struct LayoutInput {
pub mut:
	run_mode                         RunMode
	sizing_mode                      SizingMode
	axis                             RequestedAxis
	known_dimensions                 Size          = size_none
	known_dimensions_are_definite    SizeBool      = SizeBool{true, true}
	parent_size                      Size          = size_none
	available_space                  AvailableSize = available_max_content
	vertical_margins_are_collapsible LineBool
}

// layout_input_hidden is the input for hidden (display: none) layout.
pub const layout_input_hidden = LayoutInput{
	run_mode:    .perform_hidden_layout
	sizing_mode: .inherent_size
	axis:        .both
}

// LayoutOutput is a child layout's result. `first_baseline` may be `none_f32`.
pub struct LayoutOutput {
pub mut:
	size                         Size
	scrollable_overflow_rect     Rect
	first_baseline               f32 = none_f32
	top_margin                   CollapsibleMarginSet
	bottom_margin                CollapsibleMarginSet
	margins_can_collapse_through bool
}

// layout_output_hidden is the output of hidden layout.
pub const layout_output_hidden = LayoutOutput{}

// layout_output_from_outer_size is an output with only a size.
@[inline]
pub fn layout_output_from_outer_size(size Size) LayoutOutput {
	return LayoutOutput{
		size: size
	}
}

// Layout is a node's final layout. `location` is relative to the parent's
// border box; `scrollable_overflow_rect` is relative to the node's padding box.
pub struct Layout {
pub mut:
	order                    u32
	location                 Point
	size                     Size
	scrollable_overflow_rect Rect
	scrollbar_size           Size
	border                   Rect
	padding                  Rect
	margin                   Rect
}

// layout_with_order is a zeroed layout with an order.
@[inline]
fn layout_with_order(order u32) Layout {
	return Layout{
		order: order
	}
}

// content_box_width is the width inside padding and border.
pub fn (l Layout) content_box_width() f32 {
	return l.size.width - l.padding.left - l.padding.right - l.border.left - l.border.right
}

// content_box_height is the height inside padding and border.
pub fn (l Layout) content_box_height() f32 {
	return l.size.height - l.padding.top - l.padding.bottom - l.border.top - l.border.bottom
}

// content_box_size is the size inside padding and border.
pub fn (l Layout) content_box_size() Size {
	return Size{l.content_box_width(), l.content_box_height()}
}

// scroll_width is how far the content can be scrolled horizontally.
pub fn (l Layout) scroll_width() f32 {
	return f32_max(0, l.scrollable_overflow_rect.right + f32_min(l.scrollbar_size.width,
		l.size.width) - l.size.width + l.border.left + l.border.right)
}

// scroll_height is how far the content can be scrolled vertically.
pub fn (l Layout) scroll_height() f32 {
	return f32_max(0, l.scrollable_overflow_rect.bottom + f32_min(l.scrollbar_size.height,
		l.size.height) - l.size.height + l.border.top + l.border.bottom)
}

// Cache, ported from Taffy 0.14 `tree/cache.rs`: one entry for the final layout and
// nine for size measurements, replaced round-robin with a second chance for
// recently used slots.

const cache_size = 9

const infinity_bits = u32(0x7f800000)

const neg_infinity_bits = u32(0xff800000)

const sign_bit_1 = u64(1) << 63

const sign_bit_2 = u64(1) << 31

const both_sign_bits_mask = sign_bit_1 | sign_bit_2

const non_sign_bits_mask = ~both_sign_bits_mask

const x_axis_value_mask = u64(0xffffffff) << 32

@[inline]
fn option_cache_key(v f32) u32 {
	return if v == v { math.f32_bits(v) } else { infinity_bits }
}

@[inline]
fn available_space_cache_key(a AvailableSpace) u32 {
	return match a.kind {
		.definite { math.f32_bits(-a.value) }
		.min_content { neg_infinity_bits }
		.max_content { infinity_bits }
	}
}

@[inline]
fn mixed_cache_key(kd f32, avs AvailableSpace) u32 {
	return if kd == kd { math.f32_bits(kd) } else { available_space_cache_key(avs) }
}

struct CacheKey {
	kd_available_space            u64
	parent_size                   u64
	known_dimensions_are_definite SizeBool
}

@[inline]
fn cache_key(input &LayoutInput) CacheKey {
	extra_bits := match input.axis {
		.horizontal { sign_bit_1 }
		.vertical { sign_bit_2 }
		.both { sign_bit_1 | sign_bit_2 }
	}
	kd := input.known_dimensions
	avs := input.available_space
	kd_key := (u64(mixed_cache_key(kd.width, avs.width)) << 32) | u64(mixed_cache_key(kd.height,
		avs.height))
	ps := input.parent_size
	ps_key := (u64(option_cache_key(ps.width)) << 32) | u64(option_cache_key(ps.height))
	return CacheKey{
		kd_available_space:            kd_key
		parent_size:                   (ps_key & non_sign_bits_mask) | extra_bits
		known_dimensions_are_definite: SizeBool{input.known_dimensions_are_definite.width
			|| kd.width != kd.width, input.known_dimensions_are_definite.height
			|| kd.height != kd.height}
	}
}

@[inline]
fn (k CacheKey) equals(o CacheKey) bool {
	return k.kd_available_space == o.kd_available_space && k.parent_size == o.parent_size
		&& k.known_dimensions_are_definite == o.known_dimensions_are_definite
}

@[inline]
fn (k CacheKey) x_axis_parent_size() u64 {
	return k.parent_size & (x_axis_value_mask & non_sign_bits_mask)
}

@[inline]
fn (k CacheKey) requested_axis_bits() u64 {
	return k.parent_size & both_sign_bits_mask
}

@[inline]
fn (k CacheKey) size_is_valid_for(o CacheKey) bool {
	entry_axis := k.requested_axis_bits()
	return entry_axis == both_sign_bits_mask || entry_axis == o.requested_axis_bits()
}

struct MeasureEntry {
mut:
	used    bool
	key     CacheKey
	content Size
}

// Cache holds a node's cached layout results.
pub struct Cache {
mut:
	has_final_layout   bool
	final_layout_key   CacheKey
	final_layout       LayoutOutput
	measure_entries    [cache_size]MeasureEntry
	recently_used      u16
	next_measure_entry u8
	is_empty           bool = true
}

// get returns a cached output for `input`, if any.
fn (mut c Cache) get(input &LayoutInput) ?LayoutOutput {
	match input.run_mode {
		.perform_layout {
			if c.has_final_layout && c.final_layout_key.equals(cache_key(input)) {
				return c.final_layout
			}
			return none
		}
		.compute_size {
			key := cache_key(input)
			for i in 0 .. cache_size {
				e := c.measure_entries[i]
				if !e.used {
					continue
				}
				if e.key.kd_available_space == key.kd_available_space
					&& e.key.known_dimensions_are_definite == key.known_dimensions_are_definite
					&& e.key.x_axis_parent_size() == key.x_axis_parent_size()
					&& e.key.size_is_valid_for(key) {
					c.recently_used |= u16(1) << i
					return layout_output_from_outer_size(e.content)
				}
			}
			return none
		}
		.perform_hidden_layout {
			return none
		}
	}
}

// store caches `output` for `input`.
fn (mut c Cache) store(input &LayoutInput, output LayoutOutput) {
	match input.run_mode {
		.perform_layout {
			c.is_empty = false
			c.has_final_layout = true
			c.final_layout_key = cache_key(input)
			c.final_layout = output
		}
		.compute_size {
			// Measure entries only store the size; results carrying margin-collapse
			// metadata cannot be rebuilt from it, so they are not cached.
			if output.margins_can_collapse_through || output.top_margin != margin_set_zero
				|| output.bottom_margin != margin_set_zero {
				return
			}
			c.is_empty = false
			key := cache_key(input)
			for i in 0 .. cache_size {
				if c.measure_entries[i].used && c.measure_entries[i].key.equals(key) {
					c.measure_entries[i].content = output.size
					c.recently_used |= u16(1) << i
					return
				}
			}
			for c.recently_used & (u16(1) << c.next_measure_entry) != 0 {
				c.recently_used &= ~(u16(1) << c.next_measure_entry)
				c.next_measure_entry++
				if c.next_measure_entry == cache_size {
					c.next_measure_entry = 0
				}
			}
			idx := int(c.next_measure_entry)
			c.measure_entries[idx] = MeasureEntry{
				used:    true
				key:     key
				content: output.size
			}
			c.recently_used |= u16(1) << idx
			c.next_measure_entry++
			if c.next_measure_entry == cache_size {
				c.next_measure_entry = 0
			}
		}
		.perform_hidden_layout {}
	}
}

// clear empties the cache, returning false when it was already empty.
fn (mut c Cache) clear() bool {
	if c.is_empty {
		return false
	}
	c.is_empty = true
	c.has_final_layout = false
	for i in 0 .. cache_size {
		c.measure_entries[i].used = false
	}
	c.recently_used = 0
	c.next_measure_entry = 0
	return true
}
