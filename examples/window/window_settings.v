// window_settings is Bevy's `examples/window/window_settings.rs`: a window
// created hidden with custom settings, then changed by keys: V toggles
// vsync, T cycles the window level, Space toggles cursor grab, F the theme,
// 1–3 the minimize / maximize / close buttons; mouse buttons cycle the
// cursor icon; the title shows the seconds since startup.
//
// Not in Bevy: no diagnostics plugins (their output is not deterministic),
// and a scripted input presses the keys and exits, so the output can be
// checked headless. Run it with `VOLERY_INTERACTIVE=1` to try it yourself.
import volery
import volery.app
import volery.asset
import volery.camera
import volery.dev_tools.ci_testing
import volery.ecs
import volery.input
import volery.log as vlog
import volery.render
import volery.sdl
import volery.time as vtime
import volery.window

const log = vlog.target('window_settings')

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: window.Window{
				title:           'I am a window!'
				name:            'volery.app'
				resolution:      window.WindowResolution.new(500, 300)
				present_mode:    .auto_vsync
				window_theme:    .dark
				enabled_buttons: window.EnabledButtons{
					maximize: false
				}
				visible:         false
			}
		})
		.add_plugins(input.InputPlugin{})
		.add_plugins(asset.AssetPlugin{})
		.add_plugins(camera.CameraPlugin{})
		.add_plugins(render.RenderPlugin{})
		.add_plugins(ci_testing.CiTestingPlugin{})
		.add_plugins(sdl.SdlPlugin{ script: script() })
		.add_systems(app.startup, ecs.system(InitCursorIcons{}))
		.add_systems(app.update, ecs.system(ChangeTitle{}), ecs.system(ToggleTheme{}),
			ecs.system(ToggleCursor{}), ecs.system(ToggleVsync{}), ecs.system(ToggleWindowControls{}),
			ecs.system(CycleCursorIcon{}), ecs.system(SwitchLevel{}), ecs.system(MakeVisible{}))
		.run()
}

struct WindowItem {
mut:
	w &window.Window
}

struct MakeVisible {
mut:
	window ecs.Single[WindowItem]
	frames ecs.Res[app.FrameCount]
}

// The window starts hidden and is shown on the third frame, after the
// first frames have been drawn (Bevy avoids a white flash this way).
fn (mut s MakeVisible) run() ! {
	if s.frames.get().count == 3 {
		mut w := s.window.get().w
		w.visible = true
	}
}

struct ToggleVsync {
mut:
	input  ecs.Res[input.ButtonInput[input.KeyCode]]
	window ecs.Single[WindowItem]
}

// This system toggles the vsync mode when pressing the button V.
fn (mut s ToggleVsync) run() ! {
	if s.input.get().just_pressed(.key_v) {
		mut w := s.window.get().w
		w.present_mode = if w.present_mode == .auto_vsync { .auto_no_vsync } else { .auto_vsync }
		log.info('PRESENT_MODE: ${w.present_mode}')
	}
}

struct SwitchLevel {
mut:
	input  ecs.Res[input.ButtonInput[input.KeyCode]]
	window ecs.Single[WindowItem]
}

// This system switches the window level when pressing the T button.
fn (mut s SwitchLevel) run() ! {
	if s.input.get().just_pressed(.key_t) {
		mut w := s.window.get().w
		w.window_level = match w.window_level {
			.always_on_bottom { .normal }
			.normal { .always_on_top }
			.always_on_top { .always_on_bottom }
		}
		log.info('WINDOW_LEVEL: ${w.window_level}')
	}
}

struct ToggleWindowControls {
mut:
	input  ecs.Res[input.ButtonInput[input.KeyCode]]
	window ecs.Single[WindowItem]
}

// This system toggles the window controls when pressing 1, 2 or 3.
fn (mut s ToggleWindowControls) run() ! {
	keys := s.input.get()
	mut w := s.window.get().w
	if keys.just_pressed(.digit1) {
		w.enabled_buttons.minimize = !w.enabled_buttons.minimize
	}
	if keys.just_pressed(.digit2) {
		w.enabled_buttons.maximize = !w.enabled_buttons.maximize
	}
	if keys.just_pressed(.digit3) {
		w.enabled_buttons.close = !w.enabled_buttons.close
	}
}

struct ChangeTitle {
mut:
	window ecs.Single[WindowItem]
	time   ecs.Res[vtime.Time[vtime.Empty]]
}

// This system changes the window title to the seconds since startup.
fn (mut s ChangeTitle) run() ! {
	mut w := s.window.get().w
	secs := int(s.time.get().elapsed_secs() + 0.5)
	w.title = 'Seconds since startup: ${secs}'
}

struct CursorItem {
mut:
	options &window.CursorOptions
}

struct ToggleCursor {
mut:
	cursor ecs.Single[CursorItem]
	input  ecs.Res[input.ButtonInput[input.KeyCode]]
}

// This system toggles the cursor's visibility and grab when Space is
// pressed.
fn (mut s ToggleCursor) run() ! {
	if s.input.get().just_pressed(.space) {
		mut c := s.cursor.get().options
		c.visible = !c.visible
		c.grab_mode = match c.grab_mode {
			.@none { .locked }
			.locked, .confined { .@none }
		}
		log.info('CURSOR: visible ${c.visible}, grab ${c.grab_mode}')
	}
}

struct ToggleTheme {
mut:
	window ecs.Single[WindowItem]
	input  ecs.Res[input.ButtonInput[input.KeyCode]]
}

// This system toggles the window theme when F is pressed.
fn (mut s ToggleTheme) run() ! {
	if s.input.get().just_pressed(.key_f) {
		mut w := s.window.get().w
		if t := w.window_theme {
			w.window_theme = if t == .light { window.WindowTheme.dark } else { .light }
			log.info('THEME: ${w.window_theme or { window.WindowTheme.light }}')
		}
	}
}

struct CursorIcons {
	icons []window.CursorIcon
}

struct WindowEntity {
	e ecs.Entity
	w ecs.With[window.Window]
}

struct InitCursorIcons {
mut:
	commands ecs.Commands
	window   ecs.Single[WindowEntity]
}

fn (mut s InitCursorIcons) run() ! {
	icons := [window.CursorIcon(window.SystemCursorIcon.default), window.SystemCursorIcon.pointer,
		window.SystemCursorIcon.wait, window.SystemCursorIcon.text]
	s.commands.entity(s.window.get().e).insert(icons[0])
	s.commands.insert_resource(CursorIcons{icons})
}

struct IconItem {
mut:
	icon &window.CursorIcon
}

struct CycleCursorIcon {
mut:
	cursor ecs.Single[IconItem]
	input  ecs.Res[input.ButtonInput[input.MouseButton]]
	icons  ecs.Res[CursorIcons]
	index  int
}

// This system cycles the cursor icon with the left and right mouse
// buttons.
fn (mut s CycleCursorIcon) run() ! {
	icons := s.icons.get().icons
	buttons := s.input.get()
	if buttons.just_pressed(.left) {
		s.index = (s.index + 1) % icons.len
	} else if buttons.just_pressed(.right) {
		s.index = if s.index == 0 { icons.len - 1 } else { s.index - 1 }
	} else {
		return
	}
	mut c := s.cursor.get().icon
	unsafe {
		*c = icons[s.index]
	}
	log.info('CURSOR_ICON: ${icons[s.index]}')
}

fn script() sdl.ScriptedInput {
	mut steps := sdl.key_press(4, .key_v)
	steps << sdl.key_press(6, .key_t)
	steps << sdl.key_press(8, .space)
	steps << sdl.key_press(10, .key_f)
	steps << sdl.key_press(12, .digit2)
	steps << sdl.at(14, sdl.ScriptMouseButton{ button: .left, down: true })
	steps << sdl.at(15, sdl.ScriptMouseButton{ button: .left })
	return sdl.ScriptedInput{
		steps:      steps
		exit_after: 18
	}
}
