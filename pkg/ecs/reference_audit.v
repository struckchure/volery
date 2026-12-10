module ecs

// Read-only companion to ComponentReference. Keys identify ownership lifetimes,
// not recycled ids. Only explicit debug audits walk the world. Implementers
// have `component_reference_key(world &World) string`; the interface is a
// marker, see ComponentReference.
pub interface ComponentReferenceAudit {
	component_reference_audit()
}

type ComponentReferenceAuditVisitor = fn (value voidptr, world &World) []string

fn audit_reference_value[T](value T, world &World, mut keys []string) {
	$if T is $pointer {
		return
	} $else $if T is $option {
		if inner := value {
			audit_reference_value(inner, world, mut keys)
		}
	} $else $if T is ComponentReferenceAudit {
		key := value.component_reference_key(world)
		if key != '' {
			keys << key
		}
	} $else $if T is $array {
		for item in value {
			audit_reference_value(item, world, mut keys)
		}
	} $else $if T is $map {
		for _, item in value {
			audit_reference_value(item, world, mut keys)
		}
	} $else $if T is $struct {
		$for field in T.fields {
			audit_reference_value(value.$(field.name), world, mut keys)
		}
	}
}

// audit_component_fields is the audit visitor of the struct `K` (see
// visit_component_fields).
fn audit_component_fields[K](value voidptr, world &World) []string {
	mut keys := []string{}
	$if K is $struct {
		component := unsafe { &K(value) }
		$for field in K.fields {
			audit_reference_value(component.$(field.name), world, mut keys)
		}
	}
	return keys
}

// audit_component_references walks actual values independently of the write journal and cached claims.
// Call exclusively, after writers have finished.
pub fn (world &World) audit_component_references() map[string]int {
	mut counts := map[string]int{}
	for archetype in world.archetypes.archetypes {
		for id in archetype.components {
			audit := world.components.infos[id].reference_audit or { continue }
			for row in archetype.entities {
				if value := world.get_by_id(row.entity, id) {
					for key in audit(value, world) {
						counts[key]++
					}
				}
			}
		}
	}
	return counts
}
