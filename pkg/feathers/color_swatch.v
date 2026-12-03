module feathers

import volery.pkg.app
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.feathers.palette
import volery.pkg.ui

// The Feathers colour swatch, ported from Bevy 0.20
// `bevy_feathers/src/controls/color_swatch.rs`.

// FeathersColorSwatch marks a colour swatch (Bevy's `FeathersColorSwatch`):
// the colour of its `ColorSwatchValue` drawn over the alpha pattern.
pub struct FeathersColorSwatch {}

// ColorSwatchProps are the props of `color_swatch` (Bevy's
// `FeathersColorSwatchProps`).
@[params]
pub struct ColorSwatchProps {
pub:
	// opaque_color_percentage is the percentage of the swatch, on the right,
	// that shows the opaque version of the colour.
	opaque_color_percentage f32
	corners                 RoundedCorners // rounded corners
	border_radius           f32 = 5 // the corner radius
}

// ColorSwatchValue is the swatch's colour, copied to the foreground
// children's background (Bevy's `ColorSwatchValue`).
pub struct ColorSwatchValue {
pub mut:
	color color.Color = color.color_white
}

// ColorSwatchFg marks the swatch foreground, the piece that displays the
// colour in front of the alpha pattern, so users can reach in and change it
// (Bevy's `ColorSwatchFg`).
pub struct ColorSwatchFg {}

// color_swatch spawns a colour swatch (Bevy's `FeathersColorSwatch` scene):
// the alpha pattern, a translucent foreground and, when
// `opaque_color_percentage` is positive, an opaque foreground on the right.
pub fn color_swatch(mut c ecs.Commands, props ColorSwatchProps) ecs.EntityCommands {
	s := c.spawn(ui.Node{
		height:        size_row_height
		min_width:     size_row_height
		border_radius: props.corners.to_border_radius(props.border_radius)
	})
		.insert(FeathersColorSwatch{})
		.insert(ColorSwatchValue{})
		.insert(AlphaPattern{})
	c.spawn(ui.Node{
		position_type: .absolute
		left:          ui.px(0)
		top:           ui.px(0)
		bottom:        ui.px(0)
		right:         ui.px(0)
		border_radius: props.corners.to_border_radius(props.border_radius)
	})
		.insert(ColorSwatchFg{})
		.insert(ui.BackgroundColor{palette.accent.with_alpha(0.5)})
		.insert(ecs.ChildOf{s.id()})
	if props.opaque_color_percentage > 0 {
		pct := if props.opaque_color_percentage > 100 {
			f32(100)
		} else {
			props.opaque_color_percentage
		}
		c.spawn(ui.Node{
			position_type: .absolute
			left:          ui.percent(100 - pct)
			top:           ui.px(0)
			bottom:        ui.px(0)
			right:         ui.px(0)
			// TODO (Bevy's): intersect with the corners prop
			border_radius: RoundedCorners.right.to_border_radius(props.border_radius)
		})
			.insert(ColorSwatchFg{})
			.insert(ui.BackgroundColor{palette.accent})
			.insert(ui.ZIndex{1})
			.insert(ecs.ChildOf{s.id()})
	}
	return s
}

struct SwatchColorItem {
	value    &ColorSwatchValue
	children &ecs.Children
	changed  ecs.Changed[ColorSwatchValue]
}

// UpdateSwatchColor copies `ColorSwatchValue` to the foreground children:
// the first one as is, the second one opaque (Bevy's `update_swatch_color`).
struct UpdateSwatchColor {
mut:
	q_swatch ecs.Query[SwatchColorItem]
	commands ecs.Commands
}

fn (mut s UpdateSwatchColor) run() ! {
	for it in s.q_swatch.iter() {
		kids := it.children.entities
		if kids.len > 0 {
			s.commands.entity(kids[0]).insert(ui.BackgroundColor{it.value.color})
		}
		if kids.len > 1 {
			s.commands.entity(kids[1]).insert(ui.BackgroundColor{it.value.color.with_alpha(1)})
		}
	}
}

// ColorSwatchPlugin adds the swatch colour system (Bevy's
// `ColorSwatchPlugin`).
pub struct ColorSwatchPlugin {}

// build adds `UpdateSwatchColor` to PostUpdate.
pub fn (p ColorSwatchPlugin) build(mut a app.App) {
	a.add_systems(app.post_update, ecs.system(UpdateSwatchColor{}))
}
