module window

import volery.pkg.ecs

@[heap]
struct SurfaceCleanupTrace {
mut:
	events []u64
}

fn test_surface_cleanup_edges_are_neutral_and_replaceable() {
	trace := &SurfaceCleanupTrace{}
	defer { set_surface_cleanup_hooks(SurfaceCleanupHooks{}) }
	set_surface_cleanup_hooks(SurfaceCleanupHooks{})
	prepare_surface_destruction(ecs.Entity.from_bits(7))
	prepare_backend_shutdown()
	assert trace.events.len == 0
	set_surface_cleanup_hooks(SurfaceCleanupHooks{
		before_destroy:  fn [trace] (entity ecs.Entity) {
			mut observed := unsafe { trace }
			observed.events << entity.to_bits()
		}
		before_shutdown: fn [trace] () {
			mut observed := unsafe { trace }
			observed.events << 0
		}
	})
	prepare_surface_destruction(ecs.Entity.from_bits(7))
	prepare_backend_shutdown()
	assert trace.events == [u64(7), 0]
	set_surface_cleanup_hooks(SurfaceCleanupHooks{})
	prepare_backend_shutdown()
	assert trace.events == [u64(7), 0]
}
