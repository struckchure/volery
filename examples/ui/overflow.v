// overflow (Bevy's `examples/ui/scroll_and_overflow/overflow.rs`): an image larger
// than its parent with visible, x-clipped, y-clipped and clipped overflow; a
// hovered image gets a red outline. Uses the Volery test image for Bevy's icon.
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
		.add_plugins(picking.DefaultPickingPlugins{})
		.add_plugins(ui_render.UiRenderPlugin{})
	a.add_plugins(sdl.SdlPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.system(UpdateOutlines{}))
		.run()
}

fn axis_name(a ui.OverflowAxis) string {
	return a.str().capitalize()
}

struct Setup {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{})
	img := s.server.get().load[image.Image]('textures/volery_test.png')
	root := s.commands.spawn(ui.Node{
		width:           ui.percent(100)
		height:          ui.percent(100)
		align_items:     .center
		justify_content: .center
	})
		.insert(ui.BackgroundColor{color.Color(css.antique_white)})
		.id()
	for overflow in [ui.Overflow{}, ui.Overflow{.clip, .visible}, ui.Overflow{.visible, .clip},
		ui.overflow_clip()] {
		col := s.commands.spawn(ui.Node{
			flex_direction: .column
			align_items:    .center
			margin:         ui.ui_rect_horizontal(ui.px(25))
		})
			.insert(ecs.ChildOf{root})
			.id()
		// Rust's `{:#?}` of the overflow
		caption := 'Overflow {\n    x: ${axis_name(overflow.x)},\n    y: ${axis_name(overflow.y)},\n}'
		box := s.commands.spawn(ui.Node{
			padding: ui.ui_rect_all(ui.px(10))
			margin:  ui.UiRect{
				bottom: ui.px(25)
			}
		})
			.insert(ui.BackgroundColor{color.srgb(0.25, 0.25, 0.25)})
			.insert(ecs.ChildOf{col})
			.id()
		s.commands.spawn(ui.Text{caption}).insert(ecs.ChildOf{box})
		frame := s.commands.spawn(ui.Node{
			width:    ui.px(100)
			height:   ui.px(100)
			padding:  ui.UiRect{
				left: ui.px(25)
				top:  ui.px(25)
			}
			border:   ui.ui_rect_all(ui.px(5))
			overflow: overflow
		})
			.insert(ui.border_color_all(color.color_black))
			.insert(ui.BackgroundColor{color.Color(css.gray)})
			.insert(ecs.ChildOf{col})
			.id()
		s.commands.spawn(ui.ImageNode{
			image: img
		})
			.insert(ui.Node{
				min_width:  ui.px(100)
				min_height: ui.px(100)
			})
			.insert(picking.Hovered{})
			.insert(ui.Outline{
				width:  ui.px(2)
				offset: ui.px(2)
				color:  color.color_none
			})
			.insert(ecs.ChildOf{frame})
	}
}

struct OutlineItem {
	outline ecs.Mut[ui.Outline]
	hovered ecs.Ref[picking.Hovered]
}

struct UpdateOutlines {
mut:
	q ecs.Query[OutlineItem]
}

fn (mut s UpdateOutlines) run() ! {
	for mut item in s.q.iter_mut() {
		if item.hovered.is_changed() {
			mut o := item.outline.get_mut()
			o.color = if item.hovered.get().hovered {
				color.Color(css.red)
			} else {
				color.color_none
			}
		}
	}
}
