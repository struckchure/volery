// borders (Bevy's `examples/ui/styling/borders.rs`): bordered UI nodes with
// every combination of edges, square and rounded, plus elliptical corners.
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
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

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
	a.add_plugins(sdl.SdlPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.run()
}

const max_radius = f32(3.40282347e+38)

fn corner(x ui.Val, y ui.Val) ui.CornerRadius {
	return ui.CornerRadius{x, y}
}

// border_size is a full radius on a corner whose two edges both have a border.
fn border_size(x ui.Val, y ui.Val) ui.CornerRadius {
	r := if x != ui.px(0) && y != ui.px(0) { max_radius } else { f32(0) }
	return corner(ui.px(r), ui.px(r))
}

struct Setup {
mut:
	commands ecs.Commands
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{})
	// labels for the different border edges
	border_labels := ['None', 'All', 'Left', 'Right', 'Top', 'Bottom', 'Horizontal', 'Vertical',
		'Top Left', 'Bottom Left', 'Top Right', 'Bottom Right', 'Top Bottom Right', 'Top Bottom Left',
		'Top Left Right', 'Bottom Left Right']
	// all the different combinations of border edges, matching the labels
	p10 := ui.px(10)
	p20 := ui.px(20)
	borders := [
		ui.UiRect{},
		ui.ui_rect_all(p10),
		ui.UiRect{
			left: p10
		},
		ui.UiRect{
			right: p10
		},
		ui.UiRect{
			top: p10
		},
		ui.UiRect{
			bottom: p10
		},
		ui.ui_rect_horizontal(p10),
		ui.ui_rect_vertical(p10),
		ui.UiRect{
			left: p20
			top:  p10
		},
		ui.UiRect{
			left:   p10
			bottom: p20
		},
		ui.UiRect{
			right: p20
			top:   p10
		},
		ui.UiRect{
			right:  p10
			bottom: p10
		},
		ui.UiRect{
			right:  p10
			top:    p20
			bottom: p10
		},
		ui.UiRect{
			left:   p10
			top:    p10
			bottom: p10
		},
		ui.UiRect{
			left:  p20
			right: p10
			top:   p10
		},
		ui.UiRect{
			left:   p10
			right:  p10
			bottom: p20
		},
	]
	root := s.commands.spawn(ui.Node{
		margin:         ui.ui_rect_all(ui.px(25))
		flex_direction: .column
		align_self:     .stretch
		justify_self:   .stretch
	})
		.insert(ui.BackgroundColor{color.srgb(0.25, 0.25, 0.25)})
		.id()
	s.label(root, 'Borders')
	square := s.wrap_row(root)
	for i, b in borders {
		s.example(square, border_labels[i], b, ui.BorderRadius{}, ui.BorderRadius{})
	}
	s.label(root, 'Borders Rounded')
	rounded := s.wrap_row(root)
	full := ui.border_radius_all(ui.val_max)
	for i, b in borders {
		r := ui.BorderRadius{
			top_left:     border_size(b.left, b.top)
			top_right:    border_size(b.right, b.top)
			bottom_right: border_size(b.right, b.bottom)
			bottom_left:  border_size(b.left, b.bottom)
		}
		s.example(rounded, border_labels[i], b, r, full)
	}
	p8 := ui.px(8)
	p25 := ui.px(25)
	p12 := ui.px(12)
	ellipses := [
		ui.BorderRadius{corner(p25, p8), corner(p25, p8), corner(p25, p8), corner(p25, p8)},
		ui.BorderRadius{corner(p8, p25), corner(p8, p25), corner(p8, p25), corner(p8, p25)},
		ui.BorderRadius{corner(p25, p12), corner(p12, p25), corner(p25, p12), corner(p12, p25)},
		ui.BorderRadius{corner(ui.percent(50), ui.percent(20)), corner(ui.percent(20), ui.percent(50)), corner(ui.percent(50), ui.percent(20)), corner(ui.percent(20), ui.percent(50))},
	]
	for i, name in ['Ellipse Wide', 'Ellipse Tall', 'Ellipse Mixed', 'Ellipse Percent'] {
		s.example(rounded, name, ui.ui_rect_all(p10), ellipses[i], full)
	}
}

fn (mut s Setup) wrap_row(parent ecs.Entity) ecs.Entity {
	return s.commands.spawn(ui.Node{
		margin:    ui.ui_rect_all(ui.px(25))
		flex_wrap: .wrap
	})
		.insert(ecs.ChildOf{parent})
		.id()
}

fn (mut s Setup) example(parent ecs.Entity, caption string, border ui.UiRect, radius ui.BorderRadius, inner_radius ui.BorderRadius) {
	col := s.commands.spawn(ui.Node{
		flex_direction: .column
		align_items:    .center
	})
		.insert(ecs.ChildOf{parent})
		.id()
	b := s.commands.spawn(ui.Node{
		width:           ui.px(50)
		height:          ui.px(50)
		border:          border
		margin:          ui.ui_rect_all(ui.px(20))
		align_items:     .center
		justify_content: .center
		border_radius:   radius
	})
		.insert(ui.BackgroundColor{color.Color(css.maroon)})
		.insert(ui.BorderColor{
			top:    color.Color(css.red)
			bottom: color.Color(css.yellow)
			left:   color.Color(css.green)
			right:  color.Color(css.blue)
		})
		.insert(ui.Outline{
			width:  ui.px(6)
			offset: ui.px(6)
			color:  color.color_white
		})
		.insert(ecs.ChildOf{col})
		.id()
	s.commands.spawn(ui.Node{
		width:         ui.px(10)
		height:        ui.px(10)
		border_radius: inner_radius
	})
		.insert(ui.BackgroundColor{color.Color(css.yellow)})
		.insert(ecs.ChildOf{b})
	s.commands.spawn(ui.Text{caption})
		.insert(text.TextFont{
			font_size: text.FontSize.px(9)
		})
		.insert(ecs.ChildOf{col})
}

// label is a heading with a margin.
fn (mut s Setup) label(parent ecs.Entity, caption string) {
	n := s.commands.spawn(ui.Node{
		margin: ui.ui_rect_all(ui.px(25))
	})
		.insert(ecs.ChildOf{parent})
		.id()
	s.commands.spawn(ui.Text{caption})
		.insert(text.TextFont{
			font_size: text.FontSize.px(20)
		})
		.insert(ecs.ChildOf{n})
}
