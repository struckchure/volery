module feathers

import volery.pkg.app
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_widgets

// The Feathers radio button, ported from Bevy 0.20
// `bevy_feathers/src/controls/radio.rs`.

// FeathersRadio marks a Feathers radio button (Bevy's `FeathersRadio`).
//
// Its `ui_widgets.RadioGroup` ancestor emits `ui_widgets.ValueChange[ecs.Entity]`
// with the selected button when a new button is selected; a button outside a
// group emits `ui_widgets.ValueChange[bool]` with `true` when it becomes
// checked. Neither is emitted while `ui.InteractionDisabled` is present. Add
// `ui_widgets.RadioSelfUpdate` to the group to apply the selection. See
// `ui_widgets.RadioButton` for how to control this widget.
pub struct FeathersRadio {}

// RadioProps are the props of `radio` (Bevy's `FeathersRadioProps`).
@[params]
pub struct RadioProps {
pub:
	// caption is the label for this radio button. It can contain several
	// entities, which are laid out in a flexbox.
	caption ?Contents
}

// radio spawns a radio button: the round outline with its mark, followed by
// the caption (Bevy's `FeathersRadio` scene).
pub fn radio(mut c ecs.Commands, props RadioProps) ecs.EntityCommands {
	r := c.spawn(ui.Node{
		display:         .flex
		flex_direction:  .row
		justify_content: .start
		align_items:     .center
		column_gap:      ui.px(4)
	})
		.insert(FeathersRadio{})
		.insert(ui_widgets.RadioButton{})
		.insert(picking.Hovered{})
		.insert(pointer_cursor(.pointer))
		.insert(input_focus.TabIndex{0})
		.insert(InheritableThemeTextColor{tokens.radio_text})
		.insert(InheritableFont{
			font:      fonts_regular
			font_size: size_medium_font
			weight:    text.font_weight_normal
		})
	outline := c.spawn(ui.Node{
		display:         .flex
		align_items:     .center
		justify_content: .center
		width:           size_radio_size
		height:          size_radio_size
		border:          ui.ui_rect_all(ui.px(2))
		border_radius:   ui.border_radius_all(ui.val_max)
	})
		.insert(RadioOutline{})
		.insert(FocusIndicator{})
		.insert(ThemeBorderColor{tokens.radio_border})
		.insert(ThemeBackgroundColor{tokens.radio_bg})
		.insert(ecs.ChildOf{r.id()})
	c.spawn(ui.Node{
		width:         ui.px(12)
		height:        ui.px(12)
		border:        ui.ui_rect_all(ui.px(2))
		border_radius: ui.border_radius_all(ui.val_max)
	})
		.insert(ui.LayoutConfig{
			use_rounding: false
		})
		.insert(RadioMark{})
		.insert(ThemeBackgroundColor{tokens.radio_mark})
		.insert(ecs.ChildOf{outline.id()})
	spawn_contents(mut c, r.id(), props.caption)
	return r
}

// RadioOutline marks the radio outline (Bevy's `RadioOutline`).
struct RadioOutline {}

// RadioMark marks the radio check mark (Bevy's `RadioMark`).
struct RadioMark {}

struct RadioStyleChanged {
	hovered  ecs.Changed[picking.Hovered]
	checked  ecs.Added[ui.Checked]
	pressed  ecs.Added[ui.Pressed]
	disabled ecs.Added[ui.InteractionDisabled]
}

struct RadioStyleItem {
	entity     ecs.Entity
	disabled   ecs.Has[ui.InteractionDisabled]
	checked    ecs.Has[ui.Checked]
	pressed    ecs.Has[ui.Pressed]
	on_press   ecs.Has[ui_widgets.ActivateOnPress]
	hovered    &picking.Hovered
	font_color &InheritableThemeTextColor
	radio      ecs.With[ui_widgets.RadioButton]
}

struct RadioStyleChangedItem {
	entity     ecs.Entity
	disabled   ecs.Has[ui.InteractionDisabled]
	checked    ecs.Has[ui.Checked]
	pressed    ecs.Has[ui.Pressed]
	on_press   ecs.Has[ui_widgets.ActivateOnPress]
	hovered    &picking.Hovered
	font_color &InheritableThemeTextColor
	radio      ecs.With[ui_widgets.RadioButton]
	changed    ecs.Or[RadioStyleChanged]
}

struct RadioOutlineItem {
	border  &ThemeBorderColor
	outline ecs.With[RadioOutline]
}

struct RadioMarkItem {
	color &ThemeBackgroundColor
	mark  ecs.With[RadioMark]
}

// UpdateRadioStyles restyles radio buttons whose state changed (Bevy's
// `update_radio_styles`).
struct UpdateRadioStyles {
mut:
	q_radios   ecs.Query[RadioStyleChangedItem]
	q_children ecs.Query[FeathersChildrenItem]
	q_outline  ecs.Query[RadioOutlineItem]
	q_mark     ecs.Query[RadioMarkItem]
	commands   ecs.Commands
}

fn (mut s UpdateRadioStyles) run() ! {
	for it in s.q_radios.iter() {
		restyle_radio(it.entity, it.disabled.value, it.checked.value, it.pressed.value,
			it.on_press.value, it.hovered.hovered, it.font_color.token, mut s.q_children, mut
			s.q_outline, mut s.q_mark, mut s.commands)
	}
}

// UpdateRadioStylesRemove restyles radio buttons that lost
// `InteractionDisabled`, `Checked`, `Pressed` or `ActivateOnPress` (Bevy's
// `update_radio_styles_remove`).
struct UpdateRadioStylesRemove {
mut:
	q_radios                 ecs.Query[RadioStyleItem]
	q_children               ecs.Query[FeathersChildrenItem]
	q_outline                ecs.Query[RadioOutlineItem]
	q_mark                   ecs.Query[RadioMarkItem]
	removed_disabled         ecs.RemovedComponents[ui.InteractionDisabled]
	removed_checked          ecs.RemovedComponents[ui.Checked]
	remove_pressed           ecs.RemovedComponents[ui.Pressed]
	remove_activate_on_press ecs.RemovedComponents[ui_widgets.ActivateOnPress]
	commands                 ecs.Commands
}

fn (mut s UpdateRadioStylesRemove) run() ! {
	mut removed := s.removed_disabled.read()
	removed << s.removed_checked.read()
	removed << s.remove_pressed.read()
	removed << s.remove_activate_on_press.read()
	for e in removed {
		it := s.q_radios.get(e) or { continue }
		restyle_radio(it.entity, it.disabled.value, it.checked.value, it.pressed.value,
			it.on_press.value, it.hovered.hovered, it.font_color.token, mut s.q_children, mut
			s.q_outline, mut s.q_mark, mut s.commands)
	}
}

// restyle_radio finds the radio button's outline and mark and restyles them.
fn restyle_radio(radio_ent ecs.Entity, disabled bool, checked bool, pressed bool, activate_on_press bool, hovered bool, font_color tokens.ThemeToken, mut q_children ecs.Query[FeathersChildrenItem], mut q_outline ecs.Query[RadioOutlineItem], mut q_mark ecs.Query[RadioMarkItem], mut commands ecs.Commands) {
	descendants := feathers_descendants(mut q_children, radio_ent)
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
	set_radio_styles(radio_ent, outline_ent, mark_ent, disabled, checked, pressed, hovered,
		activate_on_press, outline.border.token, mark.color.token, font_color, mut commands)
}

fn radio_bg_token(checked bool, disabled bool, pressed bool, hovered bool) tokens.ThemeToken {
	return if checked {
		if disabled {
			tokens.radio_bg_checked_disabled
		} else if pressed {
			tokens.radio_bg_checked_pressed
		} else if hovered {
			tokens.radio_bg_checked_hover
		} else {
			tokens.radio_bg_checked
		}
	} else {
		if disabled {
			tokens.radio_bg_disabled
		} else if pressed {
			tokens.radio_bg_pressed
		} else if hovered {
			tokens.radio_bg_hover
		} else {
			tokens.radio_bg
		}
	}
}

fn radio_border_token(checked bool, disabled bool, pressed bool, hovered bool) tokens.ThemeToken {
	return if checked {
		if disabled {
			tokens.radio_border_checked_disabled
		} else if pressed {
			tokens.radio_border_checked_pressed
		} else if hovered {
			tokens.radio_border_checked_hover
		} else {
			tokens.radio_border_checked
		}
	} else {
		if disabled {
			tokens.radio_border_disabled
		} else if pressed {
			tokens.radio_border_pressed
		} else if hovered {
			tokens.radio_border_hover
		} else {
			tokens.radio_border
		}
	}
}

fn radio_mark_token(disabled bool, pressed bool, hovered bool) tokens.ThemeToken {
	return if disabled {
		tokens.radio_mark_disabled
	} else if pressed {
		tokens.radio_mark_pressed
	} else if hovered {
		tokens.radio_mark_hover
	} else {
		tokens.radio_mark
	}
}

fn set_radio_styles(radio_ent ecs.Entity, outline_ent ecs.Entity, mark_ent ecs.Entity, disabled bool, checked bool, pressed bool, hovered bool, activate_on_press bool, outline_border tokens.ThemeToken, mark_color tokens.ThemeToken, font_color tokens.ThemeToken, mut commands ecs.Commands) {
	// A press only shows when it does not activate the button at once.
	shown_pressed := pressed && !activate_on_press
	outline_bg_token := radio_bg_token(checked, disabled, shown_pressed, hovered)
	outline_border_token := radio_border_token(checked, disabled, shown_pressed, hovered)
	mark_token := radio_mark_token(disabled, shown_pressed, hovered)
	font_color_token := if disabled { tokens.radio_text_disabled } else { tokens.radio_text }
	// Change outline border (and background, as Bevy does)
	if outline_border != outline_border_token {
		commands.entity(outline_ent).insert(ThemeBorderColor{outline_border_token}).insert(ThemeBackgroundColor{outline_bg_token})
	}
	// Change mark color
	if mark_color != mark_token {
		commands.entity(mark_ent).insert(ThemeBackgroundColor{mark_token})
	}
	// Change mark visibility
	vis := if checked { camera.Visibility.inherited } else { camera.Visibility.hidden }
	commands.entity(mark_ent).insert(vis)
	// Change font color
	if font_color != font_color_token {
		commands.entity(radio_ent).insert(InheritableThemeTextColor{font_color_token})
	}
	// Change cursor shape
	commands.entity(radio_ent).insert(disabled_cursor(disabled))
}

// RadioPlugin adds the radio style systems (Bevy's `RadioPlugin`).
pub struct RadioPlugin {}

// build adds the systems in `PickingSystems.last`.
pub fn (p RadioPlugin) build(mut a app.App) {
	a.add_systems(app.pre_update, ecs.group([ecs.system(UpdateRadioStyles{}),
		ecs.system(UpdateRadioStylesRemove{})]).in_set(ecs.set(picking.PickingSystems.last)))
}
