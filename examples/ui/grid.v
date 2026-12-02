// grid (Bevy's `examples/ui/layout/grid.rs`): an app frame laid out with CSS
// Grid: header, a square 4×4 grid of items, a sidebar with wrapping text and a
// footer.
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
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'Volery CSS Grid Layout Example'
				resolution: window.WindowResolution.new(800, 600)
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
	a.add_systems(app.startup, ecs.system(Setup{}))
		.run()
}

struct Setup {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
}

fn (mut s Setup) run() ! {
	font := s.server.get().load[text.Font]('fonts/FiraSans-Bold.ttf')
	s.commands.spawn(camera.Camera2d{})
	// Top-level grid (app frame): columns [min-content, minmax(0, 1fr)], rows
	// [auto, minmax(0, 1fr), 20px]
	root := s.commands.spawn(ui.Node{
		display:               .grid
		width:                 ui.percent(100)
		height:                ui.percent(100)
		grid_template_columns: [ui.single_track(ui.grid_min_content()),
			ui.single_track(ui.grid_flex(1))]
		grid_template_rows:    [ui.single_track(ui.grid_auto()), ui.single_track(ui.grid_flex(1)),
			ui.single_track(ui.grid_px(20))]
	})
		.insert(ui.BackgroundColor{color.color_white})
		.id()
	// Header, spanning both columns
	header := s.commands.spawn(ui.Node{
		display:     .grid
		grid_column: ui.grid_placement_span(2)
		padding:     ui.ui_rect_all(ui.px(6))
	})
		.insert(ecs.ChildOf{root})
		.id()
	s.commands.spawn(ui.Text{'Volery CSS Grid Layout Example'})
		.insert(text.TextFont{
			font: text.font(font)
		})
		.insert(text.TextColor{color.color_black})
		.insert(ecs.ChildOf{header})
	// Main content grid (auto placed in row 2, column 1): a square of 4×4 equal
	// tracks
	main_grid := s.commands.spawn(ui.Node{
		height:                ui.percent(100)
		aspect_ratio:          1.0
		display:               .grid
		padding:               ui.ui_rect_all(ui.px(24))
		grid_template_columns: [ui.repeated(4, [ui.grid_flex(1)])]
		grid_template_rows:    [ui.repeated(4, [ui.grid_flex(1)])]
		row_gap:               ui.px(12)
		column_gap:            ui.px(12)
	})
		.insert(ui.BackgroundColor{color.srgb(0.25, 0.25, 0.25)})
		.insert(ecs.ChildOf{root})
		.id()
	for c in [css.orange, css.bisque, css.blue, css.crimson, css.aqua, css.orange_red, css.dark_green,
		css.fuchsia, css.teal, css.alice_blue, css.crimson, css.antique_white, css.yellow,
		css.deep_pink, css.yellow_green, css.salmon] {
		s.item_rect(main_grid, color.Color(c))
	}
	// Right side bar (auto placed in row 2, column 2)
	sidebar := s.commands.spawn(ui.Node{
		display:            .grid
		align_items:        .start
		justify_items:      .center
		padding:            ui.ui_rect_all(ui.px(10))
		grid_template_rows: [ui.single_track(ui.grid_auto()), ui.single_track(ui.grid_auto()),
			ui.single_track(ui.grid_fr(1))]
		row_gap:            ui.px(10)
	})
		.insert(ui.BackgroundColor{color.Color(css.black)})
		.insert(ecs.ChildOf{root})
		.id()
	s.commands.spawn(ui.Text{'Sidebar'})
		.insert(text.TextFont{
			font: text.font(font)
		})
		.insert(ecs.ChildOf{sidebar})
	s.commands.spawn(ui.Text{'A paragraph of text which ought to wrap nicely. '.repeat(7).trim_space()})
		.insert(text.TextFont{
			font:      text.font(font)
			font_size: text.FontSize.px(13)
		})
		.insert(ecs.ChildOf{sidebar})
	s.commands.spawn(ui.Node{}).insert(ecs.ChildOf{sidebar})
	// Footer / status bar, spanning both columns
	s.commands.spawn(ui.Node{
		grid_column: ui.grid_placement_span(2)
	})
		.insert(ui.BackgroundColor{color.color_white})
		.insert(ecs.ChildOf{root})
	// Modal (absolutely positioned on top of the content, hidden)
	s.commands.spawn(ui.Node{
		position_type: .absolute
		margin:        ui.UiRect{
			top:    ui.px(100)
			bottom: ui.val_auto
			left:   ui.val_auto
			right:  ui.val_auto
		}
		width:         ui.percent(60)
		height:        ui.px(300)
		max_width:     ui.px(600)
	})
		.insert(camera.Visibility.hidden)
		.insert(ui.BackgroundColor{color.color_white.with_alpha(0.8)})
		.insert(ecs.ChildOf{root})
}

// item_rect spawns a coloured rectangle sized by its grid area.
fn (mut s Setup) item_rect(parent ecs.Entity, c color.Color) {
	n := s.commands.spawn(ui.Node{
		display: .grid
		padding: ui.ui_rect_all(ui.px(3))
	})
		.insert(ui.BackgroundColor{color.Color(css.black)})
		.insert(ecs.ChildOf{parent})
		.id()
	s.commands.spawn(ui.Node{}).insert(ui.BackgroundColor{c}).insert(ecs.ChildOf{n})
}
