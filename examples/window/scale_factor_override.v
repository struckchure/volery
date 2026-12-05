// scale_factor_override (Bevy's `examples/window/scale_factor_override.rs`):
// a 500x300 window with a scale-factor override of 1. Enter toggles the
// override, Up and Down change it; the title and a text node show the
// effective scale factor. Scripted runs press Up, Enter, Enter and Down and
// log each title, then exit; `VOLERY_INTERACTIVE=1` opens the real window.
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
import volery.pkg.color
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.input
import volery.pkg.log as vlog
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.sdl
import volery.pkg.text
import volery.pkg.ui
import volery.pkg.ui_render
import volery.pkg.window

const log = vlog.target('scale_factor_override')

struct CustomText {}

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				resolution: logical(500, 300, 1)
			}
		})
		.add_plugins(input.InputPlugin{})
	a.add_plugins(asset.AssetPlugin{})
		.add_plugins(image.ImagePlugin{})
		.add_plugins(mesh.MeshPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
	a.add_plugins(text.TextPlugin{})
		.add_plugins(ui.UiPlugin{})
		.add_plugins(ui_render.UiRenderPlugin{})
		.add_plugins(sdl.SdlPlugin{ script: script() })
	a.add_systems(app.startup, ecs.system(Setup{}))
		.add_systems(app.update, ecs.group([ecs.system(DisplayOverride{}),
			ecs.system(ToggleOverride{}), ecs.system(ChangeScaleFactor{})]))
		.run()
}

// logical is Bevy's `WindowResolution::new(w, h).with_scale_factor_override`
// (Volery's `WindowResolution.new` takes physical pixels).
fn logical(w f32, h f32, scale f32) window.WindowResolution {
	mut r := window.WindowResolution{}.with_scale_factor_override(scale)
	r.set(w, h)
	return r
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
		justify_content: .space_between
	}).id()
	panel := s.commands.spawn(ui.Node{
		width:  ui.px(300)
		height: ui.percent(100)
		border: ui.ui_rect_all(ui.px(2))
	})
		.insert(ui.BackgroundColor{color.srgb(0.65, 0.65, 0.65)})
		.insert(ecs.ChildOf{root})
		.id()
	s.commands.spawn(ui.Text{'Example text'})
		.insert(text.TextFont{ font_size: text.FontSize.px(25) })
		.insert(ui.Node{ align_self: .flex_end })
		.insert(CustomText{})
		.insert(ecs.ChildOf{panel})
}

struct WindowItem {
mut:
	w &window.Window
}

struct TextItem {
	_ ecs.With[CustomText]
mut:
	t &ui.Text
}

// DisplayOverride shows the scale factor in the title and the text (Bevy's
// `display_override`).
struct DisplayOverride {
mut:
	windows ecs.Query[WindowItem]
	texts   ecs.Query[TextItem]
}

fn (mut s DisplayOverride) run() ! {
	mut item := s.windows.single_mut() or { return }
	kind := if _ := item.w.resolution.scale_factor_override() {
		'(overridden)'
	} else {
		'(default)'
	}
	label := 'Scale factor: ${item.w.scale_factor():.1f} ${kind}'
	if item.w.title != label {
		log.info(label)
		item.w.title = label
	}
	for mut t in s.texts.iter_mut() {
		t.t.text = label
	}
}

// ToggleOverride switches the override between none and 1 on Enter (Bevy's
// `toggle_override`).
struct ToggleOverride {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	windows ecs.Query[WindowItem]
}

fn (mut s ToggleOverride) run() ! {
	if !s.keys.get().just_pressed(.enter) {
		return
	}
	mut item := s.windows.single_mut() or { return }
	next := if _ := item.w.resolution.scale_factor_override() { ?f32(none) } else { ?f32(1) }
	item.w.resolution.set_scale_factor_override(next)
}

// ChangeScaleFactor raises or lowers the override on Up and Down (Bevy's
// `change_scale_factor`).
struct ChangeScaleFactor {
	keys ecs.Res[input.ButtonInput[input.KeyCode]]
mut:
	windows ecs.Query[WindowItem]
}

fn (mut s ChangeScaleFactor) run() ! {
	mut item := s.windows.single_mut() or { return }
	f := item.w.resolution.scale_factor_override() or { return }
	k := s.keys.get()
	if k.just_pressed(.arrow_up) {
		item.w.resolution.set_scale_factor_override(f + 1)
	} else if k.just_pressed(.arrow_down) {
		item.w.resolution.set_scale_factor_override(if f - 1 < 1 { f32(1) } else { f - 1 })
	}
}

fn script() sdl.ScriptedInput {
	mut steps := []sdl.ScriptStep{}
	for i, code in [input.KeyCode.arrow_up, .enter, .enter, .arrow_down] {
		f := 2 + 3 * i
		steps << sdl.at(f, sdl.ScriptKey{ code: code, down: true })
		steps << sdl.at(f + 1, sdl.ScriptKey{ code: code })
	}
	return sdl.ScriptedInput{
		steps:      steps
		exit_after: 16
	}
}
