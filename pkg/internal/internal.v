// Module internal is Bevy's `bevy_internal`: the plugin groups
// (`DefaultPlugins`, `MinimalPlugins`), which the root module `volery`
// wraps.
//
// They cannot live in the root module's `volery.v`: V gives a dotted
// import such as `volery.time` the identity of its last part (`time`) when
// a plain import of that name, made beside the importing file, would find
// the same directory. From the repository root, `time/` is beside
// `volery.v`, so `volery.time` would share the identity of vlib's `time`
// and the program would fail to compile. (Since 2026-11-15 the modules are
// in `pkg/`, so nothing is beside `volery.v` any more; folding this back into
// the root module is untested.)
module internal

import volery.pkg.app
import volery.pkg.diagnostic
import volery.pkg.log.plugin as log_plugin
import volery.pkg.state
import volery.pkg.transform
import volery.pkg.time

// MinimalPlugins is the smallest useful App (Bevy's `MinimalPlugins`):
// task pools, frame count, time and the schedule runner, which by default loops with
// no wait.
pub struct MinimalPlugins {}

// build returns the group's plugins.
pub fn (g MinimalPlugins) build() app.PluginGroupBuilder {
	return app.PluginGroupBuilder.start[MinimalPlugins]()
		.add(app.TaskPoolPlugin{})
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
// Volery has so far (the headless subset): panic handler, log, task pools,
// frame count, time, transforms, diagnostics, the schedule runner, states
// and the Ctrl-C handler. Windowing, input, rendering and the rest join in
// later phases.
pub struct DefaultPlugins {}

// build returns the group's plugins.
pub fn (g DefaultPlugins) build() app.PluginGroupBuilder {
	return app.PluginGroupBuilder.start[DefaultPlugins]()
		.add(app.PanicHandlerPlugin{})
		.add(log_plugin.LogPlugin{})
		.add(app.TaskPoolPlugin{})
		.add(app.FrameCountPlugin{})
		.add(time.TimePlugin{})
		.add(transform.TransformPlugin{})
		.add(diagnostic.DiagnosticsPlugin{})
		.add(app.ScheduleRunnerPlugin{})
		.add(state.StatesPlugin{})
		.add(app.TerminalCtrlCHandlerPlugin{})
}

// default_plugins returns `DefaultPlugins` as a builder, for `set`,
// `disable` and the other builder methods.
pub fn default_plugins() app.PluginGroupBuilder {
	return DefaultPlugins{}.build()
}
