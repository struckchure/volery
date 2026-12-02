module ui

import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.math

// UI node components and style enums, ported from Bevy 0.20 `bevy_ui/src/ui_node.rs`.

// Display selects the layout algorithm for a node's children.
pub enum Display {
	flex
	grid
	block
	none
}

// BoxSizing selects whether `width` / `height` include padding and border.
pub enum BoxSizing {
	border_box
	content_box
}

// PositionType selects in-flow (relative) or absolute positioning.
pub enum PositionType {
	relative
	absolute
}

// OverflowAxis is how content overflows in one axis.
pub enum OverflowAxis {
	visible
	clip
	hidden
	scroll
}

// Overflow is the overflow in each axis.
pub struct Overflow {
pub mut:
	x OverflowAxis
	y OverflowAxis
}

// overflow_clip returns clipping in both axes.
pub fn overflow_clip() Overflow {
	return Overflow{.clip, .clip}
}

// overflow_scroll_y returns vertical scrolling.
pub fn overflow_scroll_y() Overflow {
	return Overflow{.visible, .scroll}
}

// is_visible reports visible overflow in both axes.
pub fn (o Overflow) is_visible() bool {
	return o.x == .visible && o.y == .visible
}

// VisualBox is the box an overflow clip starts from.
pub enum VisualBox {
	padding_box
	content_box
	border_box
}

// OverflowClipMargin is the clip box and its outward margin (logical pixels).
pub struct OverflowClipMargin {
pub mut:
	visual_box VisualBox
	margin     f32
}

// AlignItems is the default cross-axis alignment of a container's children.
pub enum AlignItems {
	default
	start
	start_safe
	end
	end_safe
	flex_start
	flex_start_safe
	flex_end
	flex_end_safe
	center
	center_safe
	baseline
	stretch
}

// JustifyItems is the default inline-axis alignment of grid children.
pub enum JustifyItems {
	default
	start
	start_safe
	end
	end_safe
	center
	center_safe
	baseline
	stretch
}

// AlignSelf overrides the parent's `align_items` for one child.
pub enum AlignSelf {
	auto
	start
	start_safe
	end
	end_safe
	flex_start
	flex_start_safe
	flex_end
	flex_end_safe
	center
	center_safe
	baseline
	stretch
}

// JustifySelf overrides the parent's `justify_items` for one grid child.
pub enum JustifySelf {
	auto
	start
	start_safe
	end
	end_safe
	center
	center_safe
	baseline
	stretch
}

// AlignContent distributes lines (flex) or tracks (grid) in the cross / block axis.
pub enum AlignContent {
	default
	start
	start_safe
	end
	end_safe
	flex_start
	flex_start_safe
	flex_end
	flex_end_safe
	center
	center_safe
	stretch
	space_between
	space_evenly
	space_around
}

// JustifyContent distributes items (flex) or tracks (grid) in the main / inline axis.
pub enum JustifyContent {
	default
	start
	start_safe
	end
	end_safe
	flex_start
	flex_start_safe
	flex_end
	flex_end_safe
	center
	center_safe
	stretch
	space_between
	space_evenly
	space_around
}

// InlineDirection is the inline base direction.
pub enum InlineDirection {
	ltr
	rtl
}

// FlexDirection is the main axis and its direction.
pub enum FlexDirection {
	row
	column
	row_reverse
	column_reverse
}

// FlexWrap controls whether flex items wrap.
pub enum FlexWrap {
	no_wrap
	wrap
	wrap_reverse
}

// GridAutoFlow controls how auto-placed grid items flow.
pub enum GridAutoFlow {
	row
	column
	row_dense
	column_dense
}

// TrackSizeKind is the kind of a grid track sizing function (Bevy's
// `MinTrackSizingFunction` / `MaxTrackSizingFunction` variants).
pub enum TrackSizeKind {
	auto
	px
	percent
	em
	rem
	vmin
	vmax
	vh
	vw
	min_content
	max_content
	fit_content_px
	fit_content_percent
	fraction
}

// TrackSize is a min or max track sizing function. `fit_content_*` and `fraction`
// are only valid as the max.
pub struct TrackSize {
pub:
	kind  TrackSizeKind
	value f32
}

// GridTrack is a track's `minmax(min, max)` (Bevy's `GridTrack`).
pub struct GridTrack {
pub:
	min TrackSize
	max TrackSize
}

// grid_px is a fixed track.
pub fn grid_px(v f32) GridTrack {
	return GridTrack{TrackSize{.px, v}, TrackSize{.px, v}}
}

// grid_percent is a track sized as a percentage of the container.
pub fn grid_percent(v f32) GridTrack {
	return GridTrack{TrackSize{.percent, v}, TrackSize{.percent, v}}
}

// grid_fr is a flexible track with an `auto` minimum.
pub fn grid_fr(v f32) GridTrack {
	return GridTrack{TrackSize{.auto, 0}, TrackSize{.fraction, v}}
}

// grid_flex is a flexible track with a zero minimum (`minmax(0, Nfr)`).
pub fn grid_flex(v f32) GridTrack {
	return GridTrack{TrackSize{.px, 0}, TrackSize{.fraction, v}}
}

// grid_auto is an `auto` track.
pub fn grid_auto() GridTrack {
	return GridTrack{TrackSize{.auto, 0}, TrackSize{.auto, 0}}
}

// grid_min_content is a `min-content` track.
pub fn grid_min_content() GridTrack {
	return GridTrack{TrackSize{.min_content, 0}, TrackSize{.min_content, 0}}
}

// grid_max_content is a `max-content` track.
pub fn grid_max_content() GridTrack {
	return GridTrack{TrackSize{.max_content, 0}, TrackSize{.max_content, 0}}
}

// grid_fit_content_px is a `fit-content(Npx)` track.
pub fn grid_fit_content_px(v f32) GridTrack {
	return GridTrack{TrackSize{.auto, 0}, TrackSize{.fit_content_px, v}}
}

// grid_minmax is a `minmax(min, max)` track.
pub fn grid_minmax(min TrackSize, max TrackSize) GridTrack {
	return GridTrack{min, max}
}

// GridTrackRepetitionKind is the count of a repeated track list.
pub enum GridTrackRepetitionKind {
	count
	auto_fill
	auto_fit
}

// RepeatedGridTrack is `repeat(count, tracks…)` (a single track when repeated once).
pub struct RepeatedGridTrack {
pub:
	repetition GridTrackRepetitionKind
	count      int = 1
	tracks     []GridTrack
}

// repeated returns `count` repetitions of `tracks`.
pub fn repeated(count int, tracks []GridTrack) RepeatedGridTrack {
	return RepeatedGridTrack{.count, count, tracks}
}

// single_track returns a template entry for one track.
pub fn single_track(t GridTrack) RepeatedGridTrack {
	return RepeatedGridTrack{.count, 1, [t]}
}

// GridPlacement is an item's placement in one grid axis (Bevy's `GridPlacement`):
// 1-based start and end lines (0 = unset, negative lines count from the end) and a
// span (0 = unset, meaning 1).
pub struct GridPlacement {
pub:
	start int
	span  int
	end   int
}

// grid_placement_start places at a start line.
pub fn grid_placement_start(line int) GridPlacement {
	return GridPlacement{
		start: line
	}
}

// grid_placement_span spans tracks from the auto-placed position.
pub fn grid_placement_span(span int) GridPlacement {
	return GridPlacement{
		span: span
	}
}

// grid_placement_start_span places at a start line, spanning tracks.
pub fn grid_placement_start_span(line int, span int) GridPlacement {
	return GridPlacement{
		start: line
		span:  span
	}
}

// grid_placement_start_end places between two lines.
pub fn grid_placement_start_end(start int, end int) GridPlacement {
	return GridPlacement{
		start: start
		end:   end
	}
}

// Node describes a UI node's layout style (Bevy's `Node`). Values are logical pixels.
@[minify]
pub struct Node {
pub mut:
	display               Display
	box_sizing            BoxSizing
	position_type         PositionType
	overflow              Overflow
	scrollbar_width       f32
	overflow_clip_margin  OverflowClipMargin
	left                  Val = val_auto
	right                 Val = val_auto
	top                   Val = val_auto
	bottom                Val = val_auto
	width                 Val = val_auto
	height                Val = val_auto
	min_width             Val = val_auto
	min_height            Val = val_auto
	max_width             Val = val_auto
	max_height            Val = val_auto
	aspect_ratio          ?f32
	align_items           AlignItems
	justify_items         JustifyItems
	align_self            AlignSelf
	justify_self          JustifySelf
	align_content         AlignContent
	justify_content       JustifyContent
	direction             InlineDirection
	margin                UiRect
	padding               UiRect
	border                UiRect
	border_radius         BorderRadius
	flex_direction        FlexDirection
	flex_wrap             FlexWrap
	flex_grow             f32
	flex_shrink           f32 = 1
	flex_basis            Val = val_auto
	row_gap               Val = val_zero
	column_gap            Val = val_zero
	grid_auto_flow        GridAutoFlow
	grid_template_rows    []RepeatedGridTrack
	grid_template_columns []RepeatedGridTrack
	grid_auto_rows        []GridTrack
	grid_auto_columns     []GridTrack
	grid_row              GridPlacement
	grid_column           GridPlacement
}

// required returns the components a node requires (Bevy's `#[require]`; Bevy's
// `FocusPolicy` arrives with picking in Phase 9).
pub fn (n Node) required() []ecs.Required {
	return [ecs.require(ComputedNode{}), ecs.require(ComputedStackIndex{}), ecs.require(ContentSize{}),
		ecs.require(ComputedUiTargetCamera{}), ecs.require(ComputedUiRenderTargetInfo{}),
		ecs.require(UiTransform{}), ecs.require(BackgroundColor{}), ecs.require(BorderColor{}),
		ecs.require(ScrollPosition{}), ecs.require(camera.Visibility.inherited), ecs.require(ZIndex{}),
		ecs.require(EmSize{})]
}

// ComputedNode is a node's computed geometry in physical pixels (Bevy's `ComputedNode`).
pub struct ComputedNode {
pub mut:
	size                 math.Vec2
	content_size         math.Vec2
	scrollbar_size       math.Vec2
	scroll_position      math.Vec2
	outline_width        f32
	outline_offset       f32
	unrounded_size       math.Vec2
	border               BorderRect
	border_radius        ResolvedBorderRadius
	padding              BorderRect
	inverse_scale_factor f32 = 1
	em_size              f32 = default_rem_size_px
	rem_size             f32 = default_rem_size_px
}

// is_empty reports a node with zero area.
pub fn (n &ComputedNode) is_empty() bool {
	return n.size.x <= 0 || n.size.y <= 0
}

// content_inset is the border plus padding plus scrollbar gutter.
pub fn (n &ComputedNode) content_inset() BorderRect {
	mut r := n.border + n.padding
	r.max_inset = r.max_inset + n.scrollbar_size
	return r
}

// border_box is the node's rect centred on its origin.
pub fn (n &ComputedNode) border_box() math.Rect {
	return math.rect_from_center_size(math.vec2(0, 0), n.size)
}

// padding_box is the border box minus the border.
pub fn (n &ComputedNode) padding_box() math.Rect {
	mut r := n.border_box()
	r.min = r.min + n.border.min_inset
	r.max = r.max - n.border.max_inset
	return r
}

// content_box is the border box minus border, padding and scrollbars.
pub fn (n &ComputedNode) content_box() math.Rect {
	mut r := n.border_box()
	inset := n.content_inset()
	r.min = r.min + inset.min_inset
	r.max = r.max - inset.max_inset
	return r
}

// resolve_clip_rect is the rect this node clips its children to, in node-local
// coordinates; visible axes are unbounded.
pub fn (n &ComputedNode) resolve_clip_rect(overflow Overflow, margin OverflowClipMargin) math.Rect {
	mut r := math.rect_from_center_size(math.vec2(0, 0), n.size)
	inset := match margin.visual_box {
		.border_box { BorderRect{} }
		.content_box { n.content_inset() }
		.padding_box { n.border }
	}
	r = r.inflate(max_f32_(margin.margin, 0) / n.inverse_scale_factor)
	r.min = r.min + inset.min_inset
	r.max = r.max - inset.max_inset
	inf := f32(3.40282347e+38) * 2
	if overflow.x == .visible {
		r.min.x = -inf
		r.max.x = inf
	}
	if overflow.y == .visible {
		r.min.y = -inf
		r.max.y = inf
	}
	return r
}

// ComputedStackIndex is the node's position in the UI stack (draw order).
pub struct ComputedStackIndex {
pub mut:
	index u32
}

// ZIndex orders a node among its siblings.
pub struct ZIndex {
pub mut:
	z int
}

// GlobalZIndex makes a node a stack root ordered among all roots.
pub struct GlobalZIndex {
pub mut:
	z int
}

// ScrollPosition is the scroll offset of a scrolling node (logical pixels).
pub struct ScrollPosition {
pub mut:
	offset math.Vec2
}

// IgnoreScroll makes a child ignore its parent's scroll position per axis.
pub struct IgnoreScroll {
pub mut:
	x bool
	y bool
}

// LayoutConfig controls layout of a node and its descendants.
pub struct LayoutConfig {
pub mut:
	use_rounding bool = true
}

// FixedNode lays a node out as a root, independently of its parent.
pub struct FixedNode {}

// required returns the components a fixed node requires.
pub fn (f FixedNode) required() []ecs.Required {
	return [ecs.require(Node{})]
}

// OverrideClip makes a node ignore its inherited clip.
pub struct OverrideClip {}

// Outline is drawn around a node's border box.
pub struct Outline {
pub mut:
	width  Val         = px(1)
	offset Val         = val_zero
	color  color.Color = color.color_white
}

// BackgroundColor is a node's fill colour.
pub struct BackgroundColor {
pub mut:
	color color.Color = color.color_none
}

// BorderColor is the colour of each side of a node's border.
pub struct BorderColor {
pub mut:
	top    color.Color = color.color_none
	right  color.Color = color.color_none
	bottom color.Color = color.color_none
	left   color.Color = color.color_none
}

// border_color_all returns a border colour of `c` on every side.
pub fn border_color_all(c color.Color) BorderColor {
	return BorderColor{c, c, c, c}
}

// UiTargetCamera renders a UI root (and its descendants) with a specific camera.
pub struct UiTargetCamera {
pub:
	entity ecs.Entity
}

// IsDefaultUiCamera marks the camera that renders UI roots without a target camera.
pub struct IsDefaultUiCamera {}

// ComputedUiTargetCamera is the camera a node is rendered with (propagated).
pub struct ComputedUiTargetCamera {
pub mut:
	camera ?ecs.Entity
}

// ComputedUiRenderTargetInfo is the scale factor and physical size of the node's
// render target (propagated).
pub struct ComputedUiRenderTargetInfo {
pub mut:
	scale_factor  f32 = 1
	physical_size math.UVec2
}

// logical_size is the target size in logical pixels.
pub fn (c &ComputedUiRenderTargetInfo) logical_size() math.Vec2 {
	return math.vec2(f32(c.physical_size.x) / c.scale_factor, f32(c.physical_size.y) / c.scale_factor)
}

// UiScale scales all UI (resource).
pub struct UiScale {
pub mut:
	scale f32 = 1
}

// default_rem_size_px is Bevy's `DEFAULT_REM_SIZE_PX`.
pub const default_rem_size_px = f32(20)

// RemSize is the root font size in logical pixels that `Rem` values scale
// (Bevy's `bevy_text::RemSize` resource). It moves to `volery.pkg.text` when
// the text track lands.
pub struct RemSize {
pub mut:
	size f32 = default_rem_size_px
}

// EmSize is a node's font size in logical pixels (Bevy's `bevy_text::EmSize`).
pub struct EmSize {
pub mut:
	size f32 = default_rem_size_px
}

// CalculatedClipRect is one clip rect in the local space of the node that set it.
pub struct CalculatedClipRect {
pub mut:
	rect                math.Rect
	world_to_clip_local math.Affine2 = math.affine2_identity
}

// CalculatedClip is the intersection of the clip rects inherited by a node (Bevy's
// `CalculatedClip`): a node is visible where every rect contains the point mapped
// into that rect's space.
pub struct CalculatedClip {
pub mut:
	rects         []CalculatedClipRect
	fully_clipped bool
}

// is_fully_clipped reports a node clipped away entirely.
pub fn (c &CalculatedClip) is_fully_clipped() bool {
	return c.fully_clipped
}

// contains_point reports whether a world-space point is inside every clip rect.
pub fn (c &CalculatedClip) contains_point(point math.Vec2) bool {
	if c.fully_clipped {
		return false
	}
	for r in c.rects {
		if !r.rect.contains(r.world_to_clip_local.transform_point2(point)) {
			return false
		}
	}
	return true
}

fn (a &CalculatedClip) equals(b &CalculatedClip) bool {
	if a.fully_clipped != b.fully_clipped || a.rects.len != b.rects.len {
		return false
	}
	for i in 0 .. a.rects.len {
		if a.rects[i].rect != b.rects[i].rect
			|| a.rects[i].world_to_clip_local != b.rects[i].world_to_clip_local {
			return false
		}
	}
	return true
}
