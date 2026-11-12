// Module volery is the root of the engine, the counterpart of Bevy's `bevy`
// and `bevy_internal` crates: the version and the plugin groups
// (`DefaultPlugins`, `MinimalPlugins`). V has no re-exports, so engine types
// are imported from their own modules (`volery.ecs`, `volery.app`, …).
module volery

import volery.app
import volery.log.plugin as log_plugin
import volery.time

// version is the engine version.
pub const version = '0.0.0'

// MinimalPlugins is the smallest useful App (Bevy's `MinimalPlugins`):
// frame count, time and the schedule runner, which by default loops with
// no wait. Bevy's `TaskPoolPlugin` arrives with the multi-threaded executor
// in Phase 3.
pub struct MinimalPlugins {}

// build returns the group's plugins.
pub fn (g MinimalPlugins) build() app.PluginGroupBuilder {
	return app.PluginGroupBuilder.start[MinimalPlugins]()
		.add(app.FrameCountPlugin{})
		.add(time.TimePlugin{})
		.add(app.ScheduleRunnerPlugin{})
}

// minimal_plugins returns `MinimalPlugins` as a builder, for `set`,
// `disable` and the other builder methods (Bevy's `MinimalPlugins.set(…)`).
pub fn minimal_plugins() app.PluginGroupBuilder {
	return MinimalPlugins{}.build()
}

// DefaultPlugins is Bevy's `DefaultPlugins`, in its order, with the plugins
// Volery has so far (the headless subset): panic handler, log, frame count,
// time, the schedule runner and the Ctrl-C handler. Windowing, input,
// rendering and the rest join in later phases.
pub struct DefaultPlugins {}

// build returns the group's plugins.
pub fn (g DefaultPlugins) build() app.PluginGroupBuilder {
	return app.PluginGroupBuilder.start[DefaultPlugins]()
		.add(app.PanicHandlerPlugin{})
		.add(log_plugin.LogPlugin{})
		.add(app.FrameCountPlugin{})
		.add(time.TimePlugin{})
		.add(app.ScheduleRunnerPlugin{})
		.add(app.TerminalCtrlCHandlerPlugin{})
}

// default_plugins returns `DefaultPlugins` as a builder, for `set`,
// `disable` and the other builder methods.
pub fn default_plugins() app.PluginGroupBuilder {
	return DefaultPlugins{}.build()
}
