@[has_globals]
module app

import os
import sync.stdatomic
import volery.pkg.ecs

// FrameCount counts the updates since the app started, wrapping at
// `max_u32` (Bevy's `FrameCount`). It lives in `app` until Phase 3 adds
// `volery.diagnostic`.
pub struct FrameCount {
pub mut:
	count u32
}

// FrameCountPlugin adds `FrameCount` and counts frames in `Last` (Bevy's
// `FrameCountPlugin`).
pub struct FrameCountPlugin {}

// build adds the resource and the counting system.
pub fn (p FrameCountPlugin) build(mut a App) {
	a.init_resource[FrameCount]()
	a.add_systems(last, ecs.system(UpdateFrameCount{}))
}

// UpdateFrameCount adds one to `FrameCount`, wrapping (Bevy's
// `update_frame_count`).
pub struct UpdateFrameCount {
mut:
	frame_count ecs.ResMut[FrameCount]
}

// run counts the frame.
pub fn (mut s UpdateFrameCount) run() ! {
	mut fc := s.frame_count.get_mut()
	fc.count++ // u32 arithmetic wraps
}

// PanicHandlerPlugin is Bevy's `PanicHandlerPlugin`, which installs a panic
// hook on wasm and with the `error_panic_hook` feature. On native targets
// without that feature Bevy keeps the default hook, and so does V.
pub struct PanicHandlerPlugin {}

// build does nothing.
pub fn (p PanicHandlerPlugin) build(mut _ App) {}

__global volery_app_ctrl_c_count = u64(0)

// ctrl_c_exit_code is the exit code after Ctrl-C (Bevy's `EXIT_CODE`, 128 +
// SIGINT).
pub const ctrl_c_exit_code = u8(130)

// TerminalCtrlCHandlerPlugin makes the first Ctrl-C (SIGINT) write
// `AppExit.from_code(130)` in the next `Update`, so the app exits
// gracefully; a second Ctrl-C exits the process at once (Bevy's
// `TerminalCtrlCHandlerPlugin`).
pub struct TerminalCtrlCHandlerPlugin {}

// build installs the signal handler and adds the system that writes the
// exit.
pub fn (p TerminalCtrlCHandlerPlugin) build(mut a App) {
	$if !freestanding {
		// No signals without an OS (Bevy adds the plugin only with `std`).
		os.signal_opt(.int, fn (_ os.Signal) {
			TerminalCtrlCHandlerPlugin.gracefully_exit()
		}) or { logger.warn('Failed to set `Ctrl+C` handler: ${err}') }
	}
	a.add_systems(update, ecs.system(ExitOnCtrlC{}))
}

// TerminalCtrlCHandlerPlugin.gracefully_exit asks the app to exit at the
// next `Update`; called a second time, it exits the process with code 130.
// A custom Ctrl-C handler can call it.
pub fn TerminalCtrlCHandlerPlugin.gracefully_exit() {
	if stdatomic.add_u64(&volery_app_ctrl_c_count, 1) > 1 {
		logger.error('Received more than one ctrl+c. Skipping graceful shutdown.')
		exit(int(ctrl_c_exit_code))
	}
}

// ExitOnCtrlC writes `AppExit.from_code(130)` once Ctrl-C was pressed
// (Bevy's `exit_on_flag`).
pub struct ExitOnCtrlC {
mut:
	exits ecs.MessageWriter[AppExit]
}

// run writes the exit when the flag is set.
pub fn (mut s ExitOnCtrlC) run() ! {
	if stdatomic.load_u64(&volery_app_ctrl_c_count) > 0 {
		s.exits.write(AppExit.from_code(ctrl_c_exit_code))
	}
}
