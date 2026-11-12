// Module volery is the root of the engine, the counterpart of Bevy's `bevy`
// and `bevy_internal` crates. It will hold the plugin groups
// (DefaultPlugins, MinimalPlugins). V has no re-exports, so engine types are
// imported from their own modules (`volery.pkg.ecs`, `volery.pkg.app`, …).
module volery

// version is the engine version.
pub const version = '0.0.0'
