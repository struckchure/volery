module ecs

// Hooks, required components, immutable components and removal detection
// (adapted from Bevy's `lib.rs` hook tests, `component/required.rs`,
// `lifecycle.rs`).

@[heap]
struct HookLog {
mut:
	items []string
}

struct Hooked {
	v int
}

fn (h &Hooked) on_add(mut w DeferredWorld, ctx HookContext) {
	w.resource_mut[HookLogRes]().value.items << 'add ${h.v}'
}

fn (h &Hooked) on_insert(mut w DeferredWorld, ctx HookContext) {
	w.resource_mut[HookLogRes]().value.items << 'insert ${h.v}'
}

fn (h &Hooked) on_discard(mut w DeferredWorld, ctx HookContext) {
	w.resource_mut[HookLogRes]().value.items << 'discard ${h.v}'
}

fn (h &Hooked) on_remove(mut w DeferredWorld, ctx HookContext) {
	w.resource_mut[HookLogRes]().value.items << 'remove ${h.v}'
}

fn (h &Hooked) on_despawn(mut w DeferredWorld, ctx HookContext) {
	w.resource_mut[HookLogRes]().value.items << 'despawn ${h.v}'
}

struct HookLogRes {
mut:
	items []string
}

fn hook_world() &World {
	mut w := World.new()
	w.insert_resource(HookLogRes{})
	return w
}

fn hook_items(w &World) []string {
	return w.resource[HookLogRes]().items
}

fn test_component_hook_order() {
	mut w := hook_world()
	e := w.spawn(Hooked{1})
	w.insert(e, Hooked{2})!
	w.remove[Hooked](e)!
	w.insert(e, Hooked{3})!
	w.despawn(e)
	assert hook_items(w) == ['add 1', 'insert 1', 'discard 1', 'insert 2', 'discard 2', 'remove 2',
		'add 3', 'insert 3', 'despawn 3', 'discard 3', 'remove 3']
}

struct Marker {}

struct SpawnsOnAdd {}

fn (s &SpawnsOnAdd) on_add(mut w DeferredWorld, ctx HookContext) {
	mut c := w.commands()
	c.entity(ctx.entity).insert(Marker{})
}

fn test_hook_commands_applied_after_operation() {
	mut w := World.new()
	e := w.spawn(SpawnsOnAdd{})
	assert w.get[Marker](e) != none
}

fn test_register_component_hooks_closure() {
	mut w := hook_world()
	mut hooks := w.register_component_hooks[Marker]()
	hooks.on_add = fn (mut dw DeferredWorld, ctx HookContext) {
		dw.resource_mut[HookLogRes]().value.items << 'marker added'
	}
	w.spawn(Marker{})
	assert hook_items(w) == ['marker added']
}

struct ReqX {
	v int = 7
}

struct ReqY {
	v int
}

struct NeedsX {}

fn (n NeedsX) required() []Required {
	return [require(ReqX{}), require(ReqY{5})]
}

struct NeedsNeedsX {}

fn (n NeedsNeedsX) required() []Required {
	return [require(NeedsX{})]
}

@[Bundle]
struct ExplicitReq {
	n NeedsX
	x ReqX
}

fn test_required_components() {
	mut w := World.new()
	e := w.spawn(NeedsX{})
	assert w.get[ReqX](e)?.v == 7
	assert w.get[ReqY](e)?.v == 5
	// Explicit values win over required defaults.
	e2 := w.spawn(ExplicitReq{
		x: ReqX{1}
	})
	assert w.get[ReqX](e2)?.v == 1
	// Requirements are transitive.
	e3 := w.spawn(NeedsNeedsX{})
	assert w.get[ReqY](e3)?.v == 5
}

@[volery.ecs.Immutable]
struct Frozen {
mut:
	v int
}

struct FrozenWrite {
mut:
	f &Frozen
}

struct WritesFrozen {
mut:
	q Query[FrozenWrite]
}

fn (mut s WritesFrozen) run() ! {}

fn test_immutable_component() {
	mut w := World.new()
	e := w.spawn(Frozen{1})
	assert w.get_mut[Frozen](e) == none
	w.run_system_once(WritesFrozen{}) or {
		assert err.msg().contains('immutable')
		w.modify_component[Frozen](e, fn (mut f Frozen) {
			f.v = 2
		})!
		assert w.get[Frozen](e)?.v == 2
		return
	}
	assert false
}

struct ReadsRemoved {
mut:
	removed RemovedComponents[Marker]
	out     ResMut[HookLogRes]
}

fn (mut s ReadsRemoved) run() ! {
	for e in s.removed.read() {
		s.out.get_mut().items << 'removed ${e.index()}'
	}
}

fn test_removal_detection() {
	mut w := hook_world()
	a := w.spawn(Marker{})
	b := w.spawn(Marker{})
	mut s := Schedule.new(schedule_label('R'))
	s.add_systems(system(ReadsRemoved{}))
	w.remove[Marker](a)!
	w.despawn(b)
	s.run(mut w)
	s.run(mut w)
	assert hook_items(w) == ['removed ${a.index()}', 'removed ${b.index()}']
	w.clear_trackers()
	w.clear_trackers()
	assert w.removed[Marker]() == []
}

fn test_name() {
	n := Name.new('joe')
	assert n.str() == 'joe'
}
