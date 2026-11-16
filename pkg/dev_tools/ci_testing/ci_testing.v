// Module ci_testing is Bevy's `bevy_dev_tools::ci_testing`: a RON config
// (`CI_TESTING_CONFIG`, default `ci_testing_config.ron`) in Bevy's format
// fixes the frame time and schedules events by frame: screenshots, exit,
// custom messages. Screenshots spawn `render.Screenshot` entities, which
// the render world saves as PNG.
module ci_testing

import os
import time as stdtime
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.log as vlog
import volery.pkg.reflect
import volery.pkg.render
import volery.pkg.time as vtime

const log = vlog.target('volery.dev_tools')

// CiTestingEventKind is Bevy's `CiTestingEvent` variant.
pub enum CiTestingEventKind {
	screenshot
	screenshot_and_exit
	named_screenshot
	app_exit
	start_screen_recording
	stop_screen_recording
	move_camera
	custom
}

// CiTestingEvent is an event and its frame (Bevy's
// `CiTestingEventOnFrame`); `text` holds `NamedScreenshot`'s name or
// `Custom`'s string.
pub struct CiTestingEvent {
pub:
	frame u32
	kind  CiTestingEventKind
	text  string
}

// CiTestingConfig is Bevy's `CiTestingConfig` resource.
pub struct CiTestingConfig {
pub mut:
	fixed_frame_time ?f32
	events           []CiTestingEvent
}

// parse_config reads a config in Bevy's RON format.
pub fn parse_config(src string) !CiTestingConfig {
	v := reflect.parse_ron(src)!
	mut c := CiTestingConfig{}
	if setup := v.field('setup') {
		if ft := setup.field('fixed_frame_time') {
			// `Some(0.03)` is a one-item tuple named `Some`; `None` an ident.
			if ft.kind == .tuple && ft.name == 'Some' && ft.items.len == 1 {
				c.fixed_frame_time = f32(ft.items[0].as_f64()!)
			}
		}
	}
	if evs := v.field('events') {
		for item in evs.items {
			if item.items.len != 2 {
				return error('ci_testing: an event is `(frame, Event)`')
			}
			frame := u32(item.items[0].as_i64()!)
			e := item.items[1]
			name := if e.kind == .ident { e.text } else { e.name }
			mut text := ''
			if e.kind == .tuple && e.items.len == 1 {
				text = e.items[0].text
			}
			kind := match name {
				'Screenshot' { CiTestingEventKind.screenshot }
				'ScreenshotAndExit' { .screenshot_and_exit }
				'NamedScreenshot' { .named_screenshot }
				'AppExit' { .app_exit }
				'StartScreenRecording' { .start_screen_recording }
				'StopScreenRecording' { .stop_screen_recording }
				'MoveCamera' { .move_camera }
				'Custom' { .custom }
				else { return error('ci_testing: unknown event `${name}`') }
			}
			c.events << CiTestingEvent{
				frame: frame
				kind:  kind
				text:  text
			}
		}
	}
	return c
}

// CiTestingCustomEvent is a `Custom` event forwarded as a message.
pub struct CiTestingCustomEvent {
pub:
	text string
}

// CiTestingPlugin reads the config and adds the event system (Bevy's
// `CiTestingPlugin`). Add it after the time plugin.
pub struct CiTestingPlugin {
pub:
	// config overrides the file, for tests.
	config ?CiTestingConfig
}

// build loads the config, fixes the frame time and adds the system.
pub fn (p CiTestingPlugin) build(mut a app.App) {
	mut config := CiTestingConfig{}
	if c := p.config {
		config = c
	} else {
		path := os.getenv_opt('CI_TESTING_CONFIG') or { 'ci_testing_config.ron' }
		if text := os.read_file(path) {
			config = parse_config(text) or {
				panic('error deserializing CI testing configuration file: ${err}')
			}
		}
	}
	if ft := config.fixed_frame_time {
		a.insert_resource(vtime.TimeUpdateStrategy(vtime.ManualDuration{
			duration: i64(f64(ft) * f64(stdtime.second))
		}))
	}
	a.add_message[CiTestingCustomEvent]()
	a.insert_resource(config)
	a.add_systems(app.update, ecs.system(SendEvents{}))
}

// SendEvents runs the events of the current frame (Bevy's `send_events`).
struct SendEvents {
mut:
	config   ecs.ResMut[CiTestingConfig]
	exit     ecs.MessageWriter[app.AppExit]
	custom   ecs.MessageWriter[CiTestingCustomEvent]
	commands ecs.Commands
	frame    u32
	// exit_at is the frame to exit on after `ScreenshotAndExit`: the
	// screenshot is taken by this frame's render, so the app exits on the
	// next one.
	exit_at ?u32
}

fn (mut s SendEvents) run() ! {
	mut cfg := s.config.get_mut()
	frame := s.frame
	s.frame++
	if at := s.exit_at {
		if frame >= at {
			s.exit.write(app.AppExit.success())
			log.info('Exiting. Test successful!')
			s.exit_at = none
		}
	}
	mut remaining := []CiTestingEvent{cap: cfg.events.len}
	mut to_run := []CiTestingEvent{}
	for e in cfg.events {
		if e.frame == frame {
			to_run << e
		} else {
			remaining << e
		}
	}
	if to_run.len == 0 {
		return
	}
	cfg.events = remaining
	for e in to_run {
		match e.kind {
			.app_exit {
				s.exit.write(app.AppExit.success())
				log.info('Exiting after ${frame} frames. Test successful!')
			}
			.screenshot_and_exit {
				s.commands.spawn(render.Screenshot{
					path: './screenshot-${frame}.png'
				})
				s.exit_at = frame + 1
				log.info('Took a screenshot at frame ${frame}.')
			}
			.screenshot {
				s.commands.spawn(render.Screenshot{
					path: './screenshot-${frame}.png'
				})
				log.info('Took a screenshot at frame ${frame}.')
			}
			.named_screenshot {
				s.commands.spawn(render.Screenshot{
					path: './screenshot-${e.text}.png'
				})
				log.info('Took a screenshot at frame ${frame} for ${e.text}.')
			}
			.start_screen_recording, .stop_screen_recording, .move_camera {
				// Screen recording is a Bevy feature flag; camera movement
				// comes with the camera controllers (Phase 7).
				log.warn('ci_testing: ${e.kind} is not supported yet')
			}
			.custom {
				s.custom.write(CiTestingCustomEvent{e.text})
			}
		}
	}
}
