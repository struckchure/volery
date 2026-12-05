// Port of Bevy 0.20's `bevy_dev_tools/src/easy_screenshot.rs`: a key that
// saves a screenshot of the primary window.
//
// Divergences: Volery's screenshots are written as PNG only, so `.jpeg` and
// `.bmp` save a PNG under that extension's name with a warning; screen
// recording (Bevy's `screenrecording` feature, x264) is not ported.
module easy_screenshot

import time
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.input
import volery.pkg.log as vlog
import volery.pkg.render
import volery.pkg.window

const logger = vlog.target('volery.dev_tools.easy_screenshot')

// ScreenshotFormat is the file format (Bevy's enum).
pub enum ScreenshotFormat {
	jpeg
	png
	bmp
}

// extension returns the file extension.
pub fn (f ScreenshotFormat) extension() string {
	return match f {
		.jpeg { 'jpg' }
		.png { 'png' }
		.bmp { 'bmp' }
	}
}

// EasyScreenshotPlugin saves `<window title>-<unix ms>.<ext>` when `trigger`
// is pressed (Bevy's plugin).
pub struct EasyScreenshotPlugin {
pub:
	trigger input.KeyCode    = .print_screen
	format  ScreenshotFormat = .png
}

// build adds the screenshot system.
pub fn (p EasyScreenshotPlugin) build(mut a app.App) {
	if p.format != .png {
		logger.warn('screenshots are saved as PNG; `${p.format}` files will hold PNG data')
	}
	// Bevy's `run_if(input_just_pressed(trigger))`, checked in the system.
	a.add_systems(app.update, ecs.system(TakeScreenshot{
		format:  p.format
		trigger: p.trigger
	}))
}

struct PrimaryRow {
	w &window.Window
	_ ecs.With[window.PrimaryWindow]
}

struct TakeScreenshot {
	format  ScreenshotFormat
	trigger input.KeyCode
mut:
	commands ecs.Commands
	windows  ecs.Query[PrimaryRow]
	keys     ecs.Res[input.ButtonInput[input.KeyCode]]
}

// screenshot_name returns Bevy's file name for a screenshot.
pub fn screenshot_name(title string, unix_ms i64, format ScreenshotFormat) string {
	return '${title}-${unix_ms}.${format.extension()}'
}

fn (mut s TakeScreenshot) run() ! {
	if !s.keys.get().just_pressed(s.trigger) {
		return
	}
	w := s.windows.single() or { return }
	s.commands.spawn(render.Screenshot{
		path: screenshot_name(w.w.title, time.now().unix_milli(), s.format)
	})
}
