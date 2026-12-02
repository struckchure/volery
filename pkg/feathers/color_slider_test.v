module feathers

import math as fmath
import volery.pkg.app
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.feathers.palette
import volery.pkg.input
import volery.pkg.input_focus
import volery.pkg.math
import volery.pkg.picking
import volery.pkg.ui
import volery.pkg.ui_render.quads
import volery.pkg.ui_widgets
import volery.pkg.window

// Colour slider tests (Bevy's Feathers has none).

fn color_slider_app() &app.App {
	mut a := app.App.new()
	a.add_plugins(input.InputPlugin{})
	a.add_plugins(input_focus.InputFocusPlugin{})
	a.add_plugins(input_focus.InputDispatchPlugin{})
	a.add_plugins(ui_widgets.UiWidgetsPlugins{})
	a.add_plugins(FeathersCorePlugin{})
	a.insert_resource(UiTheme{create_dark_theme()})
	a.init_resource[ColorSliderChanges]()
	mut w := a.world_mut()
	win := w.spawn(window.Window{})
	w.insert(win, window.PrimaryWindow{}) or { panic(err) }
	a.update()
	return a
}

struct ColorSliderChanges {
mut:
	values []f32
}

struct RecordColorSliderChange {
mut:
	ev      ecs.On[ui_widgets.ValueChange[f32]]
	changes ecs.ResMut[ColorSliderChanges]
}

fn (mut o RecordColorSliderChange) run() ! {
	o.changes.get_mut().values << o.ev.event().value
}

fn spawn_color_slider(mut a app.App, props ColorSliderProps) ecs.Entity {
	mut c := a.world_mut().commands()
	s := color_slider(mut c, props).observe(ecs.observer(RecordColorSliderChange{})).id()
	a.world_mut().flush_commands()
	return s
}

// color_slider_gradients returns the gradients of the slider's gradient
// child.
fn color_slider_gradients(w &ecs.World, s ecs.Entity) []ui.LinearGradient {
	g := w.get[ui.BackgroundGradient](w.children(s)[1]) or { return [] }
	mut out := []ui.LinearGradient{}
	for gr in g.gradients {
		if gr is ui.LinearGradient {
			out << gr
		}
	}
	return out
}

fn color_slider_thumb(w &ecs.World, s ecs.Entity) ecs.Entity {
	return w.children(w.children(s)[2])[0]
}

fn color_slider_channel(w &ecs.World, s ecs.Entity) ColorChannel {
	return w.get[ColorSlider](s) or { panic('no ColorSlider') }.channel
}

fn colors_near(a color.Color, b color.Color) bool {
	x := a.to_srgba()
	y := b.to_srgba()
	return near_f32(x.red, y.red) && near_f32(x.green, y.green) && near_f32(x.blue, y.blue)
		&& near_f32(x.alpha, y.alpha)
}

fn near_f32(a f32, b f32) bool {
	d := a - b
	return d < 0.001 && d > -0.001
}

fn test_color_slider_spawns_track_gradient_and_thumb() {
	mut a := color_slider_app()
	s := spawn_color_slider(mut a, value: 0.5, channel: .red)
	w := a.world()
	assert w.get[FeathersColorSlider](s) != none
	assert color_slider_channel(w, s) == .red
	sl := w.get[ui_widgets.Slider](s)?
	assert sl.track_click == .snap
	assert sl.orientation == .horizontal
	assert w.get[ui_widgets.SliderValue](s)?.value == 0.5
	r := w.get[ui_widgets.SliderRange](s)?
	assert r.start() == 0 && r.end() == 1
	assert w.get[SliderBaseColor](s)?.color == color.color_white
	assert w.get[input_focus.TabIndex](s) != none
	assert w.get[FocusIndicator](s) != none
	cur := w.get[picking.EntityCursor](s)?
	assert cur.eq_cursor_icon(window.CursorIcon(window.SystemCursorIcon.pointer))
	n := w.get[ui.Node](s)?
	assert n.display == .grid
	assert n.height == ui.px(16)
	kids := w.children(s)
	assert kids.len == 3
	// The track draws the alpha pattern.
	assert w.get[ColorSliderTrack](kids[0]) != none
	assert w.get[quads.MaterialNode](kids[0])?.material == alpha_pattern_material
	assert w.get[ui.Node](kids[0])?.margin == ui.ui_rect_vertical(ui.px(3))
	// The gradient runs from both ends to the middle.
	gs := color_slider_gradients(w, s)
	assert gs.len == 2
	assert near_f32(gs[0].angle, f32(fmath.pi * 0.5))
	assert near_f32(gs[1].angle, f32(fmath.pi * 1.5))
	assert gs[0].stops.len == 5
	assert gs[0].stops[1].point == ui.px(7)
	assert gs[0].stops[2].point == ui.percent(50)
	// The thumb.
	thumb := color_slider_thumb(w, s)
	assert w.get[ui_widgets.SliderThumb](thumb) != none
	assert w.get[ColorSliderThumb](thumb) != none
	assert w.get[ui.BorderColor](thumb)?.top == palette.white
	assert w.get[ui.Outline](thumb)?.color == palette.black
	tn := w.get[ui.Node](thumb)?
	assert tn.width == ui.px(14) && tn.height == ui.px(14)
	assert w.get[ui.UiTransform](thumb)?.translation == ui.Val2{ui.percent(-50), ui.percent(-50)}
}

fn test_color_slider_default_channel_and_hue_range() {
	mut a := color_slider_app()
	s := spawn_color_slider(mut a)
	h := spawn_color_slider(mut a, value: 90, channel: .hsl_hue)
	o := spawn_color_slider(mut a, channel: .okhsl_hue)
	w := a.world()
	assert color_slider_channel(w, s) == .alpha
	assert w.get[ui_widgets.SliderRange](h)?.end() == 360
	assert w.get[ui_widgets.SliderValue](h)?.value == 90
	assert w.get[ui_widgets.SliderRange](o)?.end() == 360
	assert ColorChannel.okhsl_lightness.range().end() == 1
	assert ColorChannel.hsl_saturation.range().end() == 1
}

// The gradient ends follow Bevy's `ColorChannel::gradient_ends`.
fn test_color_channel_gradient_ends() {
	base := color.srgb(0.2, 0.4, 0.6)
	r0, r1, r2 := ColorChannel.red.gradient_ends(base)
	assert r0 == color.srgb(0, 0.4, 0.6)
	assert r1 == color.srgb(0.5, 0.4, 0.6)
	assert r2 == color.srgb(1, 0.4, 0.6)
	g0, _, g2 := ColorChannel.green.gradient_ends(base)
	assert g0 == color.srgb(0.2, 0, 0.6) && g2 == color.srgb(0.2, 1, 0.6)
	b0, _, b2 := ColorChannel.blue.gradient_ends(base)
	assert b0 == color.srgb(0.2, 0.4, 0) && b2 == color.srgb(0.2, 0.4, 1)
	h0, h1, h2 := ColorChannel.hsl_hue.gradient_ends(base)
	assert h0 == color.hsl(0.0001, 1, 0.5)
	assert h1 == color.hsl(180, 1, 0.5)
	assert h2 == color.hsl(360 - 0.0001, 1, 0.5)
	hsla := base.to_hsla()
	s0, s1, s2 := ColorChannel.hsl_saturation.gradient_ends(base)
	assert s0 == color.hsl(hsla.hue, 0, hsla.lightness)
	assert s1 == color.hsl(hsla.hue, 0.5, hsla.lightness)
	assert s2 == color.hsl(hsla.hue, 1, hsla.lightness)
	l0, _, l2 := ColorChannel.hsl_lightness.gradient_ends(base)
	assert l0 == color.hsl(hsla.hue, hsla.saturation, 0)
	assert l2 == color.hsl(hsla.hue, hsla.saturation, 1)
	// The HSL ends of the base colour mix back to it.
	assert colors_near(color.hsl(hsla.hue, hsla.saturation, hsla.lightness), base)
	ok := base.to_okhsla()
	os0, _, os2 := ColorChannel.okhsl_saturation.gradient_ends(base)
	assert os0 == color.okhsl(ok.hue, 0, ok.lightness)
	assert os2 == color.okhsl(ok.hue, 1, ok.lightness)
	ol0, _, ol2 := ColorChannel.okhsl_lightness.gradient_ends(base)
	assert ol0 == color.okhsl(ok.hue, ok.saturation, 0)
	assert ol2 == color.okhsl(ok.hue, ok.saturation, 1)
	assert colors_near(color.okhsl(ok.hue, ok.saturation, ok.lightness), base)
	oh0, _, oh2 := ColorChannel.okhsl_hue.gradient_ends(base)
	assert oh0 == color.okhsl(0.0001, 1, 0.5) && oh2 == color.okhsl(360 - 0.0001, 1, 0.5)
	a0, a1, a2 := ColorChannel.alpha.gradient_ends(base)
	assert a0 == color.srgba(0.2, 0.4, 0.6, 0)
	assert a1 == color.srgba(0.2, 0.4, 0.6, 0.5)
	assert a2 == base
	// Gradient colour spaces (Volery has Oklab and linear RGB only).
	assert ColorChannel.red.interpolation_color_space(base) == .linear_rgba
	assert ColorChannel.okhsl_hue.interpolation_color_space(base) == .oklaba
	assert ColorChannel.alpha.interpolation_color_space(color.oklab(0.5, 0, 0)) == .oklaba
	assert ColorChannel.alpha.interpolation_color_space(base) == .linear_rgba
}

// `SliderBaseColor` recolours the gradient stops (Bevy's
// `update_track_color`).
fn test_color_slider_base_color_updates_gradient() {
	mut a := color_slider_app()
	s := spawn_color_slider(mut a, value: 0.5, channel: .green)
	a.update()
	// The required white base colour applies on the first update.
	mut gs := color_slider_gradients(a.world(), s)
	assert colors_near(gs[0].stops[0].color, color.srgb(1, 0, 1))
	base := color.srgb(0.25, 0.5, 0.75)
	a.world_mut().insert(s, SliderBaseColor{base}) or { panic(err) }
	a.update()
	gs = color_slider_gradients(a.world(), s)
	start, middle, end := ColorChannel.green.gradient_ends(base)
	assert gs[0].stops[0].color == start
	assert gs[0].stops[1].color == start
	assert gs[0].stops[2].color == middle
	assert gs[1].stops[0].color == end
	assert gs[1].stops[1].color == end
	assert gs[1].stops[2].color == middle
	assert gs[0].stops[3].color == color.color_none, 'stops past the middle are untouched'
	assert gs[0].color_space == .linear_rgba
	// An Okhsl channel mixes in Oklab.
	o := spawn_color_slider(mut a, channel: .okhsl_lightness)
	a.world_mut().insert(o, SliderBaseColor{base}) or { panic(err) }
	a.update()
	assert color_slider_gradients(a.world(), o)[1].color_space == .oklaba
}

// The thumb moves to the value along its parent's width (Bevy's
// `update_slider_pos`).
fn test_color_slider_thumb_follows_value() {
	mut a := color_slider_app()
	s := spawn_color_slider(mut a, value: 0.25, channel: .red)
	mut w := a.world_mut()
	thumb := color_slider_thumb(w, s)
	w.insert(w.children(s)[2], ui.ComputedNode{ size: math.vec2(200, 16) }) or { panic(err) }
	a.update()
	assert a.world().get[ui.UiTransform](thumb)?.translation == ui.Val2{ui.px(50 - 7), ui.percent(-50)}
	a.world_mut().insert(s, ui_widgets.SliderValue{1}) or { panic(err) }
	a.update()
	assert a.world().get[ui.UiTransform](thumb)?.translation.x == ui.px(200 - 7)
	// Physical pixels are scaled to logical ones.
	a.world_mut().insert(w.children(s)[2], ui.ComputedNode{
		size:                 math.vec2(400, 32)
		inverse_scale_factor: 0.5
	}) or { panic(err) }
	a.world_mut().insert(s, ui_widgets.SliderValue{0.5}) or { panic(err) }
	a.update()
	assert a.world().get[ui.UiTransform](thumb)?.translation.x == ui.px(100 - 7)
}

// A press on the track snaps the value under the pointer (the headless
// slider's `TrackClick.snap`), emitting `ValueChange[f32]`.
fn test_color_slider_press_emits_value_change() {
	mut a := color_slider_app()
	s := spawn_color_slider(mut a, value: 0, channel: .blue)
	mut w := a.world_mut()
	// A 114 px slider with a 14 px thumb has a 100 px track, centred on the
	// origin.
	w.insert(s, ui.ComputedNode{ size: math.vec2(114, 16) }) or { panic(err) }
	w.insert(color_slider_thumb(w, s), ui.ComputedNode{ size: math.vec2(14, 14) }) or {
		panic(err)
	}
	w.trigger(picking.PointerPress{
		entity:  s
		pointer: picking.Pointer{
			position: math.vec2(25, 0)
		}
	})
	values := a.world().resource[ColorSliderChanges]().values
	assert values.len == 1
	assert near_f32(values[0], 0.75)
	// Disabled sliders don't emit.
	mut w2 := a.world_mut()
	w2.insert(s, ui.InteractionDisabled{}) or { panic(err) }
	w2.trigger(picking.PointerPress{
		entity: s
	})
	assert a.world().resource[ColorSliderChanges]().values.len == 1
}
