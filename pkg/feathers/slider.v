module feathers

import math as fmath
import strconv
import volery.pkg.app
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.feathers.tokens
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_widgets

// The Feathers slider, ported from Bevy 0.20
// `bevy_feathers/src/controls/slider.rs`.

// FeathersSlider marks a Feathers slider (Bevy's `FeathersSlider`).
//
// It emits `ui_widgets.ValueChange[f32]` when the slider value is changed,
// unless `ui.InteractionDisabled` is present. Add `ui_widgets.SliderSelfUpdate`
// (or an observer of your own) to apply it. See `ui_widgets.Slider` for how to
// control this widget (`SliderValue`, `SliderStep`, `SliderPrecision`).
pub struct FeathersSlider {}

// required adds `ui_widgets.Slider`.
pub fn (s FeathersSlider) required() []ecs.Required {
	return [ecs.require(ui_widgets.Slider{})]
}

// SliderProps are the props of `slider` (Bevy's `FeathersSliderProps`).
@[params]
pub struct SliderProps {
pub:
	min f32 // slider minimum value
	max f32 = 1 // slider maximum value
	// value is the initial value; `none` starts at `min`, as Bevy does
	// (Bevy's scenes override `SliderValue` after the scene component).
	value ?f32
}

// slider spawns a slider: a rounded bar filled by a gradient up to the
// value, with the value as centred text (Bevy's `FeathersSlider` scene).
pub fn slider(mut c ecs.Commands, props SliderProps) ecs.EntityCommands {
	s := c.spawn(ui.Node{
		height:          size_row_height
		justify_content: .center
		align_items:     .center
		padding:         ui.ui_rect_horizontal(ui.px(8))
		flex_grow:       1
		border_radius:   RoundedCorners.all.to_border_radius(6)
	})
		.insert(picking.Hovered{})
		.insert(ui_widgets.Slider{
			track_click: .drag
			orientation: .horizontal
		})
		.insert(FeathersSlider{})
		.insert(ui_widgets.SliderValue{props.value or { props.min }})
		.insert(ui_widgets.SliderRange.new(props.min, props.max))
		.insert(pointer_cursor(.ew_resize))
		.insert(input_focus.TabIndex{0})
		.insert(FocusIndicator{})
		.insert(InheritableThemeTextColor{tokens.slider_text})
		.insert(
		// Use a gradient to draw the moving bar
		ui.BackgroundGradient{[
			ui.Gradient(ui.LinearGradient{
				angle: f32(fmath.pi * 0.5)
				stops: [
					ui.color_stop(color.color_none, ui.percent(0)),
					ui.color_stop(color.color_none, ui.percent(50)),
					ui.color_stop(color.color_none, ui.percent(50)),
					ui.color_stop(color.color_none, ui.percent(100)),
				]
			}),
		]})
	// Text container
	tc := c.spawn(ui.Node{
		display:         .flex
		position_type:   .absolute
		flex_direction:  .row
		align_items:     .center
		justify_content: .center
	})
		.insert(InheritableFont{
			font:      fonts_mono
			font_size: size_small_font
			weight:    text.font_weight_normal
		})
		.insert(ecs.ChildOf{s.id()})
	caption(mut c, '10.0').insert(text.TextLayout.no_wrap()).insert(SliderValueText{}).insert(ecs.ChildOf{tc.id()})
	return s
}

// SliderValueText marks the slider's value text (Bevy's `SliderValueText`).
struct SliderValueText {}

// Bevy's `Spawned` filter is `Added[FeathersSlider]` (Volery's ECS has no
// `Spawned`).
struct SliderStyleChanged {
	spawned  ecs.Added[FeathersSlider]
	disabled ecs.Added[ui.InteractionDisabled]
	hovered  ecs.Changed[picking.Hovered]
	context  ecs.Changed[ThemeContext]
	pressed  ecs.Added[ui.Pressed]
}

struct SliderStyleItem {
	entity        ecs.Entity
	disabled      ecs.Has[ui.InteractionDisabled]
	pressed       ecs.Has[ui.Pressed]
	hovered       &picking.Hovered
	font_color    &InheritableThemeTextColor
	theme_context ?&ThemeContext
	slider        ecs.With[FeathersSlider]
mut:
	gradient ecs.Mut[ui.BackgroundGradient]
}

struct SliderStyleChangedItem {
	entity        ecs.Entity
	disabled      ecs.Has[ui.InteractionDisabled]
	pressed       ecs.Has[ui.Pressed]
	hovered       &picking.Hovered
	font_color    &InheritableThemeTextColor
	theme_context ?&ThemeContext
	slider        ecs.With[FeathersSlider]
	changed       ecs.Or[SliderStyleChanged]
mut:
	gradient ecs.Mut[ui.BackgroundGradient]
}

// UpdateSliderStyles restyles sliders whose state changed (Bevy's
// `update_slider_styles`).
struct UpdateSliderStyles {
	theme ecs.Res[UiTheme]
mut:
	q_sliders ecs.Query[SliderStyleChangedItem]
	commands  ecs.Commands
}

fn (mut s UpdateSliderStyles) run() ! {
	th := s.theme.get()
	for mut it in s.q_sliders.iter_mut() {
		set_slider_styles(it.entity, th, it.theme_context, it.disabled.value, it.pressed.value,
			it.hovered.hovered, mut it.gradient, it.font_color.token, mut s.commands)
	}
}

// UpdateSliderStylesRemove restyles sliders that lost `InteractionDisabled`
// or `Pressed` (Bevy's `update_slider_styles_remove`).
struct UpdateSliderStylesRemove {
	theme ecs.Res[UiTheme]
mut:
	q_sliders        ecs.Query[SliderStyleItem]
	removed_disabled ecs.RemovedComponents[ui.InteractionDisabled]
	remove_pressed   ecs.RemovedComponents[ui.Pressed]
	commands         ecs.Commands
}

fn (mut s UpdateSliderStylesRemove) run() ! {
	th := s.theme.get()
	mut removed := s.removed_disabled.read()
	removed << s.remove_pressed.read()
	for e in removed {
		mut it := s.q_sliders.get_mut(e) or { continue }
		set_slider_styles(it.entity, th, it.theme_context, it.disabled.value, it.pressed.value,
			it.hovered.hovered, mut it.gradient, it.font_color.token, mut s.commands)
	}
}

// UpdateSliderStylesTheme re-applies slider styles to every slider when the
// theme changes (Bevy's `update_slider_styles_theme`).
struct UpdateSliderStylesTheme {
	theme ecs.Res[UiTheme]
mut:
	q_sliders ecs.Query[SliderStyleItem]
	commands  ecs.Commands
}

fn (mut s UpdateSliderStylesTheme) run() ! {
	if !s.theme.is_changed() {
		return
	}
	th := s.theme.get()
	for mut it in s.q_sliders.iter_mut() {
		set_slider_styles(it.entity, th, it.theme_context, it.disabled.value, it.pressed.value,
			it.hovered.hovered, mut it.gradient, it.font_color.token, mut s.commands)
	}
}

fn slider_bar_token(disabled bool, pressed bool, hovered bool) tokens.ThemeToken {
	return if disabled {
		tokens.slider_bar_disabled
	} else if pressed {
		tokens.slider_bar_pressed
	} else if hovered {
		tokens.slider_bar_hover
	} else {
		tokens.slider_bar
	}
}

fn slider_bg_token(disabled bool, pressed bool, hovered bool) tokens.ThemeToken {
	return if disabled {
		tokens.slider_bg_disabled
	} else if pressed {
		tokens.slider_bg_pressed
	} else if hovered {
		tokens.slider_bg_hover
	} else {
		tokens.slider_bg
	}
}

fn set_slider_styles(slider_ent ecs.Entity, th &UiTheme, ctx ?&ThemeContext, disabled bool, pressed bool, hovered bool, mut gradient ecs.Mut[ui.BackgroundGradient], font_color tokens.ThemeToken, mut commands ecs.Commands) {
	bar_color := theme_color(th, slider_bar_token(disabled, pressed, hovered), ctx)
	bg_color := theme_color(th, slider_bg_token(disabled, pressed, hovered), ctx)
	text_token := if disabled { tokens.slider_text_disabled } else { tokens.slider_text }
	mut g := gradient.get_mut()
	if g.gradients.len == 1 {
		first := g.gradients[0]
		if first is ui.LinearGradient {
			mut stops := first.stops.clone()
			if stops.len == 4 {
				stops[0].color = bar_color
				stops[1].color = bar_color
				stops[2].color = bg_color
				stops[3].color = bg_color
				g.gradients[0] = ui.Gradient(ui.LinearGradient{
					...first
					stops: stops
				})
			}
		}
	}
	// Change value-text color (dim when disabled)
	if font_color != text_token {
		commands.entity(slider_ent).insert(InheritableThemeTextColor{text_token})
	}
	// Change cursor shape
	commands.entity(slider_ent).insert(pointer_cursor(if disabled {
		.not_allowed
	} else {
		.ew_resize
	}))
}

struct SliderPosChanged {
	value    ecs.Changed[ui_widgets.SliderValue]
	range    ecs.Changed[ui_widgets.SliderRange]
	children ecs.Changed[ecs.Children]
}

struct SliderPosItem {
	entity    ecs.Entity
	value     &ui_widgets.SliderValue
	range     &ui_widgets.SliderRange
	precision ?&ui_widgets.SliderPrecision
	slider    ecs.With[FeathersSlider]
	changed   ecs.Or[SliderPosChanged]
mut:
	gradient ecs.Mut[ui.BackgroundGradient]
}

struct SliderTextItem {
	value_text ecs.With[SliderValueText]
mut:
	label ecs.Mut[ui.Text]
}

// UpdateSliderPos moves the bar's edge to the value and writes the value text
// (Bevy's `update_slider_pos`).
struct UpdateSliderPos {
mut:
	q_sliders     ecs.Query[SliderPosItem]
	q_children    ecs.Query[FeathersChildrenItem]
	q_slider_text ecs.Query[SliderTextItem]
}

fn (mut s UpdateSliderPos) run() ! {
	for mut it in s.q_sliders.iter_mut() {
		mut g := it.gradient.get_mut()
		if g.gradients.len == 1 {
			first := g.gradients[0]
			if first is ui.LinearGradient {
				mut stops := first.stops.clone()
				if stops.len == 4 {
					percent_value := clamp_percent(it.range.thumb_position(it.value.value) * 100)
					stops[1].point = ui.percent(percent_value)
					stops[2].point = ui.percent(percent_value)
					g.gradients[0] = ui.Gradient(ui.LinearGradient{
						...first
						stops: stops
					})
				}
			}
		}
		// Find the slider text child entity and update its text with the
		// formatted value
		precision := if p := it.precision { p.digits } else { 0 }
		value_text := format_slider_value(it.value.value, precision)
		for child in feathers_descendants(mut s.q_children, it.entity) {
			if mut t := s.q_slider_text.get_mut(child) {
				if t.label.get().text != value_text {
					t.label.get_mut().text = value_text
				}
			}
		}
	}
}

fn clamp_percent(v f32) f32 {
	return if v < 0 {
		0
	} else if v > 100 {
		100
	} else {
		v
	}
}

// display_f32 formats `v` as Rust's `Display` for `f32` does: the shortest
// representation, without a fractional part for whole numbers ("20", "0.5").
fn display_f32(v f32) string {
	s := v.str()
	return if s.ends_with('.0') { s[..s.len - 2] } else { s }
}

// format_slider_value formats the slider's value with `precision` decimals,
// unless the value has more decimals than the precision (Bevy's formatting
// in `update_slider_pos`).
fn format_slider_value(value f32, precision int) string {
	shown := display_f32(value)
	dot := shown.index('.') or { -1 }
	decimals_len := if dot >= 0 { shown.len - dot - 1 } else { precision }
	// Don't format with precision if the value has more decimals than the
	// precision
	return if precision >= 0 && decimals_len <= precision {
		strconv.f64_to_str_lnd1(f64(value), precision)
	} else {
		shown
	}
}

// SliderPlugin adds the slider style systems (Bevy's `SliderPlugin`).
pub struct SliderPlugin {}

// build adds the systems, chained, in `PickingSystems.last`.
pub fn (p SliderPlugin) build(mut a app.App) {
	a.add_systems(app.pre_update, ecs.chain([
		ecs.system(UpdateSliderStyles{}),
		ecs.system(UpdateSliderStylesRemove{}),
		ecs.system(UpdateSliderStylesTheme{}),
		ecs.system(UpdateSliderPos{}),
	]).in_set(ecs.set(picking.PickingSystems.last)))
}
