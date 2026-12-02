// gradients (Bevy's `examples/ui/styling/gradients.rs`): linear, radial and conic
// gradients on rounded nodes with gradient borders; the large linear ones rotate,
// and Previous / Next switch the interpolation colour space. Volery has the
// Oklab and linear RGB spaces so far (Bevy has eleven).
import math as stdmath
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.css
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.picking
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.time as vtime
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.ui_widgets
import volery.pkg.window

const color_spaces = [ui.InterpolationColorSpace.oklaba, .linear_rgba]
const tau = f32(2 * stdmath.pi)

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(picking.DefaultPickingPlugins{})
		.add_plugins(ui_widgets.UiWidgetsPlugins{})
		.add_plugins(ui_render.UiRenderPlugin{})
	a.add_plugins(sdl.SdlPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.init_resource[AppSettings]()
	a.add_observer(ecs.observer(ChangeSpace{}))
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(Animate{}))
		.add_systems(app.update, ecs.system(ButtonStyle{}))
		.run()
}

struct PreviousButton {}

struct NextButton {}

struct CurrentColorSpaceLabel {}

struct AnimateMarker {}

struct AppSettings {
mut:
	color_space_current_index int
}

fn space_name(s ui.InterpolationColorSpace) string {
	return match s {
		.oklaba { 'Oklaba' }
		.linear_rgba { 'LinearRgba' }
	}
}

fn c(x color.Srgba) color.Color {
	return color.Color(x)
}

struct Setup {
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{})
	root := s.commands.spawn(ui.Node{
		flex_direction: .column
		row_gap:        ui.px(20)
		margin:         ui.ui_rect_all(ui.px(20))
	}).id()
	auto := ui.val_auto
	rainbow := [c(css.red), c(css.orange), c(css.yellow), c(css.green), c(css.blue), c(css.indigo),
		c(css.violet)]
	mut bands := [ui.color_stop(rainbow[0], auto)]
	for i in 1 .. 7 {
		p := ui.percent(f32(i) * 100 / 7)
		bands << ui.color_stop(rainbow[i - 1], p)
		bands << ui.color_stop(rainbow[i], p)
	}
	bands << ui.color_stop(rainbow[6], auto)
	sets := [
		[ui.color_stop(color.color_white, ui.percent(15)),
			ui.color_stop(color.color_black, ui.percent(85))],
		[ui.color_stop(c(css.red), auto), ui.color_stop(c(css.blue), auto),
			ui.color_stop(c(css.lime), auto)],
		bands,
	]
	widths := [f32(4), 4, 0]
	for si, stops in sets {
		b := widths[si]
		row := s.commands.spawn(ui.Node{}).insert(ecs.ChildOf{root}).id()
		col := s.commands.spawn(ui.Node{
			flex_direction: .column
			row_gap:        ui.px(5)
		})
			.insert(ecs.ChildOf{row})
			.id()
		for wh in [[f32(70), 70], [f32(35), 70], [f32(70), 35]] {
			line := s.commands.spawn(ui.Node{
				column_gap: ui.px(10)
			})
				.insert(ecs.ChildOf{col})
				.id()
			for i in 0 .. 8 {
				s.commands.spawn(ui.Node{
					width:         ui.px(wh[0])
					height:        ui.px(wh[1])
					border:        ui.ui_rect_all(ui.px(b))
					border_radius: ui.border_radius_all(ui.px(20))
				})
					.insert(ui.BackgroundGradient{[ui.Gradient(ui.LinearGradient{
						angle: f32(i) * tau / 8
						stops: stops.clone()
					})]})
					.insert(border_gradient())
					.insert(ecs.ChildOf{line})
			}
		}
		big := s.commands.spawn(ui.Node{}).insert(ecs.ChildOf{row}).id()
		gradients := [
			ui.Gradient(ui.LinearGradient{
				stops: stops.clone()
			}),
			ui.Gradient(ui.RadialGradient{
				stops: stops.clone()
				shape: .closest_side
			}),
			ui.Gradient(ui.ConicGradient{
				stops: stops.map(ui.AngularColorStop{
					color: it.color
				})
			}),
		]
		for g in gradients {
			s.commands.spawn(ui.Node{
				aspect_ratio:  1.0
				height:        ui.percent(100)
				border:        ui.ui_rect_all(ui.px(b))
				margin:        ui.UiRect{
					left: ui.px(20)
				}
				border_radius: ui.border_radius_all(ui.px(20))
			})
				.insert(ui.BackgroundGradient{[g]})
				.insert(border_gradient())
				.insert(AnimateMarker{})
				.insert(ecs.ChildOf{big})
		}
	}
	// Buttons
	buttons := s.commands.spawn(ui.Node{
		flex_direction:  .row
		align_items:     .center
		justify_content: .center
		column_gap:      ui.px(20)
	})
		.insert(ecs.ChildOf{root})
		.id()
	holder := s.commands.spawn(ui.Node{
		align_items:     .center
		justify_content: .center
	})
		.insert(ecs.ChildOf{buttons})
		.id()
	s.commands.spawn(ui.Text{'Current Space\n${space_name(color_spaces[0])}'})
		.insert(CurrentColorSpaceLabel{})
		.insert(ecs.ChildOf{holder})
	prev := s.button(buttons, 'Previous')
	s.commands.entity(prev).insert(PreviousButton{})
	next := s.button(buttons, 'Next')
	s.commands.entity(next).insert(NextButton{})
}

fn border_gradient() ui.BorderGradient {
	return ui.BorderGradient{[
		ui.Gradient(ui.LinearGradient{
			angle: 3 * tau / 8
			stops: [ui.color_stop(c(css.yellow), ui.val_auto),
				ui.color_stop(color.color_white, ui.val_auto),
				ui.color_stop(c(css.orange), ui.val_auto)]
		}),
	]}
}

fn (mut s Setup) button(parent ecs.Entity, caption string) ecs.Entity {
	b := s.commands.spawn(ui.Node{
		border:          ui.ui_rect_all(ui.px(2))
		padding:         ui.ui_rect_axes(ui.px(8), ui.px(4))
		justify_content: .center
		align_items:     .center
		border_radius:   ui.border_radius_all(ui.val_max)
	})
		.insert(ui_widgets.Button{})
		.insert(picking.Hovered{})
		.insert(ui.border_color_all(color.color_white))
		.insert(ui.BackgroundColor{color.color_black})
		.insert(ecs.ChildOf{parent})
		.id()
	s.commands.spawn(ui.Text{caption}).insert(ecs.ChildOf{b})
	return b
}

struct AnimItem {
	g ecs.Mut[ui.BackgroundGradient]
	_ ecs.With[AnimateMarker]
}

// Animate rotates the linear gradients.
struct Animate {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q ecs.Query[AnimItem]
}

fn (mut s Animate) run() ! {
	dt := s.clock.get().delta_secs()
	for mut item in s.q.iter_mut() {
		mut bg := item.g.get_mut()
		for i, g in bg.gradients {
			if g is ui.LinearGradient {
				bg.gradients[i] = ui.Gradient(ui.LinearGradient{
					...g
					angle: g.angle + 0.5 * dt
				})
			}
		}
	}
}

struct StyleItem {
	hovered ecs.Ref[picking.Hovered]
	border  ecs.Mut[ui.BorderColor]
}

// ButtonStyle outlines a hovered button in red (Bevy's PointerOver / PointerOut
// observers).
struct ButtonStyle {
mut:
	q ecs.Query[StyleItem]
}

fn (mut s ButtonStyle) run() ! {
	for mut item in s.q.iter_mut() {
		want := if item.hovered.get().hovered { c(css.red) } else { color.color_white }
		if item.border.get().top != want {
			mut bc := item.border.get_mut()
			unsafe {
				*bc = ui.border_color_all(want)
			}
		}
	}
}

struct ButtonKind {
	prev ecs.Has[PreviousButton]
	next ecs.Has[NextButton]
	_    ecs.With[ui_widgets.Button]
}

struct SpaceLabelItem {
	caption ecs.Mut[ui.Text]
	_       ecs.With[CurrentColorSpaceLabel]
}

struct GradientItem {
	g ecs.Mut[ui.BackgroundGradient]
}

// ChangeSpace switches the colour space when a button is activated (Bevy's
// `on_activate_change_space`).
struct ChangeSpace {
mut:
	ev        ecs.On[ui_widgets.Activate]
	settings  ecs.ResMut[AppSettings]
	buttons   ecs.Query[ButtonKind]
	captions  ecs.Query[SpaceLabelItem]
	gradients ecs.Query[GradientItem]
}

fn (mut s ChangeSpace) run() ! {
	mut step := 0
	if p := s.buttons.get(s.ev.entity()) {
		if p.prev.value != p.next.value {
			step = if p.next.value { 1 } else { -1 }
		}
	}
	if step == 0 {
		return
	}
	mut st := s.settings.get_mut()
	st.color_space_current_index = (st.color_space_current_index + step + color_spaces.len) % color_spaces.len
	space := color_spaces[st.color_space_current_index]
	for mut l in s.captions.iter_mut() {
		mut t := l.caption.get_mut()
		t.text = 'Current Space\n${space_name(space)}'
	}
	for mut item in s.gradients.iter_mut() {
		mut bg := item.g.get_mut()
		for i, g in bg.gradients {
			bg.gradients[i] = match g {
				ui.LinearGradient {
					ui.Gradient(ui.LinearGradient{
						...g
						color_space: space
					})
				}
				ui.RadialGradient {
					ui.Gradient(ui.RadialGradient{
						...g
						color_space: space
					})
				}
				ui.ConicGradient {
					ui.Gradient(ui.ConicGradient{
						...g
						color_space: space
					})
				}
			}
		}
	}
}
