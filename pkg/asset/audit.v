module asset

import volery.pkg.ecs

struct ReferenceAuditCount {
	actual   int
	explicit int
}

fn (store &Store[A]) reference_key(id AssetId[A]) string {
	if id.uuid == '' && id.index.to_bits() == 0 {
		return ''
	}
	if refs := store.pins[ownership_key(id)] {
		return '${store.cache_identity}:${refs.token}'
	}
	if !id.is_uuid() {
		mut allocator := store.allocator
		if refs := allocator.reference(id.index) {
			return '${store.cache_identity}:${refs.token}'
		}
	}
	return 'unresolved:${typeof[A]().idx}:${ownership_key(id)}'
}

// component_reference_audit marks `Handle` as ComponentReferenceAudit; it is never called.
pub fn (_ Handle[A]) component_reference_audit() {}

// component_reference_key returns the handle's ownership audit key, or an empty key for a zero handle.
pub fn (handle Handle[A]) component_reference_key(world &ecs.World) string {
	if !world.contains_resource[Assets[A]]() {
		if handle.id.uuid == '' && handle.id.index.to_bits() == 0 {
			return ''
		}
		return 'unresolved:${typeof[A]().idx}:${ownership_key(handle.id)}'
	}
	return world.resource[Assets[A]]().store.reference_key(handle.id)
}

fn (mut server ServerState) dependency_key(id UntypedAssetId) string {
	if id.uuid == '' && id.index.to_bits() == 0 {
		return ''
	}
	// Audit holds server.mu throughout the independent walk and snapshots.
	entry := server.types[id.type_idx] or {
		return 'unresolved:${id.type_idx}:${id.uuid}:${id.index.to_bits()}'
	}
	return entry.reference_key(id)
}

// audit compares independent value walks to effective counts, including queued
// releases, explicit pins and pending reservations. Does not repair writes.
pub fn (server &AssetServer) audit(world &ecs.World) ! {
	mut state := server.state
	state.mu.lock()
	defer { state.mu.unlock() }
	entries := state.types.values()
	mut expected := world.audit_component_references()
	state.audit_pending(mut expected)
	mut actual := map[string]ReferenceAuditCount{}
	for entry in entries {
		for key in entry.audit_dependencies() {
			expected[key]++
		}
		for key, count in entry.audit_counts() {
			actual[key] = count
			expected[key] += count.explicit
		}
	}
	mut errors := []string{}
	for key, count in actual {
		if count.actual < 0 || count.explicit < 0 || count.actual != expected[key] {
			errors << '${key}: tracked ${count.actual}, walked ${expected[key]} (explicit ${count.explicit})'
		}
	}
	for key, count in expected {
		if key !in actual && count != 0 {
			errors << '${key}: missing ownership record for ${count} references'
		}
	}
	if errors.len > 0 {
		errors.sort()
		return error('asset ownership audit failed:\n' + errors.join('\n'))
	}
}
