module feathers

import math as fmath
import volery.pkg.app
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.feathers.palette
import volery.pkg.input_focus
import volery.pkg.picking
import volery.pkg.ui
import volery.pkg.ui_widgets

// The Feathers colour slider, ported from Bevy 0.20
// `bevy_feathers/src/controls/color_slider.rs`.

const color_slider_height = f32(16)
const color_slider_track_padding = f32(3)
const color_slider_track_radius = color_slider_height * 0.5 - color_slider_track_padding
const color_slider_thumb_size = color_slider_height - 2

// ColorChannel is the colour channel a colour slider edits (Bevy's
// `ColorChannel`).
pub enum ColorChannel {
	red              // the RGB red channel (0..=1), the default
	green            // the RGB green channel (0..=1)
	blue             // the RGB blue channel (0..=1)
	hsl_hue          // the HSL hue channel (0..=360)
	hsl_saturation   // the HSL saturation channel (0..=1)
	hsl_lightness    // the HSL lightness channel (0..=1)
	alpha            // the alpha channel (0..=1)
	okhsl_hue        // the Okhsl hue channel (0..=360)
	okhsl_saturation // the Okhsl saturation channel (0..=1)
	okhsl_lightness  // the Okhsl lightness channel (0..=1)
}

// range returns the slider range of the channel (Bevy's
// `ColorChannel::range`).
pub fn (ch ColorChannel) range() ui_widgets.SliderRange {
	return match ch {
		.hsl_hue, .okhsl_hue { ui_widgets.SliderRange.new(0, 360) }
		else { ui_widgets.SliderRange.new(0, 1) }
	}
}

// gradient_ends returns the colours at the start, middle and end of the
// slider's gradient, from the channel and the base colour (Bevy's
// `ColorChannel::gradient_ends`).
pub fn (ch ColorChannel) gradient_ends(base_color color.Color) (color.Color, color.Color, color.Color) {
	match ch {
		.red {
			rgb := base_color.to_srgba()
			return color.srgb(0, rgb.green, rgb.blue), color.srgb(0.5, rgb.green, rgb.blue), color.srgb(1,
				rgb.green, rgb.blue)
		}
		.green {
			rgb := base_color.to_srgba()
			return color.srgb(rgb.red, 0, rgb.blue), color.srgb(rgb.red, 0.5, rgb.blue), color.srgb(rgb.red,
				1, rgb.blue)
		}
		.blue {
			rgb := base_color.to_srgba()
			return color.srgb(rgb.red, rgb.green, 0), color.srgb(rgb.red, rgb.green, 0.5), color.srgb(rgb.red,
				rgb.green, 1)
		}
		.hsl_hue {
			return color.hsl(0 + 0.0001, 1, 0.5), color.hsl(180, 1, 0.5), color.hsl(360 - 0.0001,
				1, 0.5)
		}
		.hsl_saturation {
			hsla := base_color.to_hsla()
			return color.hsl(hsla.hue, 0, hsla.lightness), color.hsl(hsla.hue, 0.5, hsla.lightness), color.hsl(hsla.hue,
				1, hsla.lightness)
		}
		.hsl_lightness {
			hsla := base_color.to_hsla()
			return color.hsl(hsla.hue, hsla.saturation, 0), color.hsl(hsla.hue, hsla.saturation,
				0.5), color.hsl(hsla.hue, hsla.saturation, 1)
		}
		.okhsl_hue {
			return color.okhsl(0 + 0.0001, 1, 0.5), color.okhsl(180, 1, 0.5), color.okhsl(360 - 0.0001,
				1, 0.5)
		}
		.okhsl_saturation {
			okhsla := base_color.to_okhsla()
			return color.okhsl(okhsla.hue, 0, okhsla.lightness), color.okhsl(okhsla.hue, 0.5,
				okhsla.lightness), color.okhsl(okhsla.hue, 1, okhsla.lightness)
		}
		.okhsl_lightness {
			okhsla := base_color.to_okhsla()
			return color.okhsl(okhsla.hue, okhsla.saturation, 0), color.okhsl(okhsla.hue, okhsla.saturation,
				0.5), color.okhsl(okhsla.hue, okhsla.saturation, 1)
		}
		.alpha {
			return base_color.with_alpha(0), base_color.with_alpha(0.5), base_color.with_alpha(1)
		}
	}
}

// interpolation_color_space returns the colour space the slider's gradient
// mixes in (the match in Bevy's `update_track_color`). Volery's UI gradients
// only mix in Oklab or linear RGB (`ui.InterpolationColorSpace`), so Bevy's
// sRGB and HSL spaces fall back to linear RGB and its Okhsl and Oklch spaces
// to Oklab.
pub fn (ch ColorChannel) interpolation_color_space(base_color color.Color) ui.InterpolationColorSpace {
	return match ch {
		.red, .green, .blue, .hsl_hue, .hsl_saturation, .hsl_lightness {
			.linear_rgba
		}
		.okhsl_hue, .okhsl_saturation, .okhsl_lightness {
			.oklaba
		}
		.alpha {
			match base_color {
				color.Oklaba, color.Oklcha { ui.InterpolationColorSpace.oklaba }
				else { ui.InterpolationColorSpace.linear_rgba }
			}
		}
	}
}

// SliderBaseColor holds the colour channels a colour slider is not editing:
// the parts of the colour that are constant for the slider (Bevy's
// `SliderBaseColor`).
pub struct SliderBaseColor {
pub mut:
	color color.Color = color.color_white
}

// FeathersColorSlider marks a Feathers colour slider (Bevy's
// `FeathersColorSlider`). It emits `ui_widgets.ValueChange[f32]` when the
// slider value is changed, unless `ui.InteractionDisabled` is present.
pub struct FeathersColorSlider {}

// ColorSliderProps are the props of `color_slider` (Bevy's
// `FeathersColorSliderProps`).
@[params]
pub struct ColorSliderProps {
pub:
	value   f32 // the slider's current value
	channel ColorChannel = .alpha // the colour channel edited
}

// ColorSlider is a colour slider (Bevy's `ColorSlider`). It requires
// `ui_widgets.Slider` and `SliderBaseColor` (white).
pub struct ColorSlider {
pub:
	channel ColorChannel // the channel edited by this slider
}

// required adds the headless slider and the base colour.
pub fn (s ColorSlider) required() []ecs.Required {
	return [ecs.require(ui_widgets.Slider{}), ecs.require(SliderBaseColor{})]
}

// ColorSliderTrack marks the track (Bevy's `ColorSliderTrack`).
struct ColorSliderTrack {}

// ColorSliderThumb marks the thumb (Bevy's `ColorSliderThumb`).
struct ColorSliderThumb {}

fn color_slider_gradient(angle f32) ui.Gradient {
	return ui.Gradient(ui.LinearGradient{
		angle:       angle
		stops:       [
			ui.color_stop(color.color_none, ui.px(0)),
			ui.color_stop(color.color_none, ui.px(color_slider_thumb_size * 0.5)),
			ui.color_stop(color.color_none, ui.percent(50)),
			ui.color_stop(color.color_none, ui.percent(50)),
			ui.color_stop(color.color_none, ui.percent(100)),
		]
		color_space: .linear_rgba
	})
}

// color_slider spawns a colour slider (Bevy's `FeathersColorSlider` scene):
// the alpha pattern track, a gradient over it from both ends to the middle,
// and a round thumb.
pub fn color_slider(mut c ecs.Commands, props ColorSliderProps) ecs.EntityCommands {
	s := c.spawn(ui.Node{
		display:   .grid
		height:    ui.px(color_slider_height)
		flex_grow: 1
	})
		.insert(ui_widgets.Slider{
			track_click: .snap
			orientation: .horizontal
		})
		.insert(ColorSlider{
			channel: props.channel
		})
		.insert(FeathersColorSlider{})
		.insert(ui_widgets.SliderValue{props.value})
		.insert(props.channel.range())
		.insert(pointer_cursor(.pointer))
		.insert(input_focus.TabIndex{0})
		.insert(FocusIndicator{})
	track_radius := RoundedCorners.all.to_border_radius(color_slider_track_radius)
	// track
	c.spawn(ui.Node{
		grid_row:      ui.grid_placement_start(1)
		grid_column:   ui.grid_placement_start(1)
		margin:        ui.ui_rect_vertical(ui.px(color_slider_track_padding))
		border_radius: track_radius
	})
		.insert(ColorSliderTrack{})
		.insert(AlphaPattern{})
		.insert(ecs.ChildOf{s.id()})
	// gradient
	c.spawn(ui.Node{
		grid_row:      ui.grid_placement_start(1)
		grid_column:   ui.grid_placement_start(1)
		margin:        ui.ui_rect_vertical(ui.px(color_slider_track_padding))
		border_radius: track_radius
	})
		.insert(ui.BackgroundGradient{[
			color_slider_gradient(f32(fmath.pi * 0.5)), // to the right
			color_slider_gradient(f32(fmath.pi * 1.5)), // to the left
		]})
		.insert(ecs.ChildOf{s.id()})
	// thumb
	tc := c.spawn(ui.Node{
		grid_row:    ui.grid_placement_start(1)
		grid_column: ui.grid_placement_start(1)
		margin:      ui.ui_rect_horizontal(ui.px(color_slider_thumb_size * 0.5))
	})
		.insert(ecs.ChildOf{s.id()})
	c.spawn(ui.Node{
		position_type: .absolute
		left:          ui.percent(0)
		top:           ui.percent(50)
		width:         ui.px(color_slider_thumb_size)
		height:        ui.px(color_slider_thumb_size)
		border:        ui.ui_rect_all(ui.px(2))
		border_radius: ui.border_radius_all(ui.val_max)
	})
		.insert(ui_widgets.SliderThumb{})
		.insert(ColorSliderThumb{})
		.insert(ui.border_color_all(palette.white))
		.insert(ui.Outline{
			width:  ui.px(1)
			offset: ui.px(0)
			color:  palette.black
		})
		.insert(ui.UiTransform{
			translation: ui.Val2{ui.percent(-50), ui.percent(-50)}
		})
		.insert(ecs.ChildOf{tc.id()})
	return s
}

struct ColorSliderPosItem {
	entity ecs.Entity
	value  &ui_widgets.SliderValue
	range  &ui_widgets.SliderRange
	slider ecs.With[ColorSlider]
}

struct ColorSliderThumbItem {
	parent &ecs.ChildOf
	thumb  ecs.With[ColorSliderThumb]
mut:
	transform ecs.Mut[ui.UiTransform]
}

struct FeathersComputedNodeItem {
	node &ui.ComputedNode
}

// UpdateColorSliderPos moves the thumbs to the slider values, in logical
// pixels along the thumb's parent (Bevy's `update_slider_pos`).
struct UpdateColorSliderPos {
mut:
	q_sliders       ecs.Query[ColorSliderPosItem]
	q_children      ecs.Query[FeathersChildrenItem]
	q_slider_thumb  ecs.Query[ColorSliderThumbItem]
	q_computed_node ecs.Query[FeathersComputedNodeItem]
}

fn (mut s UpdateColorSliderPos) run() ! {
	for it in s.q_sliders.iter() {
		for child in feathers_descendants(mut s.q_children, it.entity) {
			mut th := s.q_slider_thumb.get_mut(child) or { continue }
			track_node := s.q_computed_node.get(th.parent.parent) or { continue }
			if track_node.node.size.x <= 0 {
				continue
			}
			track_width := track_node.node.size.x * track_node.node.inverse_scale_factor
			thumb_offset := it.range.thumb_position(it.value.value) * track_width - color_slider_thumb_size * 0.5
			mut updated := *th.transform.get()
			updated.translation.x = ui.px(thumb_offset)
			if updated != *th.transform.get() {
				th.transform.get_mut().translation = updated.translation
			}
		}
	}
}

struct ColorSliderTrackColorItem {
	entity  ecs.Entity
	slider  &ColorSlider
	base    &SliderBaseColor
	changed ecs.Changed[SliderBaseColor]
}

struct ColorSliderGradientItem {
mut:
	gradient ecs.Mut[ui.BackgroundGradient]
}

// UpdateColorSliderTrackColor recolours the gradient of sliders whose base
// colour changed (Bevy's `update_track_color`).
struct UpdateColorSliderTrackColor {
mut:
	q_sliders  ecs.Query[ColorSliderTrackColorItem]
	q_children ecs.Query[FeathersChildrenItem]
	q_gradient ecs.Query[ColorSliderGradientItem]
}

fn (mut s UpdateColorSliderTrackColor) run() ! {
	for it in s.q_sliders.iter() {
		start, middle, end := it.slider.channel.gradient_ends(it.base.color)
		kids := s.q_children.get(it.entity) or { continue }
		if kids.children.entities.len < 2 {
			continue
		}
		mut g := s.q_gradient.get_mut(kids.children.entities[1]) or { continue }
		gradients := g.gradient.get().gradients
		if gradients.len != 2 {
			continue
		}
		left := gradients[0]
		right := gradients[1]
		if left is ui.LinearGradient && right is ui.LinearGradient {
			space := it.slider.channel.interpolation_color_space(it.base.color)
			mut left_stops := left.stops.clone()
			mut right_stops := right.stops.clone()
			if left_stops.len < 3 || right_stops.len < 3 {
				continue
			}
			left_stops[0].color = start
			left_stops[1].color = start
			left_stops[2].color = middle
			right_stops[0].color = end
			right_stops[1].color = end
			right_stops[2].color = middle
			mut dst := g.gradient.get_mut()
			dst.gradients = [
				ui.Gradient(ui.LinearGradient{
					...left
					stops:       left_stops
					color_space: space
				}),
				ui.Gradient(ui.LinearGradient{
					...right
					stops:       right_stops
					color_space: space
				}),
			]
		}
	}
}

// ColorSliderPlugin adds the colour slider systems (Bevy's
// `ColorSliderPlugin`).
pub struct ColorSliderPlugin {}

// build adds the thumb position and track colour systems in
// `PickingSystems.last`.
pub fn (p ColorSliderPlugin) build(mut a app.App) {
	a.add_systems(app.pre_update, ecs.chain([
		ecs.system(UpdateColorSliderPos{}),
		ecs.system(UpdateColorSliderTrackColor{}),
	]).in_set(ecs.set(picking.PickingSystems.last)))
}
