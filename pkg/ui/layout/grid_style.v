module layout

// Grid style types, ported from Taffy 0.14 `style/grid.rs`
// (https://github.com/DioxusLabs/taffy, MIT). Only numeric line placement is
// supported: Bevy never sets grid template areas or named lines.

// GridAutoFlow controls how auto-placed items flow into the grid.
pub enum GridAutoFlow {
	row
	column
	row_dense
	column_dense
}

// is_dense reports the dense packing algorithm.
@[inline]
pub fn (f GridAutoFlow) is_dense() bool {
	return f == .row_dense || f == .column_dense
}

// primary_axis is the axis items are placed along first.
@[inline]
pub fn (f GridAutoFlow) primary_axis() AbsoluteAxis {
	return if f == .row || f == .row_dense { .horizontal } else { .vertical }
}

// GridPlacementKind tags a `GridPlacement`.
pub enum GridPlacementKind {
	auto
	line
	span
}

// GridPlacement is one end of an item's placement: auto, a 1-based grid line
// (negative lines count from the end of the explicit grid) or a span.
pub struct GridPlacement {
pub:
	kind  GridPlacementKind
	value int
}

// grid_auto is the `auto` placement.
pub const grid_auto = GridPlacement{.auto, 0}

// grid_line returns a placement at a 1-based line (0 behaves as auto).
@[inline]
pub fn grid_line(line int) GridPlacement {
	return GridPlacement{.line, line}
}

// grid_span returns a span placement.
@[inline]
pub fn grid_span(span int) GridPlacement {
	return GridPlacement{.span, span}
}

// GridPlacementLine is an item's start and end placement in one axis (Taffy's
// `Line<GridPlacement>`).
pub struct GridPlacementLine {
pub mut:
	start GridPlacement
	end   GridPlacement
}

// RepetitionKind is the count of a `repeat()`.
pub enum RepetitionKind {
	count
	auto_fill
	auto_fit
}

// TrackSizingFunction is a track's `minmax(min, max)`. `min` takes lengths,
// percentages, auto, min-content and max-content; `max` also takes `fr` and
// fit-content(…) (`fit_content_px` / `fit_content_percent`).
pub struct TrackSizingFunction {
pub:
	min Dimension = dim_auto
	max Dimension = dim_auto
}

// track_auto is the `auto` track.
pub const track_auto = TrackSizingFunction{dim_auto, dim_auto}

// track returns the track sizing function for a single value, as CSS does for a
// track size outside `minmax()`: `fr` and fit-content(…) get an auto minimum.
pub fn track(max Dimension) TrackSizingFunction {
	min := if max.kind in [.fr, .fit_content_px, .fit_content_percent, .fit_content, .stretch,
		.content] {
		dim_auto
	} else {
		max
	}
	maxv := if max.kind in [.fit_content, .stretch, .content] { dim_auto } else { max }
	return TrackSizingFunction{min, maxv}
}

// minmax returns `minmax(min, max)`.
@[inline]
pub fn minmax(min Dimension, max Dimension) TrackSizingFunction {
	return TrackSizingFunction{min, max}
}

// fr returns a flexible track size.
@[inline]
pub fn fr(v f32) Dimension {
	return Dimension{.fr, v}
}

@[inline]
fn (t TrackSizingFunction) has_fixed_component() bool {
	return t.min.kind in [.length, .percent] || t.max.kind in [.length, .percent]
}

// GridTemplateRepetition is `repeat(count, tracks…)`.
pub struct GridTemplateRepetition {
pub:
	kind   RepetitionKind
	count  int
	tracks []TrackSizingFunction
}

// GridTemplateComponent is one entry of `grid-template-rows` / `-columns`.
pub type GridTemplateComponent = GridTemplateRepetition | TrackSizingFunction

@[inline]
fn (c GridTemplateComponent) is_auto_repetition() bool {
	return match c {
		GridTemplateRepetition { c.kind != .count }
		TrackSizingFunction { false }
	}
}

// Track sizing function predicates on `Dimension` (Taffy's `CompactLength` helpers).

@[inline]
fn (d Dimension) is_fr() bool {
	return d.kind == .fr
}

@[inline]
fn (d Dimension) is_intrinsic() bool {
	return d.kind in [.auto, .min_content, .max_content, .fit_content_px, .fit_content_percent]
}

@[inline]
fn (d Dimension) is_max_content_alike() bool {
	return d.kind in [.auto, .max_content, .fit_content_px, .fit_content_percent]
}

@[inline]
fn (d Dimension) is_max_or_fit_content() bool {
	return d.kind in [.max_content, .fit_content_px, .fit_content_percent]
}

@[inline]
fn (d Dimension) is_track_fit_content() bool {
	return d.kind == .fit_content_px || d.kind == .fit_content_percent
}

@[inline]
fn (d Dimension) is_min_or_max_content() bool {
	return d.kind == .min_content || d.kind == .max_content
}

@[inline]
fn (d Dimension) uses_percentage() bool {
	return d.kind == .percent || d.kind == .fit_content_percent
}

// definite_value resolves lengths and percentages; everything else is unset.
@[inline]
fn (d Dimension) definite_value(parent_size f32) f32 {
	return d.maybe_resolve(parent_size)
}

@[inline]
fn (d Dimension) has_definite_value(parent_size f32) bool {
	return d.kind == .length || (d.kind == .percent && is_some(parent_size))
}

// definite_limit is the definite value, or the argument of fit-content(…).
@[inline]
fn (d Dimension) definite_limit(parent_size f32) f32 {
	return match d.kind {
		.fit_content_px { d.value }
		.fit_content_percent { parent_size * d.value }
		else { d.definite_value(parent_size) }
	}
}

@[inline]
fn (d Dimension) resolved_percentage_size(parent_size f32) f32 {
	return if d.kind == .percent { d.value * parent_size } else { none_f32 }
}

// AbstractAxis is the inline (horizontal) or block (vertical) axis.
pub enum AbstractAxis {
	inline
	block
}

@[inline]
fn (a AbstractAxis) other() AbstractAxis {
	return if a == .inline { .block } else { .inline }
}

@[inline]
fn (a AbstractAxis) as_abs_naive() AbsoluteAxis {
	return if a == .inline { .horizontal } else { .vertical }
}

// get returns the size in an abstract axis.
@[inline]
pub fn (s Size) get(axis AbstractAxis) f32 {
	return if axis == .inline { s.width } else { s.height }
}

// set sets the size in an abstract axis.
@[inline]
pub fn (mut s Size) set(axis AbstractAxis, v f32) {
	if axis == .inline {
		s.width = v
	} else {
		s.height = v
	}
}

// with returns a copy with an abstract axis replaced.
@[inline]
pub fn (s Size) with(axis AbstractAxis, v f32) Size {
	return if axis == .inline { Size{v, s.height} } else { Size{s.width, v} }
}

@[inline]
fn (s AvailableSize) get(axis AbstractAxis) AvailableSpace {
	return if axis == .inline { s.width } else { s.height }
}

@[inline]
fn (o OverflowPoint) get(axis AbstractAxis) Overflow {
	return if axis == .inline { o.x } else { o.y }
}

@[inline]
fn (s DimensionSize) get(axis AbstractAxis) Dimension {
	return if axis == .inline { s.width } else { s.height }
}
