module ecs

// Test support shared by the `_test.v` files, which V compiles one by one.

// values collects every `K` in the world, archetype by archetype: Bevy's
// tests write `world.query::<&T>().iter(&world).map(..)`, and a query struct
// cannot be generic in V (`$if f.typ is QueryTerm` cannot be evaluated for a
// field of type `&K`).
fn values[K](w &World) []K {
	id := w.component_id[K]() or { return []K{} }
	mut out := []K{}
	for arch in w.archetypes.all() {
		if !arch.contains(id) {
			continue
		}
		for ae in arch.entities() {
			out << *(w.get[K](ae.entity) or { panic('missing') })
		}
	}
	return out
}
