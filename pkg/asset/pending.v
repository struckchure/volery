module asset

import volery.pkg.ecs
import sync

struct PendingDependency {
	parent  string
	request u64
	id      UntypedAssetId
	hold    &AssetReferences
}

fn pending_hold_key(request u64, id UntypedAssetId) string {
	return '${request}:${id.type_idx}:${id.index.to_bits()}'
}

// Caller holds server.mu across count transitions and bookkeeping.
fn (mut server ServerState) publish_pending_locked(dependency PendingDependency) {
	server.pending_dependencies << dependency
	server.request_holds[pending_hold_key(dependency.request, dependency.id)]++
}

fn (mut server ServerState) drop_internal_locked(request u64, id UntypedAssetId) {
	key := pending_hold_key(request, id)
	count := server.request_holds[key]
	assert count > 0, 'asset: unbalanced loader hold'
	if count == 1 {
		server.request_holds.delete(key)
	} else {
		server.request_holds[key] = count - 1
	}
}

fn (mut server ServerState) load_dependency[A](path string, parent string, request u64, owned bool) Handle[A] {
	return Handle[A]{AssetId[A]{
		index: server.load_dependency_index(path, typeof[A]().idx, parent, request, owned)
	}}
}

// load_dependency_index loads `path` as an asset of type `type_idx` for the
// running request and holds it until the request ends; zero when the path is
// empty or the request is no longer live.
fn (mut server ServerState) load_dependency_index(path string, type_idx int, parent string, request u64, owned bool) AssetIndex {
	if path == '' {
		return AssetIndex{}
	}
	for {
		index := server.load_index(path, type_idx)
		server.mu.lock()
		if !server.request_live_locked(parent, request) {
			server.mu.unlock()
			return AssetIndex{}
		}
		entry := server.types[type_idx] or {
			server.mu.unlock()
			return AssetIndex{}
		}
		info := server.paths[path] or {
			server.mu.unlock()
			continue
		}
		mut allocator := entry.alloc
		if info.index == index {
			if hold := allocator.hold(info.index) {
				id := UntypedAssetId{
					type_idx: type_idx
					index:    index
				}
				// Linearize the hold against collection before publication.
				server.publish_pending_locked(PendingDependency{parent, request, id, hold})
				if owned {
					server.pending_loader_ids[request] << id
				}
				server.mu.unlock()
				return index
			}
			server.paths.delete(path)
			server.index_paths.delete('${info.type_idx}:${info.index.to_bits()}')
		}
		server.mu.unlock()
	}
	return AssetIndex{}
}

// Running loaders temporarily own ctx.load dependencies. Claims transfer to
// actual fields at insertion, or release on failure/cancellation. Workers
// publish ids, never mutate stores or component claims.
fn (mut server ServerState) reconcile_pending_dependencies() {
	server.mu.lock()
	pending := server.pending_dependencies.clone()
	server.pending_dependencies.clear()
	server.mu.unlock()
	for dependency in pending {
		server.mu.lock()
		if !server.request_live_locked(dependency.parent, dependency.request) {
			abandoned, cancelled := server.cancel_request_locked(dependency.parent, dependency.request)
			if abandoned {
				dependency.hold.change(-1, false) or { panic(err) }
				server.drop_internal_locked(dependency.request, dependency.id)
				server.mu.unlock()
				reclaim_cancelled_labels(cancelled)
				continue
			}
		}
		entry := server.types[dependency.id.type_idx] or {
			dependency.hold.change(-1, false) or { panic(err) }
			server.drop_internal_locked(dependency.request, dependency.id)
			server.mu.unlock()
			continue
		}
		if claim := entry.retain(dependency.id) {
			unsafe {
				server.pending_claims[dependency.request] << claim
			}
			server.pending_ids[dependency.request] << dependency.id
			server.pending_owned_ids[dependency.request] << dependency.id
			server.pending_parents[dependency.request] = dependency.parent
		} else {
			server.drop_internal_locked(dependency.request, dependency.id)
		}
		dependency.hold.change(-1, false) or { panic(err) }
		server.mu.unlock()
	}
	for request, parent in server.pending_parents.clone() {
		server.mu.lock()
		if !server.request_live_locked(parent, request) {
			_, cancelled := server.cancel_request_locked(parent, request)
			server.mu.unlock()
			reclaim_cancelled_labels(cancelled)
		} else {
			server.mu.unlock()
		}
	}
}

fn (mut server ServerState) request_live(parent string, request u64) bool {
	server.mu.lock()
	defer { server.mu.unlock() }
	return server.request_live_locked(parent, request)
}

fn (mut server ServerState) request_live_locked(parent string, request u64) bool {
	return server.request_live_mode_locked(parent, request, true)
}

fn (mut server ServerState) request_live_mode_locked(parent string, request u64, allow_grace bool) bool {
	if request == 0 || server.jobs[parent] != request {
		return false
	}
	if info := server.paths[parent] {
		if info.request == request {
			return true
		}
	}
	for path in server.request_labels[request] {
		if info := server.paths[path] {
			if info.producer == request {
				entry := server.types[info.type_idx] or { continue }
				mut allocator := entry.alloc
				if refs := allocator.reference(info.index) {
					id := UntypedAssetId{ type_idx: info.type_idx, index: info.index }
					internal := server.request_holds[pending_hold_key(request, id)]
					allocator.mu.lock()
					frame := allocator.frame
					allocator.mu.unlock()
					mut state := refs.state
					bits := state.load()
					// A fresh label has ordinary creation grace: callers get
					// their promised opportunity to establish an owner.
					if bits & reference_active != 0
						&& (int(bits & reference_mask) > internal
							|| (allow_grace && frame <= refs.born + 1)) {
						return true
					}
				}
			}
		}
	}
	return false
}

fn (mut server ServerState) release_pending_claims(request u64) {
	server.mu.lock()
	defer { server.mu.unlock() }
	server.release_pending_claims_locked(request)
}

fn (mut server ServerState) release_pending_claims_locked(request u64) {
	claims := server.pending_claims[request] or { []ecs.ComponentClaim{} }
	server.pending_claims.delete(request)
	server.pending_parents.delete(request)
	server.pending_ids.delete(request)
	server.pending_loader_ids.delete(request)
	for claim in claims {
		claim.release()
	}
	for id in server.pending_owned_ids[request] {
		server.drop_internal_locked(request, id)
	}
	server.pending_owned_ids.delete(request)
}

struct CancelledLabel {
	entry AssetType
	id    UntypedAssetId
}

fn reclaim_cancelled_labels(labels []CancelledLabel) {
	for label in labels {
		label.entry.cancel_pending(label.id)
	}
}

// Worker acquisitions share server.mu. Strong transitions use stable per-store
// domains, locked before rechecking liveness and invalidating labels. Release
// dependencies only AFTER labels can no longer be acquired.
fn (mut server ServerState) cancel_request_locked(parent string, request u64) (bool, []CancelledLabel) {
	mut domains := []&sync.Mutex{}
	mut entries := server.types.values()
	entries.sort(a.type_idx < b.type_idx)
	for entry in entries {
		domain := entry.alloc.domain
		domain.lock()
		domains << domain
	}
	defer {
		for domain in domains {
			domain.unlock()
		}
	}
	if server.request_live_locked(parent, request) {
		return false, []CancelledLabel{}
	}
	mut cancelled := []CancelledLabel{}
	for path in server.request_labels[request] {
		info := server.paths[path] or { continue }
		if info.producer != request {
			continue
		}
		entry := server.types[info.type_idx] or { continue }
		mut allocator := entry.alloc
		refs := allocator.reference(info.index) or { continue }
		id := UntypedAssetId{ type_idx: info.type_idx, index: info.index }
		internal := server.request_holds[pending_hold_key(request, id)]
		mut state := refs.state
		if state.compare_and_swap(reference_active | u64(internal), u64(internal)) {
			cancelled << CancelledLabel{entry, id}
		}
	}
	if server.jobs[parent] == request {
		server.jobs.delete(parent)
	}
	server.request_labels.delete(request)
	server.release_pending_claims_locked(request)
	mut remaining := []PendingDependency{}
	for dependency in server.pending_dependencies {
		if dependency.request == request {
			dependency.hold.change(-1, false) or { panic(err) }
			server.drop_internal_locked(request, dependency.id)
		} else {
			remaining << dependency
		}
	}
	server.pending_dependencies = remaining
	return true, cancelled
}

fn (mut server ServerState) refresh_pending_claims(source_type int) {
	server.mu.lock()
	defer { server.mu.unlock() }
	for request, ids in server.pending_ids.clone() {
		if !ids.any(it.type_idx == source_type) {
			continue
		}
		for claim in server.pending_claims[request] or { []ecs.ComponentClaim{} } {
			claim.release()
		}
		for id in server.pending_owned_ids[request] {
			server.drop_internal_locked(request, id)
		}
		mut claims := []ecs.ComponentClaim{}
		mut owned := []UntypedAssetId{}
		for id in ids {
			entry := server.types[id.type_idx] or { continue }
			if claim := entry.retain(id) {
				claims << claim
				owned << id
				server.request_holds[pending_hold_key(request, id)]++
			}
		}
		server.pending_claims[request] = claims
		server.pending_owned_ids[request] = owned
	}
}

fn (mut server ServerState) audit_pending(mut expected map[string]int) {
	for dependency in server.pending_dependencies {
		key := server.dependency_key(dependency.id)
		if key != '' {
			expected[key]++
		}
	}
	for _, ids in server.pending_ids {
		for id in ids {
			key := server.dependency_key(id)
			if key != '' {
				expected[key]++
			}
		}
	}
}
