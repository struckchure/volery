// monitor_info (Bevy's `examples/window/monitor_info.rs`): no primary
// window; for each monitor that appears, a window on that monitor shows its
// name, size, refresh rate, position and scale factor. A monitor that goes
// away closes its windows; Escape closes the focused window. Interactive
// runs (`VOLERY_INTERACTIVE=1`) open the windows in exclusive fullscreen,
// as Bevy does. Bounded runs open them centred on their monitor instead (so
// a test run does not take over the screens), capture each one at frame 10
// and exit.
import os
import volery
import volery.pkg.app
import volery.pkg.asset
import volery.pkg.camera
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

const log = vlog.target('monitor_info')

fn main() {
	os.mkdir_all('build') or { panic(err) }
	mut a := app.App.new()
	a.add_plugins(volery.DefaultPlugins{})
		.add_plugins(window.WindowPlugin{
			primary_window: none
			exit_condition: .dont_exit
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
		.add_plugins(sdl.SdlPlugin{})
	a.add_systems(app.update, ecs.group([ecs.system(Update{}), ecs.system(CloseOnEsc{}),
		ecs.system(Capture{})]))
	if a.run().is_error() {
		eprintln('monitor_info exited with an application error')
		exit(1)
	}
	if sdl.interactive() {
		return
	}
	shots := os.glob('build/monitor_info_*.png') or { []string{} }
	if shots.len == 0 {
		eprintln('monitor_info: no window captured')
		exit(1)
	}
	println('MONITOR_INFO_PASS: ${shots.len} monitor window(s)')
}

struct AddedMonitor {
	entity  ecs.Entity
	monitor &window.Monitor
	added   ecs.Added[window.Monitor]
}

struct WindowOnMonitor {
	entity ecs.Entity
	on     &window.OnMonitor
}

// Update opens a window per new monitor and closes the windows of removed
// monitors (Bevy's `update`).
struct Update {
	added   ecs.Query[AddedMonitor]
	windows ecs.Query[WindowOnMonitor]
mut:
	commands ecs.Commands
	removed  ecs.RemovedComponents[window.Monitor]
}

fn (mut s Update) run() ! {
	for item in s.added.iter() {
		m := item.monitor
		name := m.name or { '<no name>' }
		size := '${m.physical_height}x${m.physical_width}px'
		hz := if mhz := m.refresh_rate_millihertz { '${f32(mhz) / 1000}Hz' } else { '<unknown>' }
		position := 'x=${m.physical_position.x} y=${m.physical_position.y}'
		scale := '${m.scale_factor:.2f}'
		on := window.MonitorEntity{item.entity}
		mode := if sdl.interactive() {
			window.WindowMode(window.Fullscreen{
				monitor:    on
				video_mode: window.VideoModeCurrent{}
			})
		} else {
			window.WindowMode(window.Windowed{})
		}
		win := s.commands.spawn(window.Window{
			title:      name
			mode:       mode
			position:   window.WindowPositionCentered{on}
			resolution: window.WindowResolution.new(640, 360)
		}).id()
		cam := s.commands.spawn(camera.Camera2d{})
			.insert(camera.render_target_window(win))
			.id()
		info := 'Monitor: ${name}\nSize: ${size}\nRefresh rate: ${hz}\nPosition: ${position}\nScale: ${scale}\n\n'
		log.info(info.replace('\n', ' ').trim_space())
		s.commands.spawn(ui.Text{info})
			.insert(ui.Node{
				position_type: .relative
				height:        ui.percent(100)
				width:         ui.percent(100)
			})
			.insert(ui.UiTargetCamera{cam})
	}
	for monitor in s.removed.read() {
		for w in s.windows.iter() {
			if w.on.monitor == monitor {
				s.commands.entity(w.entity).despawn()
			}
		}
	}
}

struct FocusItem {
	entity ecs.Entity
	win    &window.Window
}

// CloseOnEsc closes the focused window on Escape (Bevy's `close_on_esc`).
struct CloseOnEsc {
	keys    ecs.Res[input.ButtonInput[input.KeyCode]]
	windows ecs.Query[FocusItem]
mut:
	commands ecs.Commands
}

fn (mut s CloseOnEsc) run() ! {
	if !s.keys.get().just_pressed(.escape) {
		return
	}
	for w in s.windows.iter() {
		if w.win.focused {
			s.commands.entity(w.entity).despawn()
		}
	}
}

struct WindowItem {
	entity ecs.Entity
	win    &window.Window
}

// Capture saves each monitor window once and exits (bounded runs only).
struct Capture {
	frames  ecs.Res[app.FrameCount]
	windows ecs.Query[WindowItem]
mut:
	commands ecs.Commands
	exit     ecs.MessageWriter[app.AppExit]
}

fn (mut s Capture) run() ! {
	if sdl.interactive() {
		return
	}
	n := s.frames.get().count
	if n == 10 {
		mut i := 0
		for w in s.windows.iter() {
			s.commands.spawn(render.Screenshot{
				path:   'build/monitor_info_${i}.png'
				window: w.entity
			})
			i++
		}
	}
	if n >= 16 {
		s.exit.write(app.AppExit.success())
	}
}
