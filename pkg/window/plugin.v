module window

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.log as vlog

const log = vlog.target('volery.window')

// ExitCondition is when the app exits as windows close (Bevy's
// `ExitCondition`).
pub enum ExitCondition {
	on_primary_closed
	on_all_closed
	dont_exit
}

// WindowPlugin adds the window messages, spawns the primary window and
// adds the exit and close systems in `Last` (Bevy's `WindowPlugin`).
pub struct WindowPlugin {
pub:
	// The primary window to spawn; none for no window.
	primary_window ?Window = Window{}
	// The primary window's cursor; none for the default.
	primary_cursor_options ?CursorOptions
	exit_condition         ExitCondition = .on_all_closed
	// Mark a window closing on `WindowCloseRequested` and despawn it a
	// frame later.
	close_when_requested bool = true
}

// ExitSystems is the set of the exit systems (Bevy's `ExitSystems`).
pub struct ExitSystems {}

// build adds the messages, the primary window and the systems.
pub fn (p WindowPlugin) build(mut a app.App) {
	_ = ecs.system(ExitOnAllClosed{})
	_ = ecs.system(ExitOnPrimaryClosed{})
	_ = ecs.system(CloseWhenRequested{})
	// One statement per call: the pinned compiler's serial type check costs
	// 2^n for a chain of n generic calls (a 20-link chain here ran a large
	// build out of memory).
	a.add_message[WindowEvent]()
	a.add_message[WindowResized]()
	a.add_message[WindowCreated]()
	a.add_message[WindowClosing]()
	a.add_message[WindowClosed]()
	a.add_message[WindowCloseRequested]()
	a.add_message[WindowDestroyed]()
	a.add_message[RequestRedraw]()
	a.add_message[CursorMoved]()
	a.add_message[CursorEntered]()
	a.add_message[CursorLeft]()
	a.add_message[Ime]()
	a.add_message[WindowFocused]()
	a.add_message[WindowOccluded]()
	a.add_message[WindowScaleFactorChanged]()
	a.add_message[WindowBackendScaleFactorChanged]()
	a.add_message[FileDragAndDrop]()
	a.add_message[WindowMoved]()
	a.add_message[WindowThemeChanged]()
	a.add_message[AppLifecycle]()
	if win := p.primary_window {
		mut w := a.world_mut()
		e := w.spawn(win)
		w.insert(e, PrimaryWindow{}) or { panic(err) }
		if c := p.primary_cursor_options {
			w.insert(e, c) or { panic(err) }
		}
	}
	exit_set := ecs.system_set[ExitSystems]()
	match p.exit_condition {
		.on_primary_closed {
			a.add_systems(app.last, ecs.system(ExitOnPrimaryClosed{}).in_set(exit_set))
		}
		.on_all_closed {
			a.add_systems(app.last, ecs.system(ExitOnAllClosed{}).in_set(exit_set))
		}
		.dont_exit {}
	}
	if p.close_when_requested {
		a.add_systems(app.last, ecs.system(CloseWhenRequested{}).before(exit_set))
	}
}

struct WindowItem {
	w &Window
}

struct PrimaryWindowItem {
	w &Window
	p &PrimaryWindow
}

// ExitOnAllClosed writes `AppExit` when no window is left (Bevy's
// `exit_on_all_closed`).
pub struct ExitOnAllClosed {
mut:
	exit    ecs.MessageWriter[app.AppExit]
	windows ecs.Query[WindowItem]
}

// run checks for windows.
pub fn (mut s ExitOnAllClosed) run() ! {
	if s.windows.is_empty() {
		log.info('No windows are open, exiting')
		s.exit.write(app.AppExit.success())
	}
}

// ExitOnPrimaryClosed writes `AppExit` when the primary window is gone
// (Bevy's `exit_on_primary_closed`).
pub struct ExitOnPrimaryClosed {
mut:
	exit    ecs.MessageWriter[app.AppExit]
	windows ecs.Query[PrimaryWindowItem]
}

// run checks for the primary window.
pub fn (mut s ExitOnPrimaryClosed) run() ! {
	if s.windows.is_empty() {
		log.info('Primary window was closed, exiting')
		s.exit.write(app.AppExit.success())
	}
}

struct ClosingItem {
	e ecs.Entity
	c &ClosingWindow
}

// CloseWhenRequested despawns the windows marked closing last frame and
// marks the windows whose close was requested (Bevy's
// `close_when_requested`).
pub struct CloseWhenRequested {
mut:
	commands  ecs.Commands
	requested ecs.MessageReader[WindowCloseRequested]
	closing   ecs.Query[ClosingItem]
}

// run despawns and marks.
pub fn (mut s CloseWhenRequested) run() ! {
	for item in s.closing.iter() {
		s.commands.entity(item.e).despawn()
	}
	for m in s.requested.read() {
		s.commands.entity(m.window).try_insert(ClosingWindow{})
	}
}
