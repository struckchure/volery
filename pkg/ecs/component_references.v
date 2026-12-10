module ecs

// ComponentReference lets another module participate in component ownership
// without making ECS depend on that module. The generated visitor is separate
// from user lifecycle hooks, so registering a hook cannot disable tracking.
// Implementers have `component_claim(mut world DeferredWorld) ?ComponentClaim`.
// The interface is a marker: code tests `$if T is ComponentReference` and calls the
// methods on the concrete type. It declares only `component_reference`, which nothing
// calls, because the compiler checks every used generic method whose name
// an interface declares by scanning all used functions per specialization
// (see QueryTerm).
pub interface ComponentReference {
	component_reference()
}

// A claim belongs to one lifetime, not whichever value later occupies an id.
// Releasing it calls `release_fn(data)`, then releases `parts`. A plain
// function and its data rather than a closure: claims come and go with
// every insert, and on wasm32 each live closure holds one slot of a fixed
// pool (V's closure pools there), while elsewhere V never frees closures.
// A claim with no `release_fn` and no parts only marks interest in
// `source_type`.
pub struct ComponentClaim {
pub:
	source_type int
	release_fn  fn (data voidptr) = unsafe { nil }
	data        voidptr
	parts       []ComponentClaim
}

// release gives up the claim.
pub fn (c ComponentClaim) release() {
	if c.release_fn != unsafe { nil } {
		c.release_fn(c.data)
	}
	for part in c.parts {
		part.release()
	}
}

// ComponentReferenceSource and ComponentReferenceSourceRemoval are
// implemented by types that have `reference_source_type() int` and
// `reference_source_changed(mut world DeferredWorld)` or
// `reference_source_removed(mut world DeferredWorld)`; both are markers, see
// ComponentReference.
pub interface ComponentReferenceSource {
	reference_source()
}

pub interface ComponentReferenceSourceRemoval {
	reference_source_removal()
}

type ComponentReferenceWalker = fn (value voidptr, mut walk ReferenceWalk)
type ComponentReferenceSourceType = fn (value voidptr, mut world DeferredWorld) int

fn component_reference_source_removal[K]() ?ComponentReferenceSourceType {
	$if K is ComponentReferenceSourceRemoval {
		return fn [K](value voidptr, mut world DeferredWorld) int {
			source := unsafe { &K(value) }
			source.reference_source_removed(mut world)
			return source.reference_source_type()
		}
	}
	return none
}

fn component_reference_source[K]() ?ComponentReferenceSourceType {
	$if K is ComponentReferenceSource {
		return fn [K](value voidptr, mut world DeferredWorld) int {
			source := unsafe { &K(value) }
			source.reference_source_changed(mut world)
			return source.reference_source_type()
		}
	}
	return none
}

// ReferenceWalk is one pass over a component's value. It collects the claims of
// the references in it or, for an audit, their keys (see reference_audit.v).
struct ReferenceWalk {
mut:
	world  &World
	audit  bool
	claims []ComponentClaim
	keys   []string
}

// walk_reference_value visits `value` and what it holds. One walker serves the
// claims and the audit, so a type reachable from a component costs one
// specialisation, not one per pass. A type that takes part in only one of the
// passes is a leaf in that pass and is walked through in the other, as two
// separate walkers would do.
fn walk_reference_value[T](value T, mut walk ReferenceWalk) {
	$if T is $pointer {
		// Borrowed pointers are not ownership fields. Do not chase cyclic graphs.
		return
	} $else $if T is $option {
		if inner := value {
			walk_reference_value(inner, mut walk)
		}
	} $else {
		$if T is ComponentReference {
			if !walk.audit {
				mut dw := DeferredWorld{ world: walk.world }
				if claim := value.component_claim(mut dw) {
					walk.claims << claim
				}
				return
			}
		}
		$if T is ComponentReferenceAudit {
			if walk.audit {
				key := value.component_reference_key(walk.world)
				if key != '' {
					walk.keys << key
				}
				return
			}
		}
		$if T is ComponentReference {
			$if T is ComponentReferenceAudit {
				// A leaf in both passes: nothing below it is walked.
				return
			}
		}
		$if T is $array {
			for item in value {
				walk_reference_value(item, mut walk)
			}
		} $else $if T is $map {
			for _, item in value {
				walk_reference_value(item, mut walk)
			}
		} $else $if T is $struct {
			$for field in T.fields {
				walk_reference_value(value.$(field.name), mut walk)
			}
		}
	}
}

// walk_component_fields is the reference walker of the struct `K`. A plain
// generic function, not a closure made by another generic function: one
// specialisation per component type.
fn walk_component_fields[K](value voidptr, mut walk ReferenceWalk) {
	$if K is $struct {
		component := unsafe { &K(value) }
		$for field in K.fields {
			walk_reference_value(component.$(field.name), mut walk)
		}
	}
}

// component_claims returns the claims of the references in the component at `value`.
fn component_claims(walker ComponentReferenceWalker, value voidptr, mut world DeferredWorld) []ComponentClaim {
	mut walk := ReferenceWalk{
		world: world.world
	}
	walker(value, mut walk)
	return walk.claims
}

fn (mut world World) release_component_claims(entity Entity, ids []ComponentId) {
	for id in ids {
		world.release_component_claim(entity, id)
	}
}

// release_component_claim is `release_component_claims` for one component,
// without an array (the reference flush calls it for every written component).
fn (mut world World) release_component_claim(entity Entity, id ComponentId) {
	claims := world.components.infos[id].reference_claims[entity.to_bits()] or { return }
	world.components.infos[id].reference_claims.delete(entity.to_bits())
	for claim in claims {
		claim.release()
	}
}

fn (mut world World) invalidate_reference_source(source_type int) {
	for mut info in world.components.infos {
		for entity, claims in info.reference_claims.clone() {
			mut replacement := []ComponentClaim{}
			for claim in claims {
				if claim.source_type == source_type {
					claim.release()
					// Keep resolution interest, not ownership, for reinsertion.
					replacement << ComponentClaim{
						source_type: source_type
					}
				} else {
					replacement << claim
				}
			}
			info.reference_claims[entity] = replacement
		}
	}
}

fn (mut world World) detach_reference_sources() {
	mut dw := DeferredWorld{ world: unsafe { world } }
	for archetype in world.archetypes.archetypes {
		for id in archetype.components {
			detach := world.components.infos[id].reference_source_removed or { continue }
			for row in archetype.entities {
				if value := world.get_by_id(row.entity, id) {
					world.invalidate_reference_source(detach(value, mut dw))
				}
			}
		}
	}
}

fn (mut world World) refresh_component_claims(source_type int) {
	mut dw := DeferredWorld{ world: unsafe { world } }
	for id in 0 .. world.components.infos.len {
		visit := world.components.infos[id].references or { continue }
		mut entities := []Entity{}
		for bits, claims in world.components.infos[id].reference_claims {
			if claims.any(it.source_type == source_type) {
				entities << Entity.from_bits(bits)
			}
		}
		for entity in entities {
			world.release_component_claims(entity, [ComponentId(id)])
			if value := world.get_by_id(entity, ComponentId(id)) {
				claims := component_claims(visit, value, mut dw)
				if claims.len > 0 {
					world.components.infos[id].reference_claims[entity.to_bits()] = claims
				}
			}
		}
	}
}
