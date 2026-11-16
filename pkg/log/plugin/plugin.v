// Module plugin holds `LogPlugin`, which installs `volery.log`'s logger
// from an App (Bevy's `bevy_log::LogPlugin`). It is a submodule because
// `volery.log` cannot import `volery.app`: `app` imports `ecs`, which logs
// through `volery.log`.
module plugin

import volery.pkg.app
import volery.pkg.log as vlog

const log = vlog.target('volery.log')

// LayerFn builds an extra sink, or replaces the stderr sink, when the
// plugin is added (Bevy's `custom_layer` and `fmt_layer` functions); none
// adds nothing.
pub type LayerFn = fn (mut a app.App) ?vlog.LogSink

// LogPlugin installs the process-global logger (Bevy's `LogPlugin`). Its
// zero value is Bevy's default: level `info`, Bevy's default filter (empty
// in Volery), records on stderr, and `RUST_LOG` / `VOLERY_LOG` read from
// the environment. Adding it when a logger is already installed logs an
// error and changes nothing, as in Bevy.
pub struct LogPlugin {
pub:
	// level is the default level, written before `filter`.
	level vlog.Level = .info
	// filter holds directives such as `volery.render=warn`.
	filter string = vlog.default_filter
	// custom_layer adds a sink beside the stderr one.
	custom_layer LayerFn = unsafe { nil }
	// fmt_layer replaces the stderr sink when it returns one.
	fmt_layer LayerFn = unsafe { nil }
	// read_env appends `RUST_LOG` and then `VOLERY_LOG` to the filter
	// (always on in Bevy; tests turn it off).
	read_env bool = true
}

// build installs the logger.
pub fn (p LogPlugin) build(mut a app.App) {
	mut sinks := []vlog.LogSink{}
	mut fmt_sink := ?vlog.LogSink(none)
	if p.fmt_layer != unsafe { nil } {
		fmt_sink = p.fmt_layer(mut a)
	}
	if s := fmt_sink {
		sinks << s
	} else {
		sinks << vlog.LogSink(vlog.stderr_sink())
	}
	if p.custom_layer != unsafe { nil } {
		if s := p.custom_layer(mut a) {
			sinks << s
		}
	}
	vlog.install(level: p.level, filter: p.filter, sinks: sinks, read_env: p.read_env) or {
		log.error('Could not set global logger as it is already set. Consider disabling LogPlugin.')
	}
}
