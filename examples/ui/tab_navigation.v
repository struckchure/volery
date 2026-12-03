// tab_navigation (Bevy's `examples/ui/widgets/tab_navigation.rs`): four rows of
// buttons in tab groups (orders 0, 2, 1 and a modal group); Tab and Shift+Tab
// move the focus, shown as an outline; clicking a button focuses it, clicking
// the background clears the focus.
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.basic
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.input_focus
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
		.add_plugins(ui_render.UiRenderPlugin{})
		.add_plugins(picking.DefaultPickingPlugins{})
		.add_plugins(ui_widgets.UiWidgetsPlugins{})
	a.add_plugins(input_focus.InputFocusPlugin{})
		.add_plugins(input_focus.InputDispatchPlugin{})
		.add_plugins(input_focus.TabNavigationPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.group([ecs.system(FocusSystem{}), ecs.system(ButtonStyles{})]))
		.run()
}

struct ButtonEntity {
	entity ecs.Entity
	_      ecs.With[ui_widgets.Button]
}

// FocusSystem outlines the focused button.
struct FocusSystem {
	focus ecs.Res[input_focus.InputFocus]
mut:
	commands ecs.Commands
	buttons  ecs.Query[ButtonEntity]
}

fn (mut s FocusSystem) run() ! {
	if !s.focus.is_changed() {
		return
	}
	focused := focus_of(s.focus)
	for b in s.buttons.iter() {
		mut is_focused := false
		if f := focused {
			is_focused = f == b.entity
		}
		if is_focused {
			s.commands.entity(b.entity).insert(ui.Outline{
				color:  color.color_white
				width:  ui.px(2)
				offset: ui.px(2)
			})
		} else {
			s.commands.entity(b.entity).remove[ui.Outline]()
		}
	}
}

// ClearFocusOnClick clears the focus when the background is clicked.
struct ClearFocusOnClick {
mut:
	ev    ecs.On[picking.PointerClick]
	focus ecs.ResMut[input_focus.InputFocus]
}

fn (mut o ClearFocusOnClick) run() ! {
	o.focus.get_mut().clear()
	o.ev.propagate(false)
}

// FocusOnClick focuses the clicked button.
struct FocusOnClick {
mut:
	ev    ecs.On[picking.PointerClick]
	focus ecs.ResMut[input_focus.InputFocus]
}

fn (mut o FocusOnClick) run() ! {
	o.focus.get_mut().set(o.ev.entity(), .pressed)
	o.ev.propagate(false)
}

struct Setup {
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{})
	root := s.commands.spawn(ui.Node{
		width:           ui.percent(100)
		height:          ui.percent(100)
		display:         .flex
		flex_direction:  .column
		align_items:     .center
		justify_content: .center
		row_gap:         ui.px(6)
	})
		.observe(ecs.observer(ClearFocusOnClick{}))
		.id()
	rows := [
		RowSpec{'TabGroup 0', input_focus.tab_group(0), [0, 0, 0, 0]},
		RowSpec{'TabGroup 2', input_focus.tab_group(2), [3, 2, 1, 0]},
		RowSpec{'TabGroup 1', input_focus.tab_group(1), [0, 1, 2, 3]},
		RowSpec{'Modal TabGroup', input_focus.modal_tab_group(), [0, 3, 1, 2]},
	]
	for r in rows {
		s.commands.spawn(ui.Text{r.label}).insert(ecs.ChildOf{root})
		row := s.commands.spawn(ui.Node{
			display:        .flex
			flex_direction: .row
			column_gap:     ui.px(6)
			margin:         ui.UiRect{
				bottom: ui.px(10)
			}
		})
			.insert(r.group)
			.insert(ecs.ChildOf{root})
			.id()
		for i in r.indices {
			b := s.commands.spawn(ui.Node{
				width:           ui.px(200)
				height:          ui.px(65)
				border:          ui.ui_rect_all(ui.px(5))
				justify_content: .center
				align_items:     .center
			})
				.insert(ui_widgets.Button{})
				.insert(picking.Hovered{})
				.insert(ui.border_color_all(color.color_black))
				.insert(ui.BackgroundColor{normal_button})
				.insert(input_focus.TabIndex{i})
				.insert(ecs.ChildOf{row})
				.observe(ecs.observer(FocusOnClick{}))
				.id()
			s.commands.spawn(ui.Text{'TabIndex ${i}'})
				.insert(text.TextFont{
					font_size: text.FontSize.px(20)
				})
				.insert(text.TextColor{color.srgb(0.9, 0.9, 0.9)})
				.insert(ecs.ChildOf{b})
		}
	}
}

struct RowSpec {
	label   string
	group   input_focus.TabGroup
	indices []int
}

struct StyleItem {
	pressed ecs.Has[ui.Pressed]
	hovered ecs.Ref[picking.Hovered]
mut:
	bg     ecs.Mut[ui.BackgroundColor]
	border ecs.Mut[ui.BorderColor]
	_      ecs.With[ui_widgets.Button]
}

// ButtonStyles colours buttons by their pressed and hovered state.
struct ButtonStyles {
mut:
	buttons ecs.Query[StyleItem]
}

fn (mut s ButtonStyles) run() ! {
	for mut b in s.buttons.iter_mut() {
		bg, border := if b.pressed.value {
			pressed_button, color.Color(basic.red)
		} else if b.hovered.get().hovered {
			hovered_button, color.Color(basic.white)
		} else {
			normal_button, color.Color(basic.black)
		}
		if b.bg.get().color != bg {
			mut bgc := b.bg.get_mut()
			bgc.color = bg
			mut bc := b.border.get_mut()
			unsafe {
				*bc = ui.border_color_all(border)
			}
		}
	}
}

// focus_of reads the focused entity through a typed pointer: the pinned
// compiler loses a generic resource's type across modules.
fn focus_of(r ecs.Res[input_focus.InputFocus]) ?ecs.Entity {
	f := unsafe { &input_focus.InputFocus(r.get()) }
	return f.get()
}
