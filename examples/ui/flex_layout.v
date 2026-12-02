// flex_layout (Bevy's `examples/ui/layout/flex_layout.rs`): how `AlignItems` and
// `JustifyContent` compose to lay out text.
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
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

const align_items_color = color.srgb(1, 0.066, 0.349)
const justify_content_color = color.srgb(0.102, 0.522, 1)
const margin = ui.px(12)

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title: 'Volery Flex Layout Example'
			}
		})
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
	a.add_systems(app.startup, ecs.system(SpawnLayout{}))
		.run()
}

// pascal turns an enum value name into Rust's `Debug` spelling (`flex_start` →
// `FlexStart`).
fn pascal(s string) string {
	return s.split('_').map(it.capitalize()).join('')
}

struct SpawnLayout {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
}

fn (mut s SpawnLayout) run() ! {
	font := s.server.get().load[text.Font]('fonts/FiraSans-Bold.ttf')
	s.commands.spawn(camera.Camera2d{})
	root := s.commands.spawn(ui.Node{
		// fill the entire window
		width:          ui.percent(100)
		height:         ui.percent(100)
		flex_direction: .column
		align_items:    .center
		padding:        ui.ui_rect_all(margin)
		row_gap:        margin
	})
		.insert(ui.BackgroundColor{color.color_black})
		.id()
	// spawn the key
	key := s.commands.spawn(ui.Node{
		flex_direction: .row
	})
		.insert(ecs.ChildOf{root})
		.id()
	s.nested_text(key, font, align_items_color, ui.UiRect{ right: margin }, 'AlignItems')
	s.nested_text(key, font, justify_content_color, ui.UiRect{}, 'JustifyContent')
	grid := s.commands.spawn(ui.Node{
		width:          ui.percent(100)
		height:         ui.percent(100)
		flex_direction: .column
		row_gap:        margin
	})
		.insert(ecs.ChildOf{root})
		.id()
	// spawn one child node for each combination of `AlignItems` and `JustifyContent`
	justifications := [ui.JustifyContent.flex_start, .center, .flex_end, .space_evenly, .space_around,
		.space_between]
	alignments := [ui.AlignItems.baseline, .flex_start, .center, .flex_end, .stretch]
	for align_items in alignments {
		row := s.commands.spawn(ui.Node{
			width:          ui.percent(100)
			height:         ui.percent(100)
			flex_direction: .row
			column_gap:     margin
		})
			.insert(ecs.ChildOf{grid})
			.id()
		for justify_content in justifications {
			s.child_node(row, font, align_items, justify_content)
		}
	}
}

fn (mut s SpawnLayout) child_node(parent ecs.Entity, font asset.Handle[text.Font], align_items ui.AlignItems, justify_content ui.JustifyContent) {
	n := s.commands.spawn(ui.Node{
		flex_direction:  .column
		align_items:     align_items
		justify_content: justify_content
		width:           ui.percent(100)
		height:          ui.percent(100)
	})
		.insert(ui.BackgroundColor{color.srgb(0.25, 0.25, 0.25)})
		.insert(ecs.ChildOf{parent})
		.id()
	s.nested_text(n, font, align_items_color, ui.UiRect{}, pascal(align_items.str()))
	s.nested_text(n, font, justify_content_color, ui.UiRect{ top: ui.px(3) }, pascal(justify_content.str()))
}

// nested_text nests the text in a node, since margins and padding cannot be set
// on text nodes directly.
fn (mut s SpawnLayout) nested_text(parent ecs.Entity, font asset.Handle[text.Font], background color.Color, m ui.UiRect, caption string) {
	n := s.commands.spawn(ui.Node{
		margin:  m
		padding: ui.ui_rect_axes(ui.px(5), ui.px(1))
	})
		.insert(ui.BackgroundColor{background})
		.insert(ecs.ChildOf{parent})
		.id()
	s.commands.spawn(ui.Text{caption})
		.insert(text.TextFont{
			font: text.font(font)
		})
		.insert(text.TextColor{color.color_black})
		.insert(ecs.ChildOf{n})
}
