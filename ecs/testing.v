module ecs

// Test support shared by the `_test.v` files, which V compiles one by one.

// values collects every `T` in the world, archetype by archetype (a
// stand-in for `world.query::<&T>()` until queries land in T5a).
fn values[T](w &World) []T {
	id := w.component_id[T]() or { return []T{} }
	mut out := []T{}
	for arch in w.archetypes.all() {
		if !arch.contains(id) {
			continue
		}
		for ae in arch.entities() {
			out << *(w.get[T](ae.entity) or { panic('missing') })
		}
	}
	return out
}
