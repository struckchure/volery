// immutable_components (Bevy's `examples/ecs/immutable_components.rs`,
// adapted): an immutable `Name`-like key kept in an index by hooks; it can only
// change by replacement, so the index never goes stale.
import volery.pkg.app
import volery.pkg.ecs

@[volery.ecs.Immutable]
struct Key {
	name string
}

struct Index {
mut:
	by_name map[string]ecs.Entity
}

fn (k &Key) on_insert(mut w ecs.DeferredWorld, ctx ecs.HookContext) {
	mut idx := w.resource_mut[Index]()
	idx.get_mut().by_name[k.name] = ctx.entity
}

fn (k &Key) on_discard(mut w ecs.DeferredWorld, ctx ecs.HookContext) {
	mut idx := w.resource_mut[Index]()
	idx.get_mut().by_name.delete(k.name)
}

fn main() {
	mut a := app.App.new()
	a.init_resource[Index]()
	mut w := a.world_mut()
	e := w.spawn(Key{'foo'})
	w.spawn(Key{'bar'})
	println('index: ${w.resource[Index]().by_name.keys()}')
	println('get_mut on an immutable component: ${w.get_mut[Key](e) != none}')
	w.insert(e, Key{'baz'})!
	mut keys := w.resource[Index]().by_name.keys()
	keys.sort()
	println('index after replacing: ${keys}')
}
