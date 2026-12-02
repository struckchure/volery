module feathers

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.text
import volery.pkg.ui

// Containers: passive widgets that hold other widgets, ported from Bevy 0.20
// `bevy_feathers/src/containers/` (`flex_spacer.rs`, `group.rs`, `pane.rs`,
// `subpane.rs`).

fn regular_font() InheritableFont {
	return InheritableFont{
		font:      fonts_regular
		font_size: size_medium_font
		weight:    text.font_weight_normal
	}
}

fn context(level SurfaceLevel) app.Propagate[ThemeContext] {
	return app.Propagate[ThemeContext]{ThemeContext{level}}
}

// flex_spacer spawns an invisible node with a positive `flex_grow`, used as
// a gap in containers (Bevy's `flex_spacer`).
pub fn flex_spacer(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		flex_grow: 1
	})
}

// group spawns a group (Bevy's `group`).
pub fn group(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		display:        .flex
		flex_direction: .column
		align_items:    .stretch
		border:         ui.ui_rect_all(ui.px(1))
		border_radius:  ui.border_radius_all(ui.px(4))
	})
		.insert(ThemeBackgroundColor{tokens.group_bg})
		.insert(ThemeBorderColor{tokens.group_border})
		.insert(context(.highest))
}

// group_header spawns a group header (Bevy's `group_header`).
pub fn group_header(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		display:         .flex
		flex_direction:  .row
		align_items:     .center
		justify_content: .space_between
		padding:         ui.ui_rect_horizontal(ui.px(10))
		min_height:      size_header_height
		column_gap:      ui.px(4)
	})
		.insert(InheritableThemeTextColor{tokens.group_header_text})
		.insert(regular_font())
}

// group_body spawns a group body (Bevy's `group_body`).
pub fn group_body(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		display:        .flex
		flex_direction: .column
		row_gap:        ui.px(4)
		padding:        ui.ui_rect_all(ui.px(6))
	})
		.insert(InheritableThemeTextColor{tokens.group_header_text})
		.insert(regular_font())
}

// pane spawns a standard pane (Bevy's `pane`).
pub fn pane(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		display:        .flex
		flex_direction: .column
		align_items:    .stretch
	})
}

// pane_header spawns a pane header (Bevy's `pane_header`).
pub fn pane_header(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		display:         .flex
		flex_direction:  .row
		align_items:     .center
		justify_content: .space_between
		padding:         ui.ui_rect_all(ui.px(6))
		border:          ui.UiRect{
			left:  ui.px(1)
			top:   ui.px(1)
			right: ui.px(1)
		}
		min_height:      size_header_height
		column_gap:      ui.px(6)
		border_radius:   RoundedCorners.top.to_border_radius(4)
	})
		.insert(ThemeBackgroundColor{tokens.pane_header_bg})
		.insert(ThemeBorderColor{tokens.pane_header_border})
		.insert(InheritableThemeTextColor{tokens.pane_header_text})
		.insert(context(.base))
		.insert(regular_font())
}

// pane_header_divider spawns a vertical divider between groups of widgets
// in a pane header (Bevy's `pane_header_divider`).
pub fn pane_header_divider(mut c ecs.Commands) ecs.EntityCommands {
	d := c.spawn(ui.Node{
		width:      ui.px(1)
		align_self: .stretch
	})
	// An absolutely positioned child extends the divider into the header's
	// padding.
	c.spawn(ui.Node{
		position_type: .absolute
		left:          ui.px(0)
		right:         ui.px(0)
		top:           ui.px(-6)
		bottom:        ui.px(-6)
	})
		.insert(ThemeBackgroundColor{tokens.pane_header_divider})
		.insert(ecs.ChildOf{d.id()})
	return d
}

// pane_body spawns a pane body (Bevy's `pane_body`).
pub fn pane_body(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		display:        .flex
		flex_direction: .column
		row_gap:        ui.px(4)
		padding:        ui.ui_rect_all(ui.px(6))
		border_radius:  RoundedCorners.bottom.to_border_radius(4)
	})
		.insert(context(.higher))
		.insert(ThemeBackgroundColor{tokens.pane_body_bg})
}

// subpane spawns a sub-pane (Bevy's `subpane`).
pub fn subpane(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		display:        .flex
		flex_direction: .column
		align_items:    .stretch
	})
}

// subpane_header spawns a sub-pane header (Bevy's `subpane_header`).
pub fn subpane_header(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		display:         .flex
		flex_direction:  .row
		align_items:     .center
		justify_content: .space_between
		border:          ui.UiRect{
			left:  ui.px(1)
			top:   ui.px(1)
			right: ui.px(1)
		}
		padding:         ui.ui_rect_horizontal(ui.px(10))
		min_height:      size_header_height
		column_gap:      ui.px(4)
		border_radius:   RoundedCorners.top.to_border_radius(4)
	})
		.insert(ThemeBackgroundColor{tokens.subpane_header_bg})
		.insert(ThemeBorderColor{tokens.subpane_header_border})
		.insert(InheritableThemeTextColor{tokens.subpane_header_text})
		.insert(context(.highest))
		.insert(regular_font())
}

// subpane_body spawns a sub-pane body (Bevy's `subpane_body`).
pub fn subpane_body(mut c ecs.Commands) ecs.EntityCommands {
	return c.spawn(ui.Node{
		display:        .flex
		flex_direction: .column
		border:         ui.UiRect{
			left:   ui.px(1)
			right:  ui.px(1)
			bottom: ui.px(1)
		}
		row_gap:        ui.px(4)
		padding:        ui.ui_rect_all(ui.px(6))
		border_radius:  RoundedCorners.bottom.to_border_radius(4)
	})
		.insert(ThemeBackgroundColor{tokens.subpane_body_bg})
		.insert(ThemeBorderColor{tokens.subpane_body_border})
		.insert(context(.higher))
		.insert(regular_font())
}
