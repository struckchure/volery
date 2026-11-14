module asset

// Unregister before releasing claims so worker results cannot reach storage
// that no longer exists in the world. Detached storage stays manually usable.
fn unbind_store[A](mut server ServerState, target &Store[A]) {
	server.mu.lock()
	previous := server.types[typeof[A]().idx] or {
		server.mu.unlock()
		return
	}
	if previous.store_ptr != voidptr(target) {
		server.mu.unlock()
		return
	}
	server.types.delete(typeof[A]().idx)
	for path, info in server.paths.clone() {
		if info.type_idx == typeof[A]().idx {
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
	server.refresh_pending_claims(typeof[A]().idx)
	server.reconcile_pending_dependencies()
}
