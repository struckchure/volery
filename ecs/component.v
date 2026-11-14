module ecs

// ComponentId is a dense per-world index (0, 1, 2, …), assigned when a
// component type is first registered (D13). `typeof[K]().idx` is stable
// but sparse, so it is only the lookup key.
pub type ComponentId = u32

// StorageType says where a component's values live.
pub enum StorageType {
	table      // in its archetype's table, one column per component (default)
	sparse_set // in a per-component sparse set (`@[volery.ecs.SparseSet]`)
}

// SparseSet marks a component for sparse-set storage: `@[volery.ecs.SparseSet]`.
// Adding and removing it is cheap; iterating it is slower.
@[attribute]
pub struct SparseSet {}

// Immutable marks a component that queries may not write:
// `@[volery.ecs.Immutable]`. A query with the component in its `mut:`
// section fails to initialise, `World.get_mut` returns none; change it with
// `insert` or `modify_component`, which run the replace hooks.
@[attribute]
pub struct Immutable {}

// Bundle marks a struct whose fields are components or nested bundles:
// `@[volery.ecs.Bundle]` (D10).
@[attribute]
pub struct Bundle {}

// Ignore leaves a bundle field out of the bundle: `@[volery.ecs.Ignore]` (Bevy's
// `#[bundle(ignore)]`). On `take`, the field gets its default.
@[attribute]
pub struct Ignore {}

// ComponentInfo describes a registered component type. Everything comes
// from comptime when the type is first seen (`ComponentDescriptor` in
// Bevy's component/info.rs).
pub struct ComponentInfo {
pub:
	id        ComponentId
	name      string // V's module-qualified type name, e.g. `main.Position`
	size      int
	type_idx  int  // typeof[K]().idx
	scanned   bool // holds references, so its memory is GC-scanned (D7)
	storage   StorageType
	immutable bool
pub mut:
	hooks                    ComponentHooks
	references               ?ComponentReferenceVisitor
	reference_audit          ?ComponentReferenceAuditVisitor
	reference_source         ?ComponentReferenceSourceType
	reference_source_removed ?ComponentReferenceSourceType
	reference_claims         map[u64][]ComponentClaim
	// required lists the components this one requires (its `required()`
	// method), resolved on first insert.
	required_fn ?fn () []Required
}

// ComponentDescriptor is what the generic registration shim hands to the
// non-generic registry.
pub struct ComponentDescriptor {
pub:
	name                     string
	size                     int
	type_idx                 int
	scanned                  bool
	storage                  StorageType
	immutable                bool
	hooks                    ComponentHooks
	references               ?ComponentReferenceVisitor
	reference_audit          ?ComponentReferenceAuditVisitor
	reference_source         ?ComponentReferenceSourceType
	reference_source_removed ?ComponentReferenceSourceType
	required_fn              ?fn () []Required
}

// Components is the per-world component registry.
pub struct Components {
mut:
	infos   []ComponentInfo
	by_type map[int]ComponentId
}

// component_descriptor builds the descriptor of `T` at compile time. It is
// the only generic step of registration (Bevy keeps its generic entry
// points as thin shims, component/register.rs:163-230).
pub fn component_descriptor[K]() ComponentDescriptor {
	mut storage := StorageType.table
	mut immutable := false
	$for a in K.attributes {
		// Matched by type and by name; see is_bundle.
		$if a is SparseSet {
			storage = .sparse_set
		} $else $if a.name == 'SparseSet' {
			storage = .sparse_set
		}
		$if a is Immutable {
			immutable = true
		} $else $if a.name == 'Immutable' {
			immutable = true
		}
	}
	// A struct without fields is zero-sized, as in Rust; C gives it one byte.
	mut size := int(sizeof(K))
	$if K is $struct {
		mut fields := 0
		$for f in K.fields {
			_ = f
			fields++
		}
		if fields == 0 {
			size = 0
		}
	}
	return ComponentDescriptor{
		name:                     K.name
		size:                     size
		type_idx:                 typeof[K]().idx
		scanned:                  isreftype(K)
		storage:                  storage
		immutable:                immutable
		hooks:                    component_hooks[K]()
		references:               component_reference_visitor[K]()
		reference_audit:          component_reference_audit_visitor[K]()
		reference_source:         component_reference_source[K]()
		reference_source_removed: component_reference_source_removal[K]()
		required_fn:              required_of[K]()
	}
}

// register_component returns the id of `T`, registering it on first use.
pub fn (mut c Components) register_component[K]() ComponentId {
	if id := c.by_type[typeof[K]().idx] {
		return id
	}
	return c.register_descriptor(component_descriptor[K]())
}

// component_id returns the id of `T` if it is registered.
pub fn (c &Components) component_id[K]() ?ComponentId {
	return c.by_type[typeof[K]().idx] or { return none }
}

// register_descriptor registers a component from its descriptor; calling it
// again for the same type returns the existing id.
pub fn (mut c Components) register_descriptor(d ComponentDescriptor) ComponentId {
	if id := c.by_type[d.type_idx] {
		return id
	}
	id := ComponentId(c.infos.len)
	c.infos << ComponentInfo{
		id:                       id
		name:                     d.name
		size:                     d.size
		type_idx:                 d.type_idx
		scanned:                  d.scanned
		storage:                  d.storage
		immutable:                d.immutable
		hooks:                    d.hooks
		references:               d.references
		reference_audit:          d.reference_audit
		reference_source:         d.reference_source
		reference_source_removed: d.reference_source_removed
		required_fn:              d.required_fn
	}
	c.by_type[d.type_idx] = id
	return id
}

// get_info returns the descriptor of a registered component.
pub fn (c &Components) get_info(id ComponentId) ?ComponentInfo {
	if int(id) < c.infos.len {
		return c.infos[id]
	}
	return none
}

// info returns the descriptor of a registered component; it panics on an
// unknown id.
pub fn (c &Components) info(id ComponentId) ComponentInfo {
	return c.infos[id]
}

// len returns the number of registered components.
pub fn (c &Components) len() int {
	return c.infos.len
}
