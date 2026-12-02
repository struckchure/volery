// generic_font_families (Bevy's `examples/ui/text/generic_font_families.rs`):
// text in the generic sans-serif, serif, fantasy, cursive and monospace families,
// which resolve to installed fonts. Needs system font discovery (macOS so far).
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.css
import volery.pkg.color.palettes.tailwind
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

const font_size = text.FontSize.px(25)

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(text.TextPlugin{
		system_font_discovery: true
	})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
	a.add_plugins(sdl.SdlPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
	a.add_systems(app.startup, ecs.system(Setup{}))
		.run()
}

struct Setup {
mut:
	commands    ecs.Commands
	font_system ecs.ResMut[text.FontCx]
}

fn (mut s Setup) run() ! {
	s.commands.spawn(camera.Camera2d{})
	grid := s.commands.spawn(ui.Node{
		display:               .grid
		grid_template_columns: [ui.repeated(3, [ui.grid_fr(1)])]
		margin:                ui.ui_rect_all(ui.val_auto)
		row_gap:               ui.px(25)
		column_gap:            ui.px(15)
	}).id()
	title := s.commands.spawn(ui.Node{
		justify_self: .center
		grid_column:  ui.grid_placement_span(3)
		margin:       ui.UiRect{
			bottom: ui.px(15)
		}
	})
		.insert(ui.Text{'Generic Font Families'})
		.insert(text.TextFont.from_font_size(font_size))
		.insert(text.Underline{})
		.insert(ecs.ChildOf{grid})
		.id()
	_ = title
	outline := ui.Outline{
		color:  color.Color(tailwind.zinc_600)
		width:  ui.px(2)
		offset: ui.px(4)
	}
	cx := s.font_system.get()
	for g, description in {
		text.GenericFontFamily.sans_serif: 'generic sans serif font'
		.serif:                            'generic serif font'
		.fantasy:                          'generic fantasy font'
		.cursive:                          'generic cursive font'
		.monospace:                        'generic monospace font'
	} {
		source := text.generic_family(g)
		s.commands.spawn(ui.Text{description})
			.insert(text.TextFont{
				...text.TextFont.from_source(source)
				font_size: font_size
			})
			.insert(text.TextColor{color.Color(css.wheat)})
			.insert(text.TextLayout.justify(.center))
			.insert(outline)
			.insert(ecs.ChildOf{grid})
		s.commands.spawn(ui.Text{'FontSource::Generic(${rust_name(g)})'})
			.insert(text.TextFont.from_font_size(font_size))
			.insert(text.TextColor{color.Color(css.yellow)})
			.insert(text.TextLayout.justify(.center))
			.insert(outline)
			.insert(ecs.ChildOf{grid})
		// The family name the generic family resolves to.
		family_name := cx.get_family(source) or { '(none)' }
		s.commands.spawn(ui.Text{family_name})
			.insert(text.TextFont.from_font_size(font_size))
			.insert(text.TextLayout.justify(.center))
			.insert(outline)
			.insert(ecs.ChildOf{grid})
	}
}

// rust_name is the generic family's Rust variant name, as Bevy's `{:?}` prints.
fn rust_name(g text.GenericFontFamily) string {
	return g.str().split('_').map(it.capitalize()).join('')
}
