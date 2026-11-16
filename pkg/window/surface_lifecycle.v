@[has_globals]
module window

import volery.pkg.ecs

// SurfaceCleanupHooks connect surface consumers to a backend without either
// backend importing the renderer. One current render owner installs callbacks;
// an input-only backend can invoke the same edges with no consumer installed.
pub struct SurfaceCleanupHooks {
pub:
	before_destroy  ?fn (entity ecs.Entity)
	before_shutdown ?fn ()
}

__global surface_cleanup_hooks = SurfaceCleanupHooks{}

// set_surface_cleanup_hooks replaces the current surface consumer's callbacks.
// Empty hooks detach the consumer without changing native surface ownership.
pub fn set_surface_cleanup_hooks(hooks SurfaceCleanupHooks) {
	surface_cleanup_hooks = hooks
}

// prepare_surface_destruction runs before the native surface/GL context dies.
pub fn prepare_surface_destruction(entity ecs.Entity) {
	if callback := surface_cleanup_hooks.before_destroy {
		callback(entity)
	}
}

// prepare_backend_shutdown runs before destroying native windows or quitting
// the window backend. It is distinct from App plugin cleanup (startup).
pub fn prepare_backend_shutdown() {
	if callback := surface_cleanup_hooks.before_shutdown {
		callback()
	}
}
