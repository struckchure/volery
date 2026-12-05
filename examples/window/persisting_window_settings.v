// persisting_window_settings (Bevy's
// `examples/window/persisting_window_settings.rs`): the window's position,
// size and fullscreen state are kept in a `window` settings group, saved
// half a second after the window moves or resizes and when it closes, and
// applied to the window at start. Scripted runs play two sessions against
// a temporary settings file: the first resizes and moves the window, then
// closes it; the second starts with the saved size and position and logs
// them. `VOLERY_INTERACTIVE=1` runs one real session with the platform's
// preferences file.
import os
import volery
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.log as vlog
import volery.pkg.math
import volery.pkg.sdl
import volery.pkg.settings
import volery.pkg.window

const log = vlog.target('persisting_window_settings')

// WindowSettings is the `window` settings group (Bevy's `WindowSettings`,
// whose `Option<IVec2>` / `Option<UVec2>` fields are flattened here: the
// settings TOML writer skips `Some` of a struct).
struct WindowSettings {
pub mut:
	has_position bool
	x            int
	y            int
	has_size     bool
	width        u32
	height       u32
	fullscreen   bool
}

fn main() {
	if sdl.interactive() {
		session(settings.SettingsPlugin{
			app_name: 'org.volery.examples.persisting_window_settings'
		}, none)
		return
	}
	path := os.join_path(os.temp_dir(), 'volery_persisting_window_settings', 'settings.toml')
	os.rm(path) or {}
	plugin := settings.SettingsPlugin{
		path_override: path
	}
	session(plugin, first_script())
	log.info('saved:\n${os.read_file(path) or { '<no file>' }.trim_space()}')
	session(plugin, sdl.ScriptedInput{ exit_after: 4 })
}

fn session(plugin settings.SettingsPlugin, script ?sdl.ScriptedInput) {
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			exit_condition: .dont_exit
			primary_window: window.Window{
				title: 'Settings Window'
			}
		})
		.add_plugins(input.InputPlugin{})
		.add_plugins(plugin)
	settings.add_group[WindowSettings](mut a, 'window')
	init_window_pos(mut a)
	a.add_plugins(sdl.SdlPlugin{ script: script })
	a.add_systems(app.update, ecs.group([ecs.system(OnWindowClose{}),
		ecs.system(UpdateWindowSettings{}), ecs.system(Scripted{}), ecs.system(LogWindow{})]))
	a.run()
}

// init_window_pos applies the saved settings to the primary window (Bevy's
// `init_window_pos`).
fn init_window_pos(mut a app.App) {
	mut w := a.world_mut()
	s := *w.resource[WindowSettings]()
	wins := w.entities_with[window.Window]()
	if wins.len != 1 {
		log.warn('window not found')
		return
	}
	mut m := w.get_mut[window.Window](wins[0].entity) or { return }
	mut win := m.get_mut()
	if s.has_position {
		win.position = window.WindowPositionAt{math.IVec2{s.x, s.y}}
	}
	if s.has_size {
		win.resolution.set(f32(s.width), f32(s.height))
	}
	win.mode = if s.fullscreen {
		window.WindowMode(window.BorderlessFullscreen{})
	} else {
		window.WindowMode(window.Windowed{})
	}
}

struct WindowItem {
mut:
	w &window.Window
}

// UpdateWindowSettings stores the window's state after moves and resizes
// and saves it half a second later (Bevy's `update_window_settings`).
struct UpdateWindowSettings {
mut:
	moved    ecs.MessageReader[window.WindowMoved]
	resized  ecs.MessageReader[window.WindowResized]
	windows  ecs.Query[WindowItem]
	settings ecs.ResMut[WindowSettings]
	commands ecs.Commands
}

fn (mut s UpdateWindowSettings) run() ! {
	changed := s.moved.read().len > 0 || s.resized.read().len > 0
	if !changed {
		return
	}
	item := s.windows.single_mut() or { return }
	mut next := WindowSettings{
		has_size:   true
		width:      u32(item.w.resolution.width())
		height:     u32(item.w.resolution.height())
		fullscreen: !item.w.mode.is_windowed()
	}
	if item.w.position is window.WindowPositionAt {
		next.has_position = true
		next.x = item.w.position.position.x
		next.y = item.w.position.position.y
	}
	if s.settings.set_if_neq(next) {
		s.commands.queue(fn (mut w ecs.World) ! {
			settings.save_deferred(mut w, 0.5)
		})
	}
}

// OnWindowClose saves and exits when the window is asked to close (Bevy's
// `on_window_close`).
struct OnWindowClose {
mut:
	close    ecs.MessageReader[window.WindowCloseRequested]
	exit     ecs.MessageWriter[app.AppExit]
	commands ecs.Commands
}

fn (mut s OnWindowClose) run() ! {
	if s.close.read().len == 0 {
		return
	}
	s.commands.queue(fn (mut w ecs.World) ! {
		settings.save_sync(mut w, .if_changed)!
	})
	s.exit.write(app.AppExit.success())
}

// Scripted resizes and moves the window in the first scripted session.
struct Scripted {
	frames ecs.Res[app.FrameCount]
mut:
	windows ecs.Query[WindowItem]
}

fn (mut s Scripted) run() ! {
	if sdl.interactive() {
		return
	}
	mut item := s.windows.single_mut() or { return }
	match s.frames.get().count {
		3 { item.w.resolution.set(700, 500) }
		5 { item.w.position = window.WindowPositionAt{math.IVec2{120, 80}} }
		else {}
	}
}

// LogWindow logs the window's size and position on the second frame.
struct LogWindow {
	frames ecs.Res[app.FrameCount]
mut:
	windows ecs.Query[WindowItem]
}

fn (mut s LogWindow) run() ! {
	if s.frames.get().count != 2 {
		return
	}
	item := s.windows.single_mut() or { return }
	log.info('window: ${item.w.resolution.width():.0f}x${item.w.resolution.height():.0f} at ${item.w.position}')
}

fn first_script() sdl.ScriptedInput {
	return sdl.ScriptedInput{
		steps:      [sdl.at(9, sdl.ScriptCloseRequested{})]
		exit_after: 30
	}
}
