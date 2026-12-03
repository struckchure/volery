module feathers

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_widgets
import volery.pkg.window

// The Feathers button and tool button, ported from Bevy 0.20
// `bevy_feathers/src/controls/button.rs`.
//
// Bevy's scene components (`FeathersButton` with `FeathersButtonProps`,
// written in BSN) are constructor functions taking a `@[params]` struct and
// returning the button's `EntityCommands`; the scene list props (`caption`)
// are `Contents` functions spawning children under the given parent.

// Contents spawns children of `parent` (Bevy's `Box<dyn SceneList>` props).
pub type Contents = fn (mut c ecs.Commands, parent ecs.Entity)

// text_caption returns contents made of one `caption` (Bevy's
// `bsn! { @caption("…") }`).
pub fn text_caption(s string) Contents {
	return fn [s] (mut c ecs.Commands, parent ecs.Entity) {
		caption(mut c, s).insert(ecs.ChildOf{parent})
	}
}

// icon_caption returns contents made of one tinted `icon`.
pub fn icon_caption(image_path string) Contents {
	return fn [image_path] (mut c ecs.Commands, parent ecs.Entity) {
		icon(mut c, image_path).insert(ecs.ChildOf{parent})
	}
}

// spawn_contents spawns optional contents under `parent`.
fn spawn_contents(mut c ecs.Commands, parent ecs.Entity, contents ?Contents) {
	if f := contents {
		f(mut c, parent)
	}
}

// ButtonVariant is a button's colour variant; as a component it also marks
// the buttons the style systems update (Bevy's `ButtonVariant`).
pub enum ButtonVariant {
	normal  // the standard button appearance
	primary // a call-to-action button, such as a dialog's default button
	plain   // no background unless hovered or pressed
}

// ButtonVariant.selected returns `primary` when `selected`, else `normal`,
// for toggle or radio buttons (Bevy's `ButtonVariant::selected`).
pub fn ButtonVariant.selected(selected bool) ButtonVariant {
	return if selected { ButtonVariant.primary } else { ButtonVariant.normal }
}

// FeathersButton marks a Feathers button (Bevy's `FeathersButton`). It emits
// `ui_widgets.Activate` when clicked, or on Enter or Space while focused,
// unless `ui.InteractionDisabled` is present.
pub struct FeathersButton {}

// FeathersToolButton marks a smaller button for panel headers (Bevy's
// `FeathersToolButton`).
pub struct FeathersToolButton {}

// ButtonProps are the props of `button` and `tool_button` (Bevy's
// `FeathersButtonProps`).
@[params]
pub struct ButtonProps {
pub:
	caption ?Contents      // the label, laid out in a row
	variant ButtonVariant  // the colour variant
	corners RoundedCorners // which corners are rounded
}

// button spawns a button (Bevy's `FeathersButton` scene).
pub fn button(mut c ecs.Commands, props ButtonProps) ecs.EntityCommands {
	return spawn_button(mut c, props, ui.Node{
		height:          size_row_height
		justify_content: .center
		align_items:     .center
		padding:         ui.ui_rect_horizontal(ui.px(8))
		border_radius:   props.corners.to_border_radius(4)
	})
}

fn spawn_button(mut c ecs.Commands, props ButtonProps, node ui.Node) ecs.EntityCommands {
	b := c.spawn(node)
		.insert(FeathersButton{})
		.insert(ui_widgets.Button{})
		.insert(props.variant)
		.insert(picking.Hovered{})
		.insert(pointer_cursor(.pointer))
		.insert(input_focus.TabIndex{0})
		.insert(FocusIndicator{})
		.insert(ThemeBackgroundColor{tokens.button_bg})
		.insert(InheritableThemeTextColor{tokens.button_text})
		.insert(InheritableFont{
			font:      fonts_regular
			font_size: size_medium_font
			weight:    text.font_weight_normal
		})
	spawn_contents(mut c, b.id(), props.caption)
	return b
}

// tool_button spawns a smaller button for embedding in panel headers (Bevy's
// `FeathersToolButton` scene).
pub fn tool_button(mut c ecs.Commands, props ButtonProps) ecs.EntityCommands {
	return spawn_button(mut c, props, ui.Node{
		height:          size_row_height
		justify_content: .center
		align_items:     .center
		padding:         ui.ui_rect_horizontal(ui.px(4))
		min_width:       size_row_height
		border_radius:   props.corners.to_border_radius(4)
	}).insert(FeathersToolButton{})
}

// pointer_cursor returns an `EntityCursor` with a system cursor shape.
fn pointer_cursor(icon window.SystemCursorIcon) picking.EntityCursor {
	return picking.EntityCursor{
		cursor: window.CursorIcon(icon)
	}
}

struct ButtonStyleChanged {
	hovered  ecs.Changed[picking.Hovered]
	variant  ecs.Changed[ButtonVariant]
	pressed  ecs.Added[ui.Pressed]
	disabled ecs.Added[ui.InteractionDisabled]
}

struct ButtonStyleItem {
	entity     ecs.Entity
	variant    &ButtonVariant
	disabled   ecs.Has[ui.InteractionDisabled]
	pressed    ecs.Has[ui.Pressed]
	hovered    &picking.Hovered
	bg_color   &ThemeBackgroundColor
	font_color &InheritableThemeTextColor
}

struct ButtonStyleChangedItem {
	entity     ecs.Entity
	variant    &ButtonVariant
	disabled   ecs.Has[ui.InteractionDisabled]
	pressed    ecs.Has[ui.Pressed]
	hovered    &picking.Hovered
	bg_color   &ThemeBackgroundColor
	font_color &InheritableThemeTextColor
	changed    ecs.Or[ButtonStyleChanged]
}

// UpdateButtonStyles restyles buttons whose state changed (Bevy's
// `update_button_styles`).
struct UpdateButtonStyles {
mut:
	q_buttons ecs.Query[ButtonStyleChangedItem]
	commands  ecs.Commands
}

fn (mut s UpdateButtonStyles) run() ! {
	for it in s.q_buttons.iter() {
		set_button_styles(it.entity, *it.variant, it.disabled.value, it.pressed.value,
			it.hovered.hovered, it.bg_color.token, it.font_color.token, mut s.commands)
	}
}

// UpdateButtonStylesRemove restyles buttons that lost `Pressed` or
// `InteractionDisabled` (Bevy's `update_button_styles_remove`).
struct UpdateButtonStylesRemove {
mut:
	q_buttons        ecs.Query[ButtonStyleItem]
	removed_disabled ecs.RemovedComponents[ui.InteractionDisabled]
	removed_pressed  ecs.RemovedComponents[ui.Pressed]
	commands         ecs.Commands
}

fn (mut s UpdateButtonStylesRemove) run() ! {
	mut removed := s.removed_disabled.read()
	removed << s.removed_pressed.read()
	for e in removed {
		it := s.q_buttons.get(e) or { continue }
		set_button_styles(it.entity, *it.variant, it.disabled.value, it.pressed.value,
			it.hovered.hovered, it.bg_color.token, it.font_color.token, mut s.commands)
	}
}

fn button_bg_token(variant ButtonVariant, disabled bool, pressed bool, hovered bool) tokens.ThemeToken {
	return match variant {
		.normal {
			if disabled {
				tokens.button_bg_disabled
			} else if pressed {
				tokens.button_bg_pressed
			} else if hovered {
				tokens.button_bg_hover
			} else {
				tokens.button_bg
			}
		}
		.primary {
			if disabled {
				tokens.button_primary_bg_disabled
			} else if pressed {
				tokens.button_primary_bg_pressed
			} else if hovered {
				tokens.button_primary_bg_hover
			} else {
				tokens.button_primary_bg
			}
		}
		.plain {
			if disabled {
				tokens.button_plain_bg_disabled
			} else if pressed {
				tokens.button_plain_bg_pressed
			} else if hovered {
				tokens.button_plain_bg_hover
			} else {
				tokens.button_plain_bg
			}
		}
	}
}

fn button_text_token(variant ButtonVariant, disabled bool) tokens.ThemeToken {
	return if variant == .primary {
		if disabled { tokens.button_primary_text_disabled } else { tokens.button_primary_text }
	} else {
		if disabled { tokens.button_text_disabled } else { tokens.button_text }
	}
}

// disabled_cursor returns the cursor of a (dis)abled control.
fn disabled_cursor(disabled bool) picking.EntityCursor {
	return pointer_cursor(if disabled { .not_allowed } else { .pointer })
}

fn set_button_styles(e ecs.Entity, variant ButtonVariant, disabled bool, pressed bool, hovered bool, bg_color tokens.ThemeToken, font_color tokens.ThemeToken, mut commands ecs.Commands) {
	bg_token := button_bg_token(variant, disabled, pressed, hovered)
	font_color_token := button_text_token(variant, disabled)
	// Change background color
	if bg_color != bg_token {
		commands.entity(e).insert(ThemeBackgroundColor{bg_token})
	}
	// Change font color
	if font_color != font_color_token {
		commands.entity(e).insert(InheritableThemeTextColor{font_color_token})
	}
	// Change cursor shape
	commands.entity(e).insert(disabled_cursor(disabled))
}

// ButtonPlugin adds the button style systems (Bevy's `ButtonPlugin`).
pub struct ButtonPlugin {}

// build adds the systems in `PickingSystems.last`.
pub fn (p ButtonPlugin) build(mut a app.App) {
	a.add_systems(app.pre_update, ecs.group([ecs.system(UpdateButtonStyles{}),
		ecs.system(UpdateButtonStylesRemove{})]).in_set(ecs.set(picking.PickingSystems.last)))
}
