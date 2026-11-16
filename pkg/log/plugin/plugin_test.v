module plugin

import volery.pkg.app
import volery.pkg.log as vlog

const t = vlog.target('volery.test')

fn capture_layer(sink &vlog.CaptureSink) LayerFn {
	return fn [sink] (mut _ app.App) ?vlog.LogSink {
		return sink
	}
}

fn quiet_fmt(mut _ app.App) ?vlog.LogSink {
	return &vlog.CaptureSink{}
}

// LogPlugin installs the logger with its level and filter; the custom
// layer sees what passes.
fn test_log_plugin_installs_logger() {
	vlog.reset()
	sink := &vlog.CaptureSink{}
	mut a := app.App.new()
	a.add_plugins(LogPlugin{
		level:        .warn
		filter:       'volery.test=debug'
		custom_layer: capture_layer(sink)
		fmt_layer:    quiet_fmt
		read_env:     false
	})
	assert vlog.is_installed()
	t.debug('kept')
	t.trace('dropped')
	vlog.target('other').info('dropped')
	vlog.target('other').warn('kept too')
	assert sink.messages() == ['kept', 'kept too']
	vlog.reset()
}

// A second LogPlugin (in another app) logs Bevy's error and keeps the
// first logger.
fn test_second_log_plugin_logs_an_error() {
	vlog.reset()
	sink := &vlog.CaptureSink{}
	mut a := app.App.new()
	a.add_plugins(LogPlugin{
		custom_layer: capture_layer(sink)
		fmt_layer:    quiet_fmt
		read_env:     false
	})
	mut b := app.App.new()
	b.add_plugins(LogPlugin{
		read_env: false
	})
	assert sink.messages() == [
		'Could not set global logger as it is already set. Consider disabling LogPlugin.',
	]
	vlog.reset()
}
