module feathers

import math as fmath
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.ui
import volery.pkg.ui_widgets

// The Feathers disclosure toggle, ported from Bevy 0.20
// `bevy_feathers/src/controls/disclosure_toggle.rs`.

// FeathersDisclosureToggle marks a toggle button showing a chevron that
// points right or down, used to expand or collapse a panel (Bevy's
// `FeathersDisclosureToggle`). It works like a checkbox and has a
// `ui.Checked` state; see `ui_widgets.Checkbox` for how to control it.
pub struct FeathersDisclosureToggle {}

// disclosure_toggle spawns a disclosure toggle holding a right-pointing
// chevron icon (Bevy's `FeathersDisclosureToggle` scene).
pub fn disclosure_toggle(mut c ecs.Commands) ecs.EntityCommands {
	t := c.spawn(ui.Node{
		width:           ui.px(12)
		height:          ui.px(12)
		display:         .flex
		align_items:     .center
		justify_content: .center
	})
		.insert(FeathersDisclosureToggle{})
		.insert(ui_widgets.Checkbox{})
		.insert(pointer_cursor(.pointer))
		.insert(FocusIndicator{})
		.insert(InheritableThemeTextColor{tokens.button_text})
		.insert(input_focus.TabIndex{0})
	icon(mut c, icons_chevron_right).insert(ecs.ChildOf{t.id()})
	return t
}

struct ToggleStyleChanged {
	checkbox ecs.Added[ui_widgets.Checkbox]
	checked  ecs.Added[ui.Checked]
	disabled ecs.Added[ui.InteractionDisabled]
}

struct ToggleStyleItem {
	entity     ecs.Entity
	disabled   ecs.Has[ui.InteractionDisabled]
	checked    ecs.Has[ui.Checked]
	text_color &InheritableThemeTextColor
	toggle     ecs.With[FeathersDisclosureToggle]
mut:
	transform ecs.Mut[ui.UiTransform]
}

struct ToggleStyleChangedItem {
	entity     ecs.Entity
	disabled   ecs.Has[ui.InteractionDisabled]
	checked    ecs.Has[ui.Checked]
	text_color &InheritableThemeTextColor
	toggle     ecs.With[FeathersDisclosureToggle]
	changed    ecs.Or[ToggleStyleChanged]
mut:
	transform ecs.Mut[ui.UiTransform]
}

// UpdateToggleStyles restyles disclosure toggles whose state changed (Bevy's
// `update_toggle_styles`).
struct UpdateToggleStyles {
mut:
	q_toggle ecs.Query[ToggleStyleChangedItem]
	commands ecs.Commands
}

fn (mut s UpdateToggleStyles) run() ! {
	for mut it in s.q_toggle.iter_mut() {
		set_toggle_styles(it.entity, it.disabled.value, it.checked.value, mut it.transform,
			it.text_color.token, mut s.commands)
	}
}

// UpdateToggleStylesRemove restyles disclosure toggles that lost
// `InteractionDisabled` or `Checked` (Bevy's `update_toggle_styles_remove`).
struct UpdateToggleStylesRemove {
mut:
	q_toggle         ecs.Query[ToggleStyleItem]
	removed_disabled ecs.RemovedComponents[ui.InteractionDisabled]
	removed_checked  ecs.RemovedComponents[ui.Checked]
	commands         ecs.Commands
}

fn (mut s UpdateToggleStylesRemove) run() ! {
	mut removed := s.removed_disabled.read()
	removed << s.removed_checked.read()
	for e in removed {
		mut it := s.q_toggle.get_mut(e) or { continue }
		set_toggle_styles(e, it.disabled.value, it.checked.value, mut it.transform, it.text_color.token, mut
			s.commands)
	}
}

fn set_toggle_styles(entity ecs.Entity, disabled bool, checked bool, mut transform ecs.Mut[ui.UiTransform], text_color tokens.ThemeToken, mut commands ecs.Commands) {
	// It's effectively the same color as the caption of a "plain" variant
	// tool button with an icon.
	new_text_color_token := if disabled { tokens.button_text_disabled } else { tokens.button_text }
	// Change icon color
	if new_text_color_token != text_color {
		commands.entity(entity).insert(InheritableThemeTextColor{new_text_color_token})
	}
	// A quarter turn when checked (Bevy's `Rot2::turn_fraction(0.25)`).
	transform.get_mut().rotation = if checked { f32(fmath.pi / 2) } else { f32(0) }
}

// DisclosureTogglePlugin adds the disclosure toggle style systems (Bevy's
// `DisclosureTogglePlugin`).
pub struct DisclosureTogglePlugin {}

// build adds the systems, chained, in `PickingSystems.last`.
pub fn (p DisclosureTogglePlugin) build(mut a app.App) {
	a.add_systems(app.pre_update, ecs.chain([ecs.system(UpdateToggleStyles{}),
		ecs.system(UpdateToggleStylesRemove{})]).in_set(ecs.set(picking.PickingSystems.last)))
}
