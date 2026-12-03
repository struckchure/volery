module feathers

import math as fmath
import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_widgets

// The Feathers checkbox, ported from Bevy 0.20
// `bevy_feathers/src/controls/checkbox.rs`.

// FeathersCheckbox marks a Feathers checkbox (Bevy's `FeathersCheckbox`).
//
// It emits `ui_widgets.ValueChange[bool]` with the new value when the
// checkbox changes state, unless `ui.InteractionDisabled` is present. Add
// `ui_widgets.CheckboxSelfUpdate` (or an observer of your own) to apply it.
// See `ui_widgets.Checkbox` for how to control this widget.
pub struct FeathersCheckbox {}

// CheckboxProps are the props of `checkbox` (Bevy's `FeathersCheckboxProps`).
@[params]
pub struct CheckboxProps {
pub:
	// caption is the label for this checkbox. It can contain several
	// entities, which are laid out in a flexbox.
	caption ?Contents
}

// checkbox spawns a checkbox: a frame holding the outline with its check
// mark, followed by the caption (Bevy's `FeathersCheckbox` scene).
pub fn checkbox(mut c ecs.Commands, props CheckboxProps) ecs.EntityCommands {
	cb := c.spawn(ui.Node{
		display:         .flex
		flex_direction:  .row
		justify_content: .start
		align_items:     .center
		column_gap:      ui.px(4)
	})
		.insert(FeathersCheckbox{})
		.insert(ui_widgets.Checkbox{})
		.insert(CheckboxFrame{})
		.insert(picking.Hovered{})
		.insert(pointer_cursor(.pointer))
		.insert(input_focus.TabIndex{0})
		.insert(InheritableThemeTextColor{tokens.checkbox_text})
		.insert(InheritableFont{
			font:      fonts_regular
			font_size: size_medium_font
			weight:    text.font_weight_normal
		})
	outline := c.spawn(ui.Node{
		width:         size_checkbox_size
		height:        size_checkbox_size
		border:        ui.ui_rect_all(ui.px(2))
		border_radius: ui.border_radius_all(ui.px(4))
	})
		.insert(CheckboxOutline{})
		.insert(ThemeBackgroundColor{tokens.checkbox_bg})
		.insert(ThemeBorderColor{tokens.checkbox_border})
		.insert(FocusIndicator{})
		.insert(ecs.ChildOf{cb.id()})
	// Cheesy checkmark: rotated node with L-shaped border.
	c.spawn(ui.Node{
		position_type: .absolute
		left:          ui.px(4)
		top:           ui.px(0)
		width:         ui.px(6)
		height:        ui.px(11)
		border:        ui.UiRect{
			bottom: ui.px(2)
			right:  ui.px(2)
		}
	})
		.insert(ui.UiTransform{
			rotation: f32(fmath.pi / 4)
		})
		.insert(CheckboxMark{})
		.insert(ThemeBorderColor{tokens.checkbox_mark})
		.insert(ecs.ChildOf{outline.id()})
	spawn_contents(mut c, cb.id(), props.caption)
	return cb
}

// CheckboxFrame marks the checkbox frame, which contains both the checkbox
// and the label (Bevy's `CheckboxFrame`).
struct CheckboxFrame {}

// CheckboxOutline marks the checkbox outline (Bevy's `CheckboxOutline`).
struct CheckboxOutline {}

// CheckboxMark marks the checkbox check mark (Bevy's `CheckboxMark`).
struct CheckboxMark {}

struct FeathersChildrenItem {
	children &ecs.Children
}

// feathers_descendants returns `e`'s descendants breadth first (Bevy's
// `iter_descendants`), through a `Children` query.
fn feathers_descendants(mut q ecs.Query[FeathersChildrenItem], e ecs.Entity) []ecs.Entity {
	mut out := []ecs.Entity{}
	mut queue := []ecs.Entity{}
	if ch := q.get(e) {
		queue << ch.children.entities
	}
	for queue.len > 0 {
		cur := queue[0]
		queue.delete(0)
		out << cur
		if ch := q.get(cur) {
			queue << ch.children.entities
		}
	}
	return out
}

struct CheckboxStyleChanged {
	hovered  ecs.Changed[picking.Hovered]
	checked  ecs.Added[ui.Checked]
	pressed  ecs.Added[ui.Pressed]
	disabled ecs.Added[ui.InteractionDisabled]
}

struct CheckboxStyleItem {
	entity     ecs.Entity
	disabled   ecs.Has[ui.InteractionDisabled]
	checked    ecs.Has[ui.Checked]
	pressed    ecs.Has[ui.Pressed]
	on_press   ecs.Has[ui_widgets.ActivateOnPress]
	hovered    &picking.Hovered
	font_color &InheritableThemeTextColor
	frame      ecs.With[CheckboxFrame]
}

struct CheckboxStyleChangedItem {
	entity     ecs.Entity
	disabled   ecs.Has[ui.InteractionDisabled]
	checked    ecs.Has[ui.Checked]
	pressed    ecs.Has[ui.Pressed]
	on_press   ecs.Has[ui_widgets.ActivateOnPress]
	hovered    &picking.Hovered
	font_color &InheritableThemeTextColor
	frame      ecs.With[CheckboxFrame]
	changed    ecs.Or[CheckboxStyleChanged]
}

struct CheckboxOutlineItem {
	bg      &ThemeBackgroundColor
	border  &ThemeBorderColor
	outline ecs.With[CheckboxOutline]
}

struct CheckboxMarkItem {
	color &ThemeBorderColor
	mark  ecs.With[CheckboxMark]
}

// UpdateCheckboxStyles restyles checkboxes whose state changed (Bevy's
// `update_checkbox_styles`).
struct UpdateCheckboxStyles {
mut:
	q_checkboxes ecs.Query[CheckboxStyleChangedItem]
	q_children   ecs.Query[FeathersChildrenItem]
	q_outline    ecs.Query[CheckboxOutlineItem]
	q_mark       ecs.Query[CheckboxMarkItem]
	commands     ecs.Commands
}

fn (mut s UpdateCheckboxStyles) run() ! {
	for it in s.q_checkboxes.iter() {
		restyle_checkbox(it.entity, it.disabled.value, it.checked.value, it.pressed.value,
			it.on_press.value, it.hovered.hovered, it.font_color.token, mut s.q_children, mut
			s.q_outline, mut s.q_mark, mut s.commands)
	}
}

// UpdateCheckboxStylesRemove restyles checkboxes that lost
// `InteractionDisabled`, `Checked`, `Pressed` or `ActivateOnPress` (Bevy's
// `update_checkbox_styles_remove`).
struct UpdateCheckboxStylesRemove {
mut:
	q_checkboxes             ecs.Query[CheckboxStyleItem]
	q_children               ecs.Query[FeathersChildrenItem]
	q_outline                ecs.Query[CheckboxOutlineItem]
	q_mark                   ecs.Query[CheckboxMarkItem]
	removed_disabled         ecs.RemovedComponents[ui.InteractionDisabled]
	removed_checked          ecs.RemovedComponents[ui.Checked]
	remove_pressed           ecs.RemovedComponents[ui.Pressed]
	remove_activate_on_press ecs.RemovedComponents[ui_widgets.ActivateOnPress]
	commands                 ecs.Commands
}

fn (mut s UpdateCheckboxStylesRemove) run() ! {
	mut removed := s.removed_disabled.read()
	removed << s.removed_checked.read()
	removed << s.remove_pressed.read()
	removed << s.remove_activate_on_press.read()
	for e in removed {
		it := s.q_checkboxes.get(e) or { continue }
		restyle_checkbox(it.entity, it.disabled.value, it.checked.value, it.pressed.value,
			it.on_press.value, it.hovered.hovered, it.font_color.token, mut s.q_children, mut
			s.q_outline, mut s.q_mark, mut s.commands)
	}
}

// restyle_checkbox finds the checkbox's outline and mark and restyles them.
fn restyle_checkbox(checkbox_ent ecs.Entity, disabled bool, checked bool, pressed bool, activate_on_press bool, hovered bool, font_color tokens.ThemeToken, mut q_children ecs.Query[FeathersChildrenItem], mut q_outline ecs.Query[CheckboxOutlineItem], mut q_mark ecs.Query[CheckboxMarkItem], mut commands ecs.Commands) {
	descendants := feathers_descendants(mut q_children, checkbox_ent)
	mut outline_ent := ecs.Entity{}
	mut found_outline := false
	for en in descendants {
		if q_outline.contains(en) {
			outline_ent = en
			found_outline = true
			break
		}
	}
	mut mark_ent := ecs.Entity{}
	mut found_mark := false
	for en in descendants {
		if q_mark.contains(en) {
			mark_ent = en
			found_mark = true
			break
		}
	}
	if !found_outline || !found_mark {
		return
	}
	outline := q_outline.get(outline_ent) or { return }
	mark := q_mark.get(mark_ent) or { return }
	set_checkbox_styles(checkbox_ent, outline_ent, mark_ent, disabled, checked, pressed,
		hovered, activate_on_press, outline.bg.token, outline.border.token, mark.color.token,
		font_color, mut commands)
}

fn checkbox_border_token(checked bool, disabled bool, pressed bool, hovered bool) tokens.ThemeToken {
	return if checked {
		if disabled {
			tokens.checkbox_border_checked_disabled
		} else if pressed {
			tokens.checkbox_border_checked_pressed
		} else if hovered {
			tokens.checkbox_border_checked_hover
		} else {
			tokens.checkbox_border_checked
		}
	} else {
		if disabled {
			tokens.checkbox_border_disabled
		} else if pressed {
			tokens.checkbox_border_pressed
		} else if hovered {
			tokens.checkbox_border_hover
		} else {
			tokens.checkbox_border
		}
	}
}

fn checkbox_bg_token(checked bool, disabled bool, pressed bool, hovered bool) tokens.ThemeToken {
	return if checked {
		if disabled {
			tokens.checkbox_bg_checked_disabled
		} else if pressed {
			tokens.checkbox_bg_checked_pressed
		} else if hovered {
			tokens.checkbox_bg_checked_hover
		} else {
			tokens.checkbox_bg_checked
		}
	} else {
		if disabled {
			tokens.checkbox_bg_disabled
		} else if pressed {
			tokens.checkbox_bg_pressed
		} else if hovered {
			tokens.checkbox_bg_hover
		} else {
			tokens.checkbox_bg
		}
	}
}

fn set_checkbox_styles(checkbox_ent ecs.Entity, outline_ent ecs.Entity, mark_ent ecs.Entity, disabled bool, checked bool, pressed bool, hovered bool, activate_on_press bool, outline_bg tokens.ThemeToken, outline_border tokens.ThemeToken, mark_color tokens.ThemeToken, font_color tokens.ThemeToken, mut commands ecs.Commands) {
	// A press only shows when it does not activate the checkbox at once.
	shown_pressed := pressed && !activate_on_press
	outline_border_token := checkbox_border_token(checked, disabled, shown_pressed, hovered)
	outline_bg_token := checkbox_bg_token(checked, disabled, shown_pressed, hovered)
	mark_token := if disabled { tokens.checkbox_mark_disabled } else { tokens.checkbox_mark }
	font_color_token := if disabled {
		tokens.checkbox_text_disabled
	} else {
		tokens.checkbox_text
	}
	// Change outline background
	if outline_bg != outline_bg_token {
		commands.entity(outline_ent).insert(ThemeBackgroundColor{outline_bg_token})
	}
	// Change outline border
	if outline_border != outline_border_token {
		commands.entity(outline_ent).insert(ThemeBorderColor{outline_border_token})
	}
	// Change mark color
	if mark_color != mark_token {
		commands.entity(mark_ent).insert(ThemeBorderColor{mark_token})
	}
	// Change mark visibility
	vis := if checked { camera.Visibility.inherited } else { camera.Visibility.hidden }
	commands.entity(mark_ent).insert(vis)
	// Change font color
	if font_color != font_color_token {
		commands.entity(checkbox_ent).insert(InheritableThemeTextColor{font_color_token})
	}
	// Change cursor shape
	commands.entity(checkbox_ent).insert(disabled_cursor(disabled))
}

// CheckboxPlugin adds the checkbox style systems (Bevy's `CheckboxPlugin`).
pub struct CheckboxPlugin {}

// build adds the systems in `PickingSystems.last`.
pub fn (p CheckboxPlugin) build(mut a app.App) {
	a.add_systems(app.pre_update, ecs.group([ecs.system(UpdateCheckboxStyles{}),
		ecs.system(UpdateCheckboxStylesRemove{})]).in_set(ecs.set(picking.PickingSystems.last)))
}
