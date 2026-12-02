module feathers

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.ui
import volery.pkg.ui_widgets

// The Feathers toggle switch, ported from Bevy 0.20
// `bevy_feathers/src/controls/toggle_switch.rs`.

// FeathersToggleSwitch marks a Feathers toggle switch (Bevy's
// `FeathersToggleSwitch`).
//
// It emits `ui_widgets.ValueChange[bool]` with the new value when the switch
// changes state, unless `ui.InteractionDisabled` is present. See
// `ui_widgets.Checkbox` for how to control this widget. Bevy's
// `AccessibilityNode(Role::Switch)` arrives with the accessibility tree
// (T9i).
pub struct FeathersToggleSwitch {}

// toggle_switch spawns a toggle switch with its sliding knob (Bevy's
// `FeathersToggleSwitch` scene).
pub fn toggle_switch(mut c ecs.Commands) ecs.EntityCommands {
	sw := c.spawn(ui.Node{
		width:         size_toggle_width
		height:        size_toggle_height
		border:        ui.ui_rect_all(ui.px(2))
		border_radius: ui.border_radius_all(ui.px(5))
	})
		.insert(ui_widgets.Checkbox{})
		.insert(FeathersToggleSwitch{})
		.insert(ThemeBackgroundColor{tokens.switch_bg})
		.insert(ThemeBorderColor{tokens.switch_border})
		.insert(picking.Hovered{})
		.insert(pointer_cursor(.pointer))
		.insert(input_focus.TabIndex{0})
		.insert(FocusIndicator{})
	c.spawn(ui.Node{
		position_type: .absolute
		left:          ui.percent(0)
		top:           ui.px(0)
		bottom:        ui.px(0)
		width:         ui.percent(50)
		border:        ui.ui_rect_all(ui.px(2))
		border_radius: ui.border_radius_all(ui.px(3))
	})
		.insert(ToggleSwitchSlide{})
		.insert(ThemeBackgroundColor{tokens.switch_slide_bg})
		.insert(ThemeBorderColor{tokens.switch_slide_border})
		.insert(ecs.ChildOf{sw.id()})
	return sw
}

// ToggleSwitchSlide marks the toggle switch slide (Bevy's
// `ToggleSwitchSlide`).
pub struct ToggleSwitchSlide {}

struct SwitchStyleChanged {
	hovered  ecs.Changed[picking.Hovered]
	checked  ecs.Added[ui.Checked]
	pressed  ecs.Added[ui.Pressed]
	disabled ecs.Added[ui.InteractionDisabled]
}

struct SwitchStyleItem {
	entity         ecs.Entity
	disabled       ecs.Has[ui.InteractionDisabled]
	checked        ecs.Has[ui.Checked]
	pressed        ecs.Has[ui.Pressed]
	on_press       ecs.Has[ui_widgets.ActivateOnPress]
	hovered        &picking.Hovered
	outline_bg     &ThemeBackgroundColor
	outline_border &ThemeBorderColor
	switch         ecs.With[FeathersToggleSwitch]
}

struct SwitchStyleChangedItem {
	entity         ecs.Entity
	disabled       ecs.Has[ui.InteractionDisabled]
	checked        ecs.Has[ui.Checked]
	pressed        ecs.Has[ui.Pressed]
	on_press       ecs.Has[ui_widgets.ActivateOnPress]
	hovered        &picking.Hovered
	outline_bg     &ThemeBackgroundColor
	outline_border &ThemeBorderColor
	switch         ecs.With[FeathersToggleSwitch]
	changed        ecs.Or[SwitchStyleChanged]
}

struct SwitchSlideItem {
	bg     &ThemeBackgroundColor
	border &ThemeBorderColor
	slide  ecs.With[ToggleSwitchSlide]
mut:
	node ecs.Mut[ui.Node]
}

// UpdateSwitchStyles restyles toggle switches whose state changed (Bevy's
// `update_switch_styles`).
struct UpdateSwitchStyles {
mut:
	q_switches ecs.Query[SwitchStyleChangedItem]
	q_children ecs.Query[FeathersChildrenItem]
	q_slide    ecs.Query[SwitchSlideItem]
	commands   ecs.Commands
}

fn (mut s UpdateSwitchStyles) run() ! {
	for it in s.q_switches.iter() {
		restyle_switch(it.entity, it.disabled.value, it.checked.value, it.pressed.value,
			it.on_press.value, it.hovered.hovered, it.outline_bg.token, it.outline_border.token, mut
			s.q_children, mut s.q_slide, mut s.commands)
	}
}

// UpdateSwitchStylesRemove restyles toggle switches that lost
// `InteractionDisabled`, `Checked`, `Pressed` or `ActivateOnPress` (Bevy's
// `update_switch_styles_remove`).
struct UpdateSwitchStylesRemove {
mut:
	q_switches               ecs.Query[SwitchStyleItem]
	q_children               ecs.Query[FeathersChildrenItem]
	q_slide                  ecs.Query[SwitchSlideItem]
	removed_disabled         ecs.RemovedComponents[ui.InteractionDisabled]
	removed_checked          ecs.RemovedComponents[ui.Checked]
	remove_pressed           ecs.RemovedComponents[ui.Pressed]
	remove_activate_on_press ecs.RemovedComponents[ui_widgets.ActivateOnPress]
	commands                 ecs.Commands
}

fn (mut s UpdateSwitchStylesRemove) run() ! {
	mut removed := s.removed_disabled.read()
	removed << s.removed_checked.read()
	removed << s.remove_pressed.read()
	removed << s.remove_activate_on_press.read()
	for e in removed {
		it := s.q_switches.get(e) or { continue }
		restyle_switch(it.entity, it.disabled.value, it.checked.value, it.pressed.value,
			it.on_press.value, it.hovered.hovered, it.outline_bg.token, it.outline_border.token, mut
			s.q_children, mut s.q_slide, mut s.commands)
	}
}

// restyle_switch finds the switch's slide and restyles the switch.
fn restyle_switch(switch_ent ecs.Entity, disabled bool, checked bool, pressed bool, activate_on_press bool, hovered bool, outline_bg tokens.ThemeToken, outline_border tokens.ThemeToken, mut q_children ecs.Query[FeathersChildrenItem], mut q_slide ecs.Query[SwitchSlideItem], mut commands ecs.Commands) {
	for en in feathers_descendants(mut q_children, switch_ent) {
		if mut slide := q_slide.get_mut(en) {
			set_switch_styles(switch_ent, en, disabled, checked, pressed, hovered, activate_on_press,
				outline_bg, outline_border, mut slide, mut commands)
			return
		}
	}
}

fn switch_border_token(checked bool, disabled bool, pressed bool, hovered bool) tokens.ThemeToken {
	return if checked {
		if disabled {
			tokens.switch_border_checked_disabled
		} else if pressed {
			tokens.switch_border_checked_pressed
		} else if hovered {
			tokens.switch_border_checked_hover
		} else {
			tokens.switch_border_checked
		}
	} else {
		if disabled {
			tokens.switch_border_disabled
		} else if pressed {
			tokens.switch_border_pressed
		} else if hovered {
			tokens.switch_border_hover
		} else {
			tokens.switch_border
		}
	}
}

fn switch_bg_token(checked bool, disabled bool, pressed bool, hovered bool) tokens.ThemeToken {
	return if checked {
		if disabled {
			tokens.switch_bg_checked_disabled
		} else if pressed {
			tokens.switch_bg_checked_pressed
		} else if hovered {
			tokens.switch_bg_checked_hover
		} else {
			tokens.switch_bg_checked
		}
	} else {
		if disabled {
			tokens.switch_bg_disabled
		} else if pressed {
			tokens.switch_bg_pressed
		} else if hovered {
			tokens.switch_bg_hover
		} else {
			tokens.switch_bg
		}
	}
}

fn switch_slide_border_token(checked bool, disabled bool, pressed bool, hovered bool) tokens.ThemeToken {
	return if checked {
		if disabled {
			tokens.switch_slide_border_checked_disabled
		} else if pressed {
			tokens.switch_slide_border_checked_pressed
		} else if hovered {
			tokens.switch_slide_border_checked_hover
		} else {
			tokens.switch_slide_border_checked
		}
	} else {
		if disabled {
			tokens.switch_slide_border_disabled
		} else if pressed {
			tokens.switch_slide_border_pressed
		} else if hovered {
			tokens.switch_slide_border_hover
		} else {
			tokens.switch_slide_border
		}
	}
}

fn switch_slide_bg_token(checked bool, disabled bool, pressed bool, hovered bool) tokens.ThemeToken {
	return if checked {
		if disabled {
			tokens.switch_slide_bg_checked_disabled
		} else if pressed {
			tokens.switch_slide_bg_checked_pressed
		} else if hovered {
			tokens.switch_slide_bg_checked_hover
		} else {
			tokens.switch_slide_bg_checked
		}
	} else {
		if disabled {
			tokens.switch_slide_bg_disabled
		} else if pressed {
			tokens.switch_slide_bg_pressed
		} else if hovered {
			tokens.switch_slide_bg_hover
		} else {
			tokens.switch_slide_bg
		}
	}
}

fn set_switch_styles(switch_ent ecs.Entity, slide_ent ecs.Entity, disabled bool, checked bool, pressed bool, hovered bool, activate_on_press bool, outline_bg tokens.ThemeToken, outline_border tokens.ThemeToken, mut slide SwitchSlideItem, mut commands ecs.Commands) {
	// A press only shows when it does not activate the switch at once.
	shown_pressed := pressed && !activate_on_press
	outline_border_token := switch_border_token(checked, disabled, shown_pressed, hovered)
	outline_bg_token := switch_bg_token(checked, disabled, shown_pressed, hovered)
	slide_border_token := switch_slide_border_token(checked, disabled, shown_pressed,
		hovered)
	slide_bg_token := switch_slide_bg_token(checked, disabled, shown_pressed, hovered)
	slide_pos := if checked { ui.percent(50) } else { ui.percent(0) }
	// Change outline background
	if outline_bg != outline_bg_token {
		commands.entity(switch_ent).insert(ThemeBackgroundColor{outline_bg_token})
	}
	// Change outline border
	if outline_border != outline_border_token {
		commands.entity(switch_ent).insert(ThemeBorderColor{outline_border_token})
	}
	// Change slide background color
	if slide.bg.token != slide_bg_token {
		commands.entity(slide_ent).insert(ThemeBackgroundColor{slide_bg_token})
	}
	// Change slide border color
	if slide.border.token != slide_border_token {
		commands.entity(slide_ent).insert(ThemeBorderColor{slide_border_token})
	}
	// Change slide position
	if slide.node.get().left != slide_pos {
		slide.node.get_mut().left = slide_pos
	}
	// Change cursor shape
	commands.entity(switch_ent).insert(disabled_cursor(disabled))
}

// ToggleSwitchPlugin adds the toggle switch style systems (Bevy's
// `ToggleSwitchPlugin`).
pub struct ToggleSwitchPlugin {}

// build adds the systems, chained, in `PickingSystems.last`. (Bevy also
// orders the first after `UiSystems::Focus`, which only exists for Bevy's
// legacy `Interaction`.)
pub fn (p ToggleSwitchPlugin) build(mut a app.App) {
	a.add_systems(app.pre_update, ecs.chain([ecs.system(UpdateSwitchStyles{}),
		ecs.system(UpdateSwitchStylesRemove{})]).in_set(ecs.set(picking.PickingSystems.last)))
}
