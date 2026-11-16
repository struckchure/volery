module asset

import volery.pkg.ecs

// Loader ownership is separate from reflected fields: a mutable field refresh
// must never discard dependencies deliberately omitted from the payload.
struct LoaderDependencies {
	ids    []UntypedAssetId
	claims []ecs.ComponentClaim
}

fn (mut store Store[A]) release_loader_dependencies(id AssetId[A]) {
	key := ownership_key(id)
	dependencies := store.loader_dependencies[key]
	store.loader_dependencies.delete(key)
	for claim in dependencies.claims {
		claim.release()
	}
}

fn (mut store Store[A]) set_loader_dependencies(id AssetId[A], ids []UntypedAssetId) {
	store.release_loader_dependencies(id)
	if ids.len == 0 || isnil(store.dependency_server) {
		return
	}
	mut server := store.dependency_server
	mut claims := []ecs.ComponentClaim{}
	for dependency in ids {
		server.mu.lock()
		entry := server.types[dependency.type_idx] or {
			server.mu.unlock()
			continue
		}
		server.mu.unlock()
		if claim := entry.retain(dependency) {
			claims << claim
		}
	}
	store.loader_dependencies[ownership_key(id)] = LoaderDependencies{
		ids:    ids.clone()
		claims: claims
	}
}
