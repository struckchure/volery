// component_hooks (Bevy's `examples/ecs/component_hooks.rs`, adapted):
// `MyComponent` keeps an index of entities by key through its hooks.
import volery.pkg.app
import volery.pkg.ecs

struct MyComponent {
	key int
}

struct MyComponentIndex {
mut:
	index map[int]ecs.Entity
}

fn (c &MyComponent) on_add(mut w ecs.DeferredWorld, ctx ecs.HookContext) {
	println('Component: ${c.key} added to: ${ctx.entity}')
}

fn (c &MyComponent) on_insert(mut w ecs.DeferredWorld, ctx ecs.HookContext) {
	mut idx := w.resource_mut[MyComponentIndex]()
	idx.get_mut().index[c.key] = ctx.entity
}

fn (c &MyComponent) on_remove(mut w ecs.DeferredWorld, ctx ecs.HookContext) {
	println('Component: ${c.key} removed from: ${ctx.entity}')
	mut idx := w.resource_mut[MyComponentIndex]()
	idx.get_mut().index.delete(c.key)
}

fn main() {
	mut a := app.App.new()
	a.init_resource[MyComponentIndex]()
	mut w := a.world_mut()
	e1 := w.spawn(MyComponent{1})
	w.spawn(MyComponent{2})
	println('index has ${w.resource[MyComponentIndex]().index.len} entries')
	w.despawn(e1)
	println('index has ${w.resource[MyComponentIndex]().index.len} entries')
}
