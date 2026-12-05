// log_layers (Bevy's `examples/app/log_layers.rs`): `LogPlugin`'s
// `custom_layer` adds a sink beside the usual output, and `fmt_layer`
// replaces the usual output. Bevy's layers are tracing `Layer`s; Volery's
// are `LogSink`s, which see the level, target, message, span path and time.
import volery
import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.log as vlog
import volery.pkg.log.plugin as log_plugin

const log = vlog.target('log_layers')

// CustomLayer prints every record it receives.
struct CustomLayer {}

fn (mut l CustomLayer) write(rec &vlog.LogRecord) {
	println('Got event!')
	println('  level=${rec.level}')
	println('  target=${rec.target}')
	println('  message=${rec.message}')
}

fn custom_layer(mut _ app.App) ?vlog.LogSink {
	return &CustomLayer{}
}

// NoTimeLayer writes tracing's layout without the timestamp (Bevy's
// `fmt::Layer::default().without_time()`), on stderr.
struct NoTimeLayer {}

fn (mut l NoTimeLayer) write(rec &vlog.LogRecord) {
	line := vlog.format_record(rec, false)
	// format_record starts with the timestamp and a space.
	eprintln(line.all_after(' '))
}

fn fmt_layer(mut _ app.App) ?vlog.LogSink {
	return &NoTimeLayer{}
}

struct LogSystem {
mut:
	exits ecs.MessageWriter[app.AppExit]
}

fn (mut s LogSystem) run() ! {
	log.error('something failed')
	log.warn("something bad happened that isn't a failure, but thats worth calling out")
	log.info('helpful information that is worth printing by default')
	secret_message := 'Bevy'
	log.info('Here\'s a log that uses the debug sigil secret_message="${secret_message}"')
	log.debug('helpful for debugging')
	log.trace('very noisy')
	// Not in Bevy: one frame is enough.
	s.exits.write(app.AppExit.success())
}

fn main() {
	mut a := app.App.new()
	a.add_plugins(volery.default_plugins().set(log_plugin.LogPlugin{
		custom_layer: custom_layer
		fmt_layer:    fmt_layer
	}))
		.add_systems(app.update, ecs.system(LogSystem{}))
		.run()
}
