// button (Bevy's `examples/ui/widgets/button.rs`): a button restyled from its
// `Hovered` and `Pressed` state. The headless `ui_widgets.Button` keeps `Pressed`
// while the button is held; picking's UI backend keeps `Hovered`.
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.basic
import volery.pkg.dev_tools.ci_testing
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.picking
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.ui_widgets
import volery.pkg.window

const normal_button = color.srgb(0.15, 0.15, 0.15)
const hovered_button = color.srgb(0.25, 0.25, 0.25)
const pressed_button = color.srgb(0.35, 0.75, 0.35)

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
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(UpdateButtonAppearance{}))
		.run()
}

struct Setup {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{})
	// A full-screen container that centers the button
	root := s.commands.spawn(ui.Node{
		width:           ui.percent(100)
		height:          ui.percent(100)
		align_items:     .center
		justify_content: .center
	}).id()
	button := s.commands.spawn(ui.Node{
		width:           ui.px(150)
		height:          ui.px(65)
		border:          ui.ui_rect_all(ui.px(5))
		justify_content: .center
		align_items:     .center
		border_radius:   ui.border_radius_all(ui.val_max)
	})
		.insert(ui_widgets.Button{})
		.insert(picking.Hovered{})
		.insert(ui.border_color_all(color.color_black))
		.insert(ui.BackgroundColor{normal_button})
		.insert(ecs.ChildOf{root})
		.id()
	s.commands.spawn(ui.Text{'Button'})
		.insert(text.TextFont{
			font:      text.font(s.server.get().load[text.Font]('fonts/FiraSans-Bold.ttf'))
			font_size: text.FontSize.px(33)
		})
		.insert(text.TextColor{color.srgb(0.9, 0.9, 0.9)})
		.insert(ui.TextShadow{})
		.insert(ecs.ChildOf{button})
}

struct ButtonItem {
	hovered  ecs.Ref[picking.Hovered]
	pressed  ecs.Has[ui.Pressed]
	bg       ecs.Mut[ui.BackgroundColor]
	border   ecs.Mut[ui.BorderColor]
	children ecs.Ref[ecs.Children]
	_        ecs.With[ui_widgets.Button]
}

struct LabelItem {
	label ecs.Mut[ui.Text]
}

// Not a field named `labels`: the pinned compiler then mistypes
// `MainScheduleOrder.labels` in `pkg/app`.
struct UpdateButtonAppearance {
mut:
	buttons ecs.Query[ButtonItem]
	texts   ecs.Query[LabelItem]
}

// run restyles the button and updates its label to reflect its state.
fn (mut s UpdateButtonAppearance) run() ! {
	for mut b in s.buttons.iter_mut() {
		kids := b.children.get().entities
		if kids.len == 0 {
			continue
		}
		mut l := s.texts.get_mut(kids[0]) or { continue }
		caption, bg_color, border_c := if b.pressed.value {
			'Press', pressed_button, color.Color(basic.red)
		} else if b.hovered.get().hovered {
			'Hover', hovered_button, color.Color(basic.white)
		} else {
			'Button', normal_button, color.Color(basic.black)
		}
		if l.label.get().text != caption {
			mut t := l.label.get_mut()
			t.text = caption
		}
		if b.bg.get().color != bg_color {
			mut c := b.bg.get_mut()
			c.color = bg_color
			mut bc := b.border.get_mut()
			unsafe {
				*bc = ui.border_color_all(border_c)
			}
		}
	}
}
