// Component registration (D13, spec §3.7 Q6). A component registers the
// first time a generic entry point sees its type; `register[T]()` does the
// same explicitly. Everything in the descriptor comes from comptime.
module ecs

// ComponentId is a dense per-world index (0, 1, 2, …), unlike
// `typeof[T]().idx`, which is a sparse hash-like int.
pub type ComponentId = u32

// SparseSet marks a component for sparse-set storage: `@[ecs.SparseSet]`.
// The spike stores every component in tables and only records the flag.
@[attribute]
pub struct SparseSet {}

// Immutable marks a component that queries may not write: `@[ecs.Immutable]`.
@[attribute]
pub struct Immutable {}

// HookFn is a type-erased component hook: component pointer and entity.
pub type HookFn = fn (component voidptr, e Entity)

// ComponentInfo describes one registered component type.
pub struct ComponentInfo {
pub:
	id        ComponentId
	name      string
	size      int
	type_idx  int
	scanned   bool // holds references, so its column is GC-scanned memory (D7)
	sparse    bool
	immutable bool
	on_add    ?HookFn
}

struct Registry {
mut:
	by_type map[int]ComponentId
	infos   []ComponentInfo
}

// component_id returns the dense id of `T`, registering it on first use.
pub fn (mut w World) component_id[T]() ComponentId {
	if id := w.registry.by_type[typeof[T]().idx] {
		return id
	}
	return w.register[T]()
}

// register registers `T` and returns its id. Calling it again is a no-op.
pub fn (mut w World) register[T]() ComponentId {
	idx := typeof[T]().idx
	if id := w.registry.by_type[idx] {
		return id
	}
	mut sparse := false
	mut immutable := false
	$for a in T.attributes {
		$if a is SparseSet {
			sparse = true
		}
		$if a is Immutable {
			immutable = true
		}
	}
	mut on_add := ?HookFn(none)
	$for m in T.methods {
		$if m.name == 'on_add' {
			on_add = hook_on_add[T]
		}
	}
	id := ComponentId(w.registry.infos.len)
	w.registry.infos << ComponentInfo{
		id:        id
		name:      T.name
		size:      int(sizeof(T))
		type_idx:  idx
		scanned:   isreftype(T)
		sparse:    sparse
		immutable: immutable
		on_add:    on_add
	}
	w.registry.by_type[idx] = id
	return id
}

// info returns the descriptor of a registered component.
pub fn (w &World) info(id ComponentId) ComponentInfo {
	return w.registry.infos[id]
}

fn hook_on_add[T](p voidptr, e Entity) {
	unsafe {
		mut c := &T(p)
		c.on_add(e)
	}
}
