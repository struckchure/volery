// Module volery is the root of the engine, the counterpart of Bevy's `bevy`
// crate: the version and the plugin groups (`DefaultPlugins`,
// `MinimalPlugins`), implemented in `volery.internal` (Bevy's
// `bevy_internal`; see there for why). V has no re-exports, so engine types
// are imported from their own modules (`volery.ecs`, `volery.app`, …).
module volery

import volery.pkg.app
import volery.pkg.internal

// version is the engine version.
pub const version = '0.0.0'

// MinimalPlugins is the smallest useful App (Bevy's `MinimalPlugins`):
// frame count, time and the schedule runner.
pub struct MinimalPlugins {}

// build returns the group's plugins.
pub fn (g MinimalPlugins) build() app.PluginGroupBuilder {
	return internal.minimal_plugins()
}

// minimal_plugins returns `MinimalPlugins` as a builder, for `set`,
// `disable` and the other builder methods (Bevy's `MinimalPlugins.set(…)`).
pub fn minimal_plugins() app.PluginGroupBuilder {
	return internal.minimal_plugins()
}

// DefaultPlugins is Bevy's `DefaultPlugins`, with the plugins Volery has so
// far (the headless subset, listed in `volery.pkg.internal`).
pub struct DefaultPlugins {}

// build returns the group's plugins.
pub fn (g DefaultPlugins) build() app.PluginGroupBuilder {
	return internal.default_plugins()
}

// default_plugins returns `DefaultPlugins` as a builder, for `set`,
// `disable` and the other builder methods.
pub fn default_plugins() app.PluginGroupBuilder {
	return internal.default_plugins()
}
