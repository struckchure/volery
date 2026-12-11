module asset

// Unregister before releasing claims so worker results cannot reach storage
// that no longer exists in the world. Detached storage stays manually usable.
fn unbind_store(mut server ServerState, target &Store) {
	type_idx := target.type_idx
	server.mu.lock()
	previous := server.types[type_idx] or {
		server.mu.unlock()
		return
	}
	if voidptr(previous.store) != voidptr(target) {
		server.mu.unlock()
		return
	}
	server.types.delete(type_idx)
	for path, info in server.paths.clone() {
		if info.type_idx == type_idx {
			server.paths.delete(path)
			server.index_paths.delete('${info.type_idx}:${info.index.to_bits()}')
		}
	}
	entries := server.types.values()
	server.mu.unlock()
	previous.detach_dependencies()
	for entry in entries {
		entry.refresh_dependencies()
	}
	server.refresh_pending_claims(type_idx)
	server.reconcile_pending_dependencies()
}
