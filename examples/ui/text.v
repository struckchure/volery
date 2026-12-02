// text (Bevy's `examples/ui/text/text.rs`): UI text with a colour animation,
// a frame rate counter made of a text and a span, a shadow, an underline and a
// wrapped, centre-justified paragraph.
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
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.time as vtime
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
		.add_systems(app.update, ecs.system(TextColorSystem{}))
		.add_systems(app.update, ecs.system(FpsSystem{}))
		.run()
}

// FpsText marks the span showing the frame rate.
struct FpsText {}

// AnimatedText marks the text whose colour changes.
struct AnimatedText {}

struct Setup {
mut:
	commands ecs.Commands
	server   ecs.Res[asset.AssetServer]
}

fn (mut s Setup) run() ! {
	bold := s.server.get().load[text.Font]('fonts/FiraSans-Bold.ttf')
	s.commands.spawn(camera.Camera2d{})
	// Text with one section, bottom right, animated colour
	s.commands.spawn(ui.Text{'hello\nvolery!'})
		.insert(text.TextFont{
			font:      text.font(bold)
			font_size: text.FontSize.px(67)
		})
		.insert(ui.TextShadow{})
		.insert(text.TextLayout.justify(.center))
		.insert(ui.Node{
			position_type: .absolute
			bottom:        ui.px(5)
			right:         ui.px(5)
		})
		.insert(AnimatedText{})
	// Text with multiple sections, top left
	fps := s.commands.spawn(ui.Text{'FPS: '})
		.insert(text.TextFont{
			font:      text.font(bold)
			font_size: text.FontSize.px(42)
		})
		.insert(text.Underline{})
		.id()
	span := s.commands.spawn(text.TextSpan{''})
		.insert(text.TextFont{
			font_size: text.FontSize.px(33)
		})
		.insert(text.TextColor{color.Color(css.gold)})
		.insert(FpsText{})
		.id()
	s.commands.entity(span).insert(ecs.ChildOf{fps})
	// A long paragraph with a limited width, top right
	s.commands.spawn(ui.Text{'This text is very long, has a limited width, is centered, is positioned in the top right and is also colored pink.'})
		.insert(text.TextFont{
			font:      text.font(bold)
			font_size: text.FontSize.px(25)
		})
		.insert(text.TextColor{color.srgb(0.8, 0.2, 0.7)})
		.insert(text.TextLayout.justify(.center))
		.insert(ui.Node{
			position_type: .absolute
			top:           ui.px(5)
			right:         ui.px(5)
			max_width:     ui.px(300)
		})
		.insert(text.TextBackgroundColor{color.color_black.with_alpha(0.5)})
}

struct AnimatedItem {
	c ecs.Mut[text.TextColor]
	_ ecs.With[AnimatedText]
}

struct TextColorSystem {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q ecs.Query[AnimatedItem]
}

fn (mut s TextColorSystem) run() ! {
	t := s.clock.get().elapsed_secs()
	for mut item in s.q.iter_mut() {
		mut c := item.c.get_mut()
		c.color = color.Color(color.Hsla{f32(stdmath.fmod(f64(t) * 60, 360)), 0.8, 0.6, 1})
	}
}

struct FpsItem {
	span ecs.Mut[text.TextSpan]
	_    ecs.With[FpsText]
}

struct FpsSystem {
	clock ecs.Res[vtime.Time[vtime.Empty]]
mut:
	q ecs.Query[FpsItem]
}

fn (mut s FpsSystem) run() ! {
	dt := s.clock.get().delta_secs()
	value := if dt > 0 { '${1 / dt:.2f}' } else { '' }
	for mut item in s.q.iter_mut() {
		if item.span.get().text != value {
			mut span := item.span.get_mut()
			span.text = value
		}
	}
}
