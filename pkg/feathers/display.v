module feathers

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.text
import volery.pkg.ui

// Static widgets that only display data, ported from Bevy 0.20
// `bevy_feathers/src/display/` (`label.rs`, `icon.rs`). Bevy's scene
// functions are functions spawning through `Commands` and returning the
// entity's commands.

// caption spawns a caption, such as a button's (Bevy's `caption`): text that
// inherits the theme's font and colour.
pub fn caption(mut c ecs.Commands, s string) ecs.EntityCommands {
	return c.spawn(ui.Text{s}).insert(ThemedText{})
}

fn label_with(mut c ecs.Commands, s string, size text.FontSize, token tokens.ThemeToken) ecs.EntityCommands {
	ec := c.spawn(ui.Text{s})
		.insert(app.PropagateOver[text.TextFont]{})
		.insert(ThemeTextColor{token})
	return insert_text_font(ec, fonts_regular, size, text.font_weight_normal)
}

// label spawns a text label (Bevy's `label`).
pub fn label(mut c ecs.Commands, s string) ecs.EntityCommands {
	return label_with(mut c, s, size_medium_font, tokens.text_main)
}

// label_dim spawns a text label with a dimmed colour (Bevy's `label_dim`).
pub fn label_dim(mut c ecs.Commands, s string) ecs.EntityCommands {
	return label_with(mut c, s, size_medium_font, tokens.text_dim)
}

// label_small spawns a small text label, used for field captions (Bevy's
// `label_small`).
pub fn label_small(mut c ecs.Commands, s string) ecs.EntityCommands {
	return label_with(mut c, s, size_extra_small_font, tokens.text_main)
}

// ThemedIcon tints an icon's `ImageNode` with the text colour (Bevy's
// `ThemedIcon`).
pub struct ThemedIcon {}

// required adds `ThemedText`.
pub fn (t ThemedIcon) required() []ecs.Required {
	return [ecs.require(ThemedText{})]
}

// insert_image_node queues inserting an `ImageNode` loaded from `path`.
pub fn insert_image_node(ec ecs.EntityCommands, path string) ecs.EntityCommands {
	return ec.queue_command(InsertImageNode{path})
}

struct InsertImageNode {
	path string
}

fn (c InsertImageNode) apply(e ecs.Entity, mut w ecs.World) ! {
	w.insert(e, ui.ImageNode{
		image: load_image(world_asset_server(w), c.path)
	})!
}

// icon spawns an icon tinted by the text colour (Bevy's `icon`).
pub fn icon(mut c ecs.Commands, image_path string) ecs.EntityCommands {
	ec := c.spawn(ui.Node{
		height: ui.px(14)
	})
		.insert(ThemedIcon{})
	return insert_image_node(ec, image_path)
}

// icon_untinted spawns an icon that keeps its colours (Bevy's
// `icon_untinted`).
pub fn icon_untinted(mut c ecs.Commands, image_path string) ecs.EntityCommands {
	ec := c.spawn(ui.Node{
		height: ui.px(14)
	})
	return insert_image_node(ec, image_path)
}

struct ThemedIconItem {
	color   &text.TextColor
	themed  ecs.With[ThemedIcon]
	changed ecs.Changed[text.TextColor]
mut:
	image ecs.Mut[ui.ImageNode]
}

// UpdateThemedIcons tints icons with their inherited text colour (Bevy's
// `update_themed_icons`).
struct UpdateThemedIcons {
mut:
	q_icons ecs.Query[ThemedIconItem]
}

fn (mut s UpdateThemedIcons) run() ! {
	for mut it in s.q_icons.iter_mut() {
		if it.image.get().color != it.color.color {
			it.image.get_mut().color = it.color.color
		}
	}
}
