// window_resizing (Bevy's `examples/window/window_resizing.rs`): keys 1, 2 and
// 3 resize the window to 640x360, 800x600 and 1920x1080, and the text shows
// each size `WindowResized` reports.
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.math
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

struct ResolutionSettings {
	large  math.Vec2
	medium math.Vec2
	small  math.Vec2
}

struct ResolutionText {}

fn main() {
	mut a := app.App.new()
	a.insert_resource(ResolutionSettings{
		large:  math.vec2(1920, 1080)
		medium: math.vec2(800, 600)
		small:  math.vec2(640, 360)
	})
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
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.startup, ecs.group([ecs.system(SetupCamera{}), ecs.system(SetupUi{})]))
		.add_systems(app.update, ecs.group([ecs.system(OnResize{}), ecs.system(ToggleResolution{})]))
		.run()
}

struct SetupCamera {
mut:
	commands ecs.Commands
}

fn (mut s SetupCamera) run() ! {
	s.commands.spawn(camera.Camera2d{})
}

struct SetupUi {
mut:
	commands ecs.Commands
}

fn (mut s SetupUi) run() ! {
	root := s.commands.spawn(ui.Node{
		width: ui.percent(100)
	}).id()
	s.commands.spawn(ui.Text{'Resolution'})
		.insert(text.TextFont{ font_size: text.FontSize.px(42) })
		.insert(ResolutionText{})
		.insert(ecs.ChildOf{root})
}

struct WindowItem {
mut:
	w &window.Window
}

// ToggleResolution sets the window's logical size from the number keys
// (Bevy's `toggle_resolution`).
struct ToggleResolution {
	keys       ecs.Res[input.ButtonInput[input.KeyCode]]
	resolution ecs.Res[ResolutionSettings]
mut:
	windows ecs.Query[WindowItem]
}

fn (mut s ToggleResolution) run() ! {
	mut item := s.windows.single_mut() or { return }
	r := s.resolution.get()
	k := s.keys.get()
	for pair in [KeyRes{.digit1, r.small}, KeyRes{.digit2, r.medium}, KeyRes{.digit3, r.large}] {
		if k.just_pressed(pair.key) {
			item.w.resolution.set(pair.res.x, pair.res.y)
		}
	}
}

struct KeyRes {
	key input.KeyCode
	res math.Vec2
}

struct ResolutionTextItem {
mut:
	t &ui.Text
	_ ecs.With[ResolutionText]
}

// OnResize shows each new size (Bevy's `on_resize_system`).
struct OnResize {
mut:
	text   ecs.Query[ResolutionTextItem]
	resize ecs.MessageReader[window.WindowResized]
}

fn (mut s OnResize) run() ! {
	events := s.resize.read()
	mut item := s.text.single_mut() or { return }
	for e in events {
		item.t.text = '${e.width:.1f} x ${e.height:.1f}'
	}
}
