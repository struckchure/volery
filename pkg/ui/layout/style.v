module layout

// Style types, ported from Taffy 0.14 `style/` (https://github.com/DioxusLabs/taffy, MIT).
// Only the properties Bevy sets are kept, plus `contain` and `text_align`, which
// the block algorithm reads. Grid placement and track properties arrive with the
// grid port (T8g).

// Display selects the layout algorithm used for a node's children.
pub enum Display {
	flex
	grid
	block
	flow_root
	none
}

// Position selects in-flow (relative) or absolute positioning.
pub enum Position {
	relative
	absolute
}

// BoxSizing selects whether `size` includes padding and border.
pub enum BoxSizing {
	border_box
	content_box
}

// Direction is the inline base direction.
pub enum Direction {
	ltr
	rtl
}

// is_rtl reports right-to-left.
@[inline]
pub fn (d Direction) is_rtl() bool {
	return d == .rtl
}

// Overflow is how a node's content overflows in one axis.
pub enum Overflow {
	visible
	clip
	hidden
	scroll
}

// is_scroll_container reports whether the value makes the node a scroll container.
@[inline]
pub fn (o Overflow) is_scroll_container() bool {
	return o == .hidden || o == .scroll
}

// maybe_into_automatic_min_size is zero for scroll containers, else unset.
@[inline]
fn (o Overflow) maybe_into_automatic_min_size() f32 {
	return if o.is_scroll_container() { f32(0) } else { none_f32 }
}

// OverflowPoint is the overflow in each axis (Taffy's `Point<Overflow>`).
pub struct OverflowPoint {
pub mut:
	x Overflow
	y Overflow
}

// is_scroll_container reports whether either axis makes the node a scroll container.
@[inline]
pub fn (o OverflowPoint) is_scroll_container() bool {
	return o.x.is_scroll_container() || o.y.is_scroll_container()
}

// scrollbar_gutter is the space reserved for scrollbars, transposed: a node that
// scrolls vertically reserves horizontal space.
@[inline]
fn (o OverflowPoint) scrollbar_gutter(scrollbar_width f32) Point {
	return Point{
		x: if o.y == .scroll { scrollbar_width } else { f32(0) }
		y: if o.x == .scroll { scrollbar_width } else { f32(0) }
	}
}

// Contain is the CSS `contain` property (layout and paint flags).
@[flag]
pub enum Contain {
	layout
	paint
}

// establishes_independent_formatting_context reports layout or paint containment.
@[inline]
fn (c Contain) establishes_independent_formatting_context() bool {
	return c.has(.layout) || c.has(.paint)
}

// suppresses_baseline reports layout containment.
@[inline]
fn (c Contain) suppresses_baseline() bool {
	return c.has(.layout)
}

// contains_scrollable_overflow reports layout or paint containment.
@[inline]
fn (c Contain) contains_scrollable_overflow() bool {
	return c.has(.layout) || c.has(.paint)
}

// TextAlign is the legacy `-webkit-*` text-align values the block algorithm honours.
pub enum TextAlign {
	auto
	legacy_left
	legacy_right
	legacy_center
}

// DimensionKind tags a `Dimension` (Taffy's `CompactLength` tags).
pub enum DimensionKind {
	length
	percent
	auto
	min_content
	max_content
	fit_content
	fit_content_px
	fit_content_percent
	stretch
	content
	// fr is a flexible grid track size (`1fr`); only valid in track sizing functions.
	fr
}

// Dimension is a length, a percentage (as a fraction, 0.5 = 50%), `auto` or a
// sizing keyword. It stands for Taffy's `Dimension`, `LengthPercentage` and
// `LengthPercentageAuto`; each property only uses the kinds valid for it.
pub struct Dimension {
pub:
	kind  DimensionKind
	value f32
}

// dim_auto is the `auto` dimension.
pub const dim_auto = Dimension{.auto, 0}

// dim_zero is a zero length.
pub const dim_zero = Dimension{.length, 0}

// length returns a length dimension in pixels.
@[inline]
pub fn length(v f32) Dimension {
	return Dimension{.length, v}
}

// percent returns a percentage dimension; `fraction` 1.0 is 100%.
@[inline]
pub fn percent(fraction f32) Dimension {
	return Dimension{.percent, fraction}
}

// is_auto reports `auto`.
@[inline]
pub fn (d Dimension) is_auto() bool {
	return d.kind == .auto
}

// is_stretch reports `stretch`.
@[inline]
pub fn (d Dimension) is_stretch() bool {
	return d.kind == .stretch
}

// is_content reports the flex-basis `content` keyword.
@[inline]
pub fn (d Dimension) is_content() bool {
	return d.kind == .content
}

// is_sizing_keyword reports min-content, max-content, fit-content(…) or stretch.
@[inline]
pub fn (d Dimension) is_sizing_keyword() bool {
	return d.kind in [.min_content, .max_content, .fit_content, .fit_content_px, .fit_content_percent,
		.stretch]
}

// maybe_resolve resolves lengths and percentages (against `context`, which may be
// `none_f32`); everything else is unset.
@[inline]
pub fn (d Dimension) maybe_resolve(context f32) f32 {
	return match d.kind {
		.length { d.value }
		.percent { context * d.value }
		else { none_f32 }
	}
}

// resolve_or_zero is `maybe_resolve` with unset mapped to zero.
@[inline]
pub fn (d Dimension) resolve_or_zero(context f32) f32 {
	v := d.maybe_resolve(context)
	return if v == v { v } else { f32(0) }
}

// DimensionSize is a dimension per axis.
pub struct DimensionSize {
pub mut:
	width  Dimension = dim_auto
	height Dimension = dim_auto
}

// main returns the main-axis dimension of `dir`.
@[inline]
pub fn (s DimensionSize) main(dir FlexDirection) Dimension {
	return if dir.is_row() { s.width } else { s.height }
}

// cross returns the cross-axis dimension of `dir`.
@[inline]
pub fn (s DimensionSize) cross(dir FlexDirection) Dimension {
	return if dir.is_row() { s.height } else { s.width }
}

// maybe_resolve resolves each axis against the matching axis of `context`.
@[inline]
pub fn (s DimensionSize) maybe_resolve(context Size) Size {
	return Size{s.width.maybe_resolve(context.width), s.height.maybe_resolve(context.height)}
}

// resolve_or_zero resolves each axis against the matching axis of `context`.
@[inline]
pub fn (s DimensionSize) resolve_or_zero(context Size) Size {
	return Size{s.width.resolve_or_zero(context.width), s.height.resolve_or_zero(context.height)}
}

// DimensionRect is a dimension per edge.
pub struct DimensionRect {
pub mut:
	left   Dimension = dim_zero
	right  Dimension = dim_zero
	top    Dimension = dim_zero
	bottom Dimension = dim_zero
}

// dim_rect_auto has every edge `auto` (the default inset).
pub const dim_rect_auto = DimensionRect{dim_auto, dim_auto, dim_auto, dim_auto}

// resolve_or_zero resolves every edge against `context` (horizontal and vertical
// edges alike, as CSS does for padding and margins).
@[inline]
pub fn (r DimensionRect) resolve_or_zero(context f32) Rect {
	return Rect{r.left.resolve_or_zero(context), r.right.resolve_or_zero(context), r.top.resolve_or_zero(context), r.bottom.resolve_or_zero(context)}
}

// resolve_or_zero_size resolves horizontal edges against `context.width` and
// vertical edges against `context.height`.
@[inline]
pub fn (r DimensionRect) resolve_or_zero_size(context Size) Rect {
	return Rect{r.left.resolve_or_zero(context.width), r.right.resolve_or_zero(context.width), r.top.resolve_or_zero(context.height), r.bottom.resolve_or_zero(context.height)}
}

// maybe_resolve resolves every edge against `context`, leaving `auto` unset.
@[inline]
pub fn (r DimensionRect) maybe_resolve(context f32) Rect {
	return Rect{r.left.maybe_resolve(context), r.right.maybe_resolve(context), r.top.maybe_resolve(context), r.bottom.maybe_resolve(context)}
}

// maybe_resolve_size resolves horizontal edges against `context.width` and
// vertical edges against `context.height`, leaving `auto` unset.
@[inline]
pub fn (r DimensionRect) maybe_resolve_size(context Size) Rect {
	return Rect{r.left.maybe_resolve(context.width), r.right.maybe_resolve(context.width), r.top.maybe_resolve(context.height), r.bottom.maybe_resolve(context.height)}
}

// is_auto returns a flag per `auto` edge.
@[inline]
pub fn (r DimensionRect) is_auto() RectBool {
	return RectBool{r.left.is_auto(), r.right.is_auto(), r.top.is_auto(), r.bottom.is_auto()}
}

// AvailableSpaceKind tags an `AvailableSpace`.
pub enum AvailableSpaceKind {
	definite
	min_content
	max_content
}

// AvailableSpace is the space available to a node: a definite size or a
// min-/max-content sizing constraint.
pub struct AvailableSpace {
pub:
	kind  AvailableSpaceKind
	value f32
}

// min_content is the min-content constraint.
pub const min_content = AvailableSpace{.min_content, 0}

// max_content is the max-content constraint.
pub const max_content = AvailableSpace{.max_content, 0}

// definite returns a definite available space.
@[inline]
pub fn definite(v f32) AvailableSpace {
	return AvailableSpace{.definite, v}
}

// available_from_option is Taffy's `AvailableSpace::from(Option<f32>)`: unset maps
// to max-content.
@[inline]
pub fn available_from_option(v f32) AvailableSpace {
	return if v == v { definite(v) } else { max_content }
}

// is_definite reports a definite available space.
@[inline]
pub fn (a AvailableSpace) is_definite() bool {
	return a.kind == .definite
}

// into_option returns the definite value, or `none_f32`.
@[inline]
pub fn (a AvailableSpace) into_option() f32 {
	return if a.kind == .definite { a.value } else { none_f32 }
}

// unwrap_or returns the definite value, or `alt`.
@[inline]
pub fn (a AvailableSpace) unwrap_or(alt f32) f32 {
	return if a.kind == .definite { a.value } else { alt }
}

// maybe_set replaces the value with `v` when `v` is set.
@[inline]
pub fn (a AvailableSpace) maybe_set(v f32) AvailableSpace {
	return if v == v { definite(v) } else { a }
}

// maybe_sub subtracts `v` from a definite value (when `v` is set).
@[inline]
pub fn (a AvailableSpace) maybe_sub(v f32) AvailableSpace {
	if a.kind == .definite && v == v {
		return definite(a.value - v)
	}
	return a
}

// maybe_clamp clamps a definite value between `min` and `max` (each may be unset).
@[inline]
pub fn (a AvailableSpace) maybe_clamp(min f32, max f32) AvailableSpace {
	if a.kind == .definite {
		return definite(maybe_clamp(a.value, min, max))
	}
	return a
}

// maybe_max raises a definite value to at least `v` (when `v` is set).
@[inline]
pub fn (a AvailableSpace) maybe_max(v f32) AvailableSpace {
	if a.kind == .definite {
		return definite(maybe_max(a.value, v))
	}
	return a
}

// compute_free_space is the free space left after `used_space`.
@[inline]
pub fn (a AvailableSpace) compute_free_space(used_space f32) f32 {
	return match a.kind {
		.max_content { inf_f32 }
		.min_content { f32(0) }
		.definite { a.value - used_space }
	}
}

// AvailableSize is the available space per axis.
pub struct AvailableSize {
pub mut:
	width  AvailableSpace
	height AvailableSpace
}

// available_max_content is max-content in both axes.
pub const available_max_content = AvailableSize{max_content, max_content}

// available_min_content is min-content in both axes.
pub const available_min_content = AvailableSize{min_content, min_content}

// into_options returns the definite values, unset where not definite.
@[inline]
pub fn (s AvailableSize) into_options() Size {
	return Size{s.width.into_option(), s.height.into_option()}
}

// main returns the main-axis value of `dir`.
@[inline]
pub fn (s AvailableSize) main(dir FlexDirection) AvailableSpace {
	return if dir.is_row() { s.width } else { s.height }
}

// cross returns the cross-axis value of `dir`.
@[inline]
pub fn (s AvailableSize) cross(dir FlexDirection) AvailableSpace {
	return if dir.is_row() { s.height } else { s.width }
}

// with_main returns a copy with the main axis of `dir` replaced.
@[inline]
pub fn (s AvailableSize) with_main(dir FlexDirection, v AvailableSpace) AvailableSize {
	return if dir.is_row() { AvailableSize{v, s.height} } else { AvailableSize{s.width, v} }
}

// with_cross returns a copy with the cross axis of `dir` replaced.
@[inline]
pub fn (s AvailableSize) with_cross(dir FlexDirection, v AvailableSpace) AvailableSize {
	return if dir.is_row() { AvailableSize{s.width, v} } else { AvailableSize{v, s.height} }
}

// AlignmentSafety is the `safe` / `unsafe` overflow-position keyword.
pub enum AlignmentSafety {
	unsafe
	safe
}

// AlignItemsKeyword is the keyword of `align-items` / `align-self` and their justify forms.
pub enum AlignItemsKeyword {
	start
	end
	flex_start
	flex_end
	self_start
	self_end
	center
	baseline
	stretch
}

// AlignItems is an `align-items`-style keyword with its overflow safety. It also
// stands for Taffy's `AlignSelf`, `JustifyItems` and `JustifySelf`.
pub struct AlignItems {
pub:
	keyword AlignItemsKeyword
	safety  AlignmentSafety
}

// align_stretch is unsafe `stretch`.
pub const align_stretch = AlignItems{.stretch, .unsafe}

// align_baseline is `baseline`.
pub const align_baseline = AlignItems{.baseline, .unsafe}

// is_safe reports the `safe` modifier.
@[inline]
pub fn (a AlignItems) is_safe() bool {
	return a.safety == .safe
}

// resolve_self_relative maps self-start / self-end to start / end against the item's
// own direction (only the inline axis flips).
fn (a AlignItems) resolve_self_relative(item_direction Direction, container_direction Direction, axis_is_inline bool) AlignItems {
	flip := axis_is_inline && item_direction != container_direction
	keyword := match a.keyword {
		.self_start {
			if flip { AlignItemsKeyword.end } else { AlignItemsKeyword.start }
		}
		.self_end {
			if flip { AlignItemsKeyword.start } else { AlignItemsKeyword.end }
		}
		else {
			a.keyword
		}
	}
	return AlignItems{keyword, a.safety}
}

// AlignContentKeyword is the keyword of `align-content` / `justify-content`.
pub enum AlignContentKeyword {
	start
	end
	flex_start
	flex_end
	center
	stretch
	space_between
	space_evenly
	space_around
}

// AlignContent is an `align-content`-style keyword with its overflow safety. It also
// stands for Taffy's `JustifyContent`.
pub struct AlignContent {
pub:
	keyword AlignContentKeyword
	safety  AlignmentSafety
}

// content_stretch is unsafe `stretch`.
pub const content_stretch = AlignContent{.stretch, .unsafe}

// content_flex_start is unsafe `flex-start`.
pub const content_flex_start = AlignContent{.flex_start, .unsafe}

// FlexDirection is the main axis and its direction.
pub enum FlexDirection {
	row
	column
	row_reverse
	column_reverse
}

// is_row reports a horizontal main axis.
@[inline]
pub fn (d FlexDirection) is_row() bool {
	return d == .row || d == .row_reverse
}

// is_column reports a vertical main axis.
@[inline]
pub fn (d FlexDirection) is_column() bool {
	return d == .column || d == .column_reverse
}

// is_reverse reports a reversed main axis.
@[inline]
pub fn (d FlexDirection) is_reverse() bool {
	return d == .row_reverse || d == .column_reverse
}

// main_axis returns the absolute main axis.
@[inline]
pub fn (d FlexDirection) main_axis() AbsoluteAxis {
	return if d.is_row() { .horizontal } else { .vertical }
}

// cross_axis returns the absolute cross axis.
@[inline]
pub fn (d FlexDirection) cross_axis() AbsoluteAxis {
	return if d.is_row() { .vertical } else { .horizontal }
}

// FlexWrap controls whether flex items wrap onto several lines.
pub enum FlexWrap {
	no_wrap
	wrap
	wrap_reverse
}

// Style is a node's layout style (Taffy's `Style`, limited to what Bevy sets).
// Optional alignment properties use `?` (unset means the algorithm default).
// `aspect_ratio` is width / height, or `none_f32`.
@[minify]
pub struct Style {
pub mut:
	display         Display = .flex
	box_sizing      BoxSizing
	direction       Direction
	overflow        OverflowPoint
	scrollbar_width f32
	contain         Contain
	position        Position
	inset           DimensionRect = dim_rect_auto
	size            DimensionSize
	min_size        DimensionSize
	max_size        DimensionSize
	aspect_ratio    f32 = none_f32
	margin          DimensionRect
	padding         DimensionRect
	border          DimensionRect
	align_items     ?AlignItems
	align_self      ?AlignItems
	justify_items   ?AlignItems
	justify_self    ?AlignItems
	align_content   ?AlignContent
	justify_content ?AlignContent
	gap             DimensionSize = DimensionSize{dim_zero, dim_zero}
	text_align      TextAlign
	flex_direction  FlexDirection
	flex_wrap       FlexWrap
	flex_basis      Dimension = dim_auto
	flex_grow       f32
	flex_shrink     f32 = 1.0
	// item_is_replaced marks a replaced element (Taffy's `item_is_replaced`);
	// Bevy leaves it false.
	item_is_replaced bool
	// Grid container properties (see grid_style.v)
	grid_template_rows    []GridTemplateComponent
	grid_template_columns []GridTemplateComponent
	grid_auto_rows        []TrackSizingFunction
	grid_auto_columns     []TrackSizingFunction
	grid_auto_flow        GridAutoFlow
	// Grid item properties
	grid_row    GridPlacementLine
	grid_column GridPlacementLine
}

// is_block reports `display: block` (Taffy's `CoreStyle::is_block`; flow-root is not).
@[inline]
pub fn (s &Style) is_block() bool {
	return s.display == .block
}

// box_sizing_adjustment is the padding plus border when sizes are content-box.
@[inline]
fn box_sizing_adjustment(box_sizing BoxSizing, padding_border_sum Size) Size {
	return if box_sizing == .content_box { padding_border_sum } else { size_zero }
}
