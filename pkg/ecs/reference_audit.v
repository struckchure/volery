module ecs

// Read-only companion to ComponentReference. Keys identify ownership lifetimes,
// not recycled ids. Only explicit debug audits walk the world. Implementers
// have `component_reference_key(world &World) string`; the interface is a
// marker, see ComponentReference.
pub interface ComponentReferenceAudit {
	component_reference_audit()
}

// component_reference_keys returns the audit keys of the references in the
// component at `value`. It runs the component's reference walker as an audit.
fn component_reference_keys(walker ComponentReferenceWalker, value voidptr, world &World) []string {
	mut walk := ReferenceWalk{
		world: unsafe { world }
		audit: true
	}
	walker(value, mut walk)
	return walk.keys
}

// audit_component_references walks actual values independently of the write journal and cached claims.
// Call exclusively, after writers have finished.
pub fn (world &World) audit_component_references() map[string]int {
	mut counts := map[string]int{}
	for archetype in world.archetypes.archetypes {
		for id in archetype.components {
			walker := world.components.infos[id].references or { continue }
			for row in archetype.entities {
				if value := world.get_by_id(row.entity, id) {
					for key in component_reference_keys(walker, value, world) {
						counts[key]++
					}
				}
			}
		}
	}
	return counts
}
