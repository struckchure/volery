// multi_window_text (Bevy's `examples/window/multi_window_text.rs`): UI
// text and `Text2d` in two windows with different scale-factor overrides
// (1 and 2). The secondary window's 2D camera sees render layer 1; one
// `Text2d` is on layer 0, one on layer 1 and one on both. Bounded run: at
// frame 12 it captures both windows and checks the secondary one (scale 2)
// is twice the primary's physical size, then exits.
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.color.palettes.css
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.sprite_render
import volery.pkg.text
import volery.pkg.transform
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

const captures = ['build/multi_window_text_primary.png', 'build/multi_window_text_secondary.png']

struct Windows {
mut:
	secondary ecs.Entity
}

fn main() {
	os.mkdir_all('build') or { panic(err) }
	for c in captures {
		os.rm(c) or {}
	}
	mut a := app.App.new()
	a.insert_resource(Windows{})
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:      'Primary window'
				resolution: logical(640, 360, 1)
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(sprite_render.Text2dPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.startup, ecs.system(SetupScene{}))
		.add_systems(app.update, ecs.system(Capture{}))
	if a.run().is_error() {
		eprintln('multi_window_text exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	check() or {
		eprintln('multi_window_text: ${err}')
		exit(1)
	}
	println('MULTI_WINDOW_TEXT_PASS: scale factors 1 and 2, layered Text2d')
}

struct SetupScene {
mut:
	commands ecs.Commands
	windows  ecs.ResMut[Windows]
}

fn (mut s SetupScene) run() ! {
	s.commands.spawn(camera.Camera2d{})
	secondary_window := s.commands.spawn(window.Window{
		title:      'Secondary Window'
		resolution: logical(640, 360, 2)
	}).id()
	s.windows.get_mut().secondary = secondary_window
	secondary_window_camera := s.commands.spawn(camera.Camera2d{})
		.insert(camera.RenderLayers.layer(1))
		.insert(camera.render_target_window(secondary_window))
		.id()
	text_font := text.TextFont{
		font_size: text.FontSize.px(30)
	}
	primary_ui := s.commands.spawn(node()).id()
	s.commands.spawn(ui.Text{'UI Text Primary Window'})
		.insert(text_font)
		.insert(ui.TextShadow{})
		.insert(ecs.ChildOf{primary_ui})
	secondary_ui := s.commands.spawn(node())
		.insert(ui.UiTargetCamera{secondary_window_camera})
		.id()
	s.commands.spawn(ui.Text{'UI Text Secondary Window'})
		.insert(text_font)
		.insert(ui.TextShadow{})
		.insert(ecs.ChildOf{secondary_ui})
	s.commands.spawn(sprite_render.Text2d{'Text2d Primary Window'})
		.insert(text.TextColor{color.Color(css.yellow)})
		.insert(text_font)
		.insert(sprite_render.Text2dShadow{})
	s.commands.spawn(sprite_render.Text2d{'Text2d Secondary Window'})
		.insert(text.TextColor{color.Color(css.yellow)})
		.insert(text_font)
		.insert(sprite_render.Text2dShadow{})
		.insert(camera.RenderLayers.layer(1))
	s.commands.spawn(sprite_render.Text2d{'Text2d Both Windows'})
		.insert(text.TextColor{color.Color(css.light_cyan)})
		.insert(text_font)
		.insert(sprite_render.Text2dShadow{})
		.insert(camera.RenderLayers.from_layers([0, 1]))
		.insert(transform.from_translation(math.vec3(0, -50, 0)))
}

fn node() ui.Node {
	return ui.Node{
		position_type: .absolute
		top:           ui.px(12)
		left:          ui.px(12)
	}
}

// logical is a resolution of `w` × `h` logical pixels with a scale-factor
// override (Bevy's `WindowResolution::new(w, h).with_scale_factor_override`;
// Volery's `WindowResolution.new` takes physical pixels).
fn logical(w f32, h f32, scale f32) window.WindowResolution {
	mut r := window.WindowResolution{}.with_scale_factor_override(scale)
	r.set(w, h)
	return r
}

struct Capture {
	frames  ecs.Res[app.FrameCount]
	windows ecs.Res[Windows]
mut:
	commands ecs.Commands
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := s.frames.get().count
	if n == 12 {
		s.commands.spawn(render.Screenshot{ path: captures[0] })
		s.commands.spawn(render.Screenshot{
			path:   captures[1]
			window: s.windows.get().secondary
		})
	}
	if n >= 18 {
		s.exit.write(app.AppExit.success())
	}
}

fn check() ! {
	mut sizes := []int{}
	for c in captures {
		if !os.exists(c) {
			return error('missing ${c}')
		}
		img := image.decode(os.read_bytes(c)!, .png, false)!
		sizes << int(img.width)
	}
	if sizes[1] != 2 * sizes[0] {
		return error('secondary width ${sizes[1]}, expected twice ${sizes[0]}')
	}
}
