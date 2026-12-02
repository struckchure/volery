module ui

import math as stdmath
import volery.pkg.math
import volery.pkg.ui.layout

// Node to layout style conversion, ported from Bevy 0.20 `bevy_ui/src/layout/convert.rs`.

// LayoutContext is what lengths resolve against: the scale factor, the target's
// physical size and the font sizes in logical pixels.
pub struct LayoutContext {
pub:
	scale_factor  f32 = 1
	physical_size math.Vec2
	em_size       f32 = default_rem_size_px
	rem_size      f32 = default_rem_size_px
}

fn (v Val) into_length_percentage_auto(c &LayoutContext) layout.Dimension {
	return match v.kind {
		.auto { layout.dim_auto }
		.percent { layout.percent(v.value / 100) }
		.px { layout.length(c.scale_factor * v.value) }
		.vmin { layout.length(min_f32(c.physical_size.x, c.physical_size.y) * v.value / 100) }
		.vmax { layout.length(max_f32_(c.physical_size.x, c.physical_size.y) * v.value / 100) }
		.vw { layout.length(c.physical_size.x * v.value / 100) }
		.vh { layout.length(c.physical_size.y * v.value / 100) }
		.em { layout.length(c.scale_factor * v.value * c.em_size) }
		.rem { layout.length(c.scale_factor * v.value * c.rem_size) }
	}
}

fn (v Val) into_length_percentage(c &LayoutContext) layout.Dimension {
	if v.kind == .auto {
		return layout.length(0)
	}
	return v.into_length_percentage_auto(c)
}

// into_length_percentage_for_border snaps a non-zero length border to whole
// physical pixels, at least one (css-values-4 "snap a length as a border width").
fn (v Val) into_length_percentage_for_border(c &LayoutContext) layout.Dimension {
	d := v.into_length_percentage(c)
	if d.kind == .length && d.value > 0 {
		return layout.length(max_f32_(f32(stdmath.floor(d.value)), 1))
	}
	return d
}

fn (r UiRect) to_layout(c &LayoutContext, f fn (Val, &LayoutContext) layout.Dimension) layout.DimensionRect {
	return layout.DimensionRect{f(r.left, c), f(r.right, c), f(r.top, c), f(r.bottom, c)}
}

fn lpa(v Val, c &LayoutContext) layout.Dimension {
	return v.into_length_percentage_auto(c)
}

fn lp(v Val, c &LayoutContext) layout.Dimension {
	return v.into_length_percentage(c)
}

fn lp_border(v Val, c &LayoutContext) layout.Dimension {
	return v.into_length_percentage_for_border(c)
}

// from_node converts a node's style to a layout style (Bevy's `convert::from_node`).
pub fn from_node(node &Node, c &LayoutContext) layout.Style {
	return layout.Style{
		display:               match node.display {
			.flex { .flex }
			.grid { .grid }
			.block { .block }
			.none { .none }
		}
		box_sizing:            if node.box_sizing == .border_box {
			.border_box
		} else {
			.content_box
		}
		overflow:              layout.OverflowPoint{overflow_axis(node.overflow.x), overflow_axis(node.overflow.y)}
		scrollbar_width:       node.scrollbar_width * c.scale_factor
		position:              if node.position_type == .relative { .relative } else { .absolute }
		flex_direction:        match node.flex_direction {
			.row { .row }
			.column { .column }
			.row_reverse { .row_reverse }
			.column_reverse { .column_reverse }
		}
		flex_wrap:             match node.flex_wrap {
			.no_wrap { .no_wrap }
			.wrap { .wrap }
			.wrap_reverse { .wrap_reverse }
		}
		align_items:           align_items(node.align_items)
		justify_items:         justify_items(node.justify_items)
		align_self:            align_self(node.align_self)
		justify_self:          justify_self(node.justify_self)
		align_content:         align_content(node.align_content)
		justify_content:       justify_content(node.justify_content)
		direction:             if node.direction == .ltr { .ltr } else { .rtl }
		inset:                 layout.DimensionRect{lpa(node.left, c), lpa(node.right, c), lpa(node.top, c), lpa(node.bottom, c)}
		margin:                node.margin.to_layout(c, lpa)
		padding:               node.padding.to_layout(c, lp)
		border:                node.border.to_layout(c, lp_border)
		flex_grow:             node.flex_grow
		flex_shrink:           node.flex_shrink
		flex_basis:            lpa(node.flex_basis, c)
		size:                  layout.DimensionSize{lpa(node.width, c), lpa(node.height, c)}
		min_size:              layout.DimensionSize{lpa(node.min_width, c), lpa(node.min_height, c)}
		max_size:              layout.DimensionSize{lpa(node.max_width, c), lpa(node.max_height, c)}
		aspect_ratio:          node.aspect_ratio or { layout.none_f32 }
		gap:                   layout.DimensionSize{lp(node.column_gap, c), lp(node.row_gap, c)}
		grid_auto_flow:        match node.grid_auto_flow {
			.row { .row }
			.column { .column }
			.row_dense { .row_dense }
			.column_dense { .column_dense }
		}
		grid_template_rows:    node.grid_template_rows.map(it.into_layout(c))
		grid_template_columns: node.grid_template_columns.map(it.into_layout(c))
		grid_auto_rows:        node.grid_auto_rows.map(it.into_layout(c))
		grid_auto_columns:     node.grid_auto_columns.map(it.into_layout(c))
		grid_row:              node.grid_row.into_layout()
		grid_column:           node.grid_column.into_layout()
	}
}

fn overflow_axis(a OverflowAxis) layout.Overflow {
	return match a {
		.visible { .visible }
		.clip { .clip }
		.hidden { .hidden }
		.scroll { .scroll }
	}
}

fn align_items(v AlignItems) ?layout.AlignItems {
	return match v {
		.default { none }
		.start { layout.AlignItems{.start, .unsafe} }
		.start_safe { layout.AlignItems{.start, .safe} }
		.end { layout.AlignItems{.end, .unsafe} }
		.end_safe { layout.AlignItems{.end, .safe} }
		.flex_start { layout.AlignItems{.flex_start, .unsafe} }
		.flex_start_safe { layout.AlignItems{.flex_start, .safe} }
		.flex_end { layout.AlignItems{.flex_end, .unsafe} }
		.flex_end_safe { layout.AlignItems{.flex_end, .safe} }
		.center { layout.AlignItems{.center, .unsafe} }
		.center_safe { layout.AlignItems{.center, .safe} }
		.baseline { layout.AlignItems{.baseline, .unsafe} }
		.stretch { layout.AlignItems{.stretch, .unsafe} }
	}
}

fn justify_items(v JustifyItems) ?layout.AlignItems {
	return match v {
		.default { none }
		.start { layout.AlignItems{.start, .unsafe} }
		.start_safe { layout.AlignItems{.start, .safe} }
		.end { layout.AlignItems{.end, .unsafe} }
		.end_safe { layout.AlignItems{.end, .safe} }
		.center { layout.AlignItems{.center, .unsafe} }
		.center_safe { layout.AlignItems{.center, .safe} }
		.baseline { layout.AlignItems{.baseline, .unsafe} }
		.stretch { layout.AlignItems{.stretch, .unsafe} }
	}
}

fn align_self(v AlignSelf) ?layout.AlignItems {
	return match v {
		.auto { none }
		.start { layout.AlignItems{.start, .unsafe} }
		.start_safe { layout.AlignItems{.start, .safe} }
		.end { layout.AlignItems{.end, .unsafe} }
		.end_safe { layout.AlignItems{.end, .safe} }
		.flex_start { layout.AlignItems{.flex_start, .unsafe} }
		.flex_start_safe { layout.AlignItems{.flex_start, .safe} }
		.flex_end { layout.AlignItems{.flex_end, .unsafe} }
		.flex_end_safe { layout.AlignItems{.flex_end, .safe} }
		.center { layout.AlignItems{.center, .unsafe} }
		.center_safe { layout.AlignItems{.center, .safe} }
		.baseline { layout.AlignItems{.baseline, .unsafe} }
		.stretch { layout.AlignItems{.stretch, .unsafe} }
	}
}

fn justify_self(v JustifySelf) ?layout.AlignItems {
	return match v {
		.auto { none }
		.start { layout.AlignItems{.start, .unsafe} }
		.start_safe { layout.AlignItems{.start, .safe} }
		.end { layout.AlignItems{.end, .unsafe} }
		.end_safe { layout.AlignItems{.end, .safe} }
		.center { layout.AlignItems{.center, .unsafe} }
		.center_safe { layout.AlignItems{.center, .safe} }
		.baseline { layout.AlignItems{.baseline, .unsafe} }
		.stretch { layout.AlignItems{.stretch, .unsafe} }
	}
}

fn align_content(v AlignContent) ?layout.AlignContent {
	return match v {
		.default { none }
		.start { layout.AlignContent{.start, .unsafe} }
		.start_safe { layout.AlignContent{.start, .safe} }
		.end { layout.AlignContent{.end, .unsafe} }
		.end_safe { layout.AlignContent{.end, .safe} }
		.flex_start { layout.AlignContent{.flex_start, .unsafe} }
		.flex_start_safe { layout.AlignContent{.flex_start, .safe} }
		.flex_end { layout.AlignContent{.flex_end, .unsafe} }
		.flex_end_safe { layout.AlignContent{.flex_end, .safe} }
		.center { layout.AlignContent{.center, .unsafe} }
		.center_safe { layout.AlignContent{.center, .safe} }
		.stretch { layout.AlignContent{.stretch, .unsafe} }
		.space_between { layout.AlignContent{.space_between, .unsafe} }
		.space_evenly { layout.AlignContent{.space_evenly, .unsafe} }
		.space_around { layout.AlignContent{.space_around, .unsafe} }
	}
}

fn justify_content(v JustifyContent) ?layout.AlignContent {
	return match v {
		.default { none }
		.start { layout.AlignContent{.start, .unsafe} }
		.start_safe { layout.AlignContent{.start, .safe} }
		.end { layout.AlignContent{.end, .unsafe} }
		.end_safe { layout.AlignContent{.end, .safe} }
		.flex_start { layout.AlignContent{.flex_start, .unsafe} }
		.flex_start_safe { layout.AlignContent{.flex_start, .safe} }
		.flex_end { layout.AlignContent{.flex_end, .unsafe} }
		.flex_end_safe { layout.AlignContent{.flex_end, .safe} }
		.center { layout.AlignContent{.center, .unsafe} }
		.center_safe { layout.AlignContent{.center, .safe} }
		.stretch { layout.AlignContent{.stretch, .unsafe} }
		.space_between { layout.AlignContent{.space_between, .unsafe} }
		.space_evenly { layout.AlignContent{.space_evenly, .unsafe} }
		.space_around { layout.AlignContent{.space_around, .unsafe} }
	}
}

fn (t TrackSize) into_layout(c &LayoutContext) layout.Dimension {
	return match t.kind {
		.px { px(t.value).into_length_percentage(c) }
		.percent { percent(t.value).into_length_percentage(c) }
		.em { em(t.value).into_length_percentage(c) }
		.rem { rem(t.value).into_length_percentage(c) }
		.vmin { vmin(t.value).into_length_percentage(c) }
		.vmax { vmax(t.value).into_length_percentage(c) }
		.vh { vh(t.value).into_length_percentage(c) }
		.vw { vw(t.value).into_length_percentage(c) }
		.auto { layout.dim_auto }
		.min_content { layout.Dimension{.min_content, 0} }
		.max_content { layout.Dimension{.max_content, 0} }
		.fit_content_px {
			layout.Dimension{.fit_content_px, px(t.value).into_length_percentage(c).value}
		}
		.fit_content_percent { layout.Dimension{.fit_content_percent, t.value / 100} }
		.fraction { layout.fr(t.value) }
	}
}

fn (t GridTrack) into_layout(c &LayoutContext) layout.TrackSizingFunction {
	return layout.minmax(t.min.into_layout(c), t.max.into_layout(c))
}

fn (r RepeatedGridTrack) into_layout(c &LayoutContext) layout.GridTemplateComponent {
	tracks := r.tracks.map(it.into_layout(c))
	if r.tracks.len == 1 && r.repetition == .count && r.count == 1 {
		return tracks[0]
	}
	return layout.GridTemplateRepetition{
		kind:   match r.repetition {
			.count { layout.RepetitionKind.count }
			.auto_fill { .auto_fill }
			.auto_fit { .auto_fit }
		}
		count:  r.count
		tracks: tracks
	}
}

// into_layout is Bevy's `From<GridPlacement> for Line<taffy::GridPlacement>`.
fn (p GridPlacement) into_layout() layout.GridPlacementLine {
	span := if p.span > 0 { p.span } else { 1 }
	if p.start != 0 && p.end != 0 {
		return layout.GridPlacementLine{layout.grid_line(p.start), layout.grid_line(p.end)}
	}
	if p.start != 0 {
		return layout.GridPlacementLine{layout.grid_line(p.start), layout.grid_span(span)}
	}
	if p.end != 0 {
		return layout.GridPlacementLine{layout.grid_span(span), layout.grid_line(p.end)}
	}
	return layout.GridPlacementLine{layout.grid_span(span), layout.grid_auto}
}
