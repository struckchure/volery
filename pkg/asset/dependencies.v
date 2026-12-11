module asset

import volery.pkg.ecs

// Copies remain ids; the containing asset owns one claim per dependency field.
// Implementers have `dependency_id() UntypedAssetId`. The interface is a
// marker (see ecs.QueryTerm for why it declares only `asset_dependency`).
pub interface AssetDependency {
	asset_dependency()
}

// asset_dependency marks `Handle` as AssetDependency; it is never called.
pub fn (_ Handle[A]) asset_dependency() {}

// dependency_id returns this handle's untyped id for automatic asset dependency tracking.
pub fn (handle Handle[A]) dependency_id() UntypedAssetId {
	return handle.id.untyped()
}

fn append_dependencies[T](value T, mut ids []UntypedAssetId) {
	$if T is $pointer {
		return
	} $else $if T is $option {
		if inner := value {
			append_dependencies(inner, mut ids)
		}
	} $else $if T is AssetDependency {
		ids << value.dependency_id()
	} $else $if T is $array {
		for item in value {
			append_dependencies(item, mut ids)
		}
	} $else $if T is $map {
		for _, item in value {
			append_dependencies(item, mut ids)
		}
	} $else $if T is $struct {
		$for field in T.fields {
			append_dependencies(value.$(field.name), mut ids)
		}
	}
}

// dependency_ids_of is the descriptor function of `A`: the asset handles
// in the fields of the `A` at `value`.
fn dependency_ids_of[A](value voidptr) []UntypedAssetId {
	mut ids := []UntypedAssetId{}
	$if A is $struct {
		v := unsafe { &A(value) }
		$for field in A.fields {
			append_dependencies(v.$(field.name), mut ids)
		}
	}
	return ids
}

fn (mut store Store) release_dependencies(id RawAssetId) {
	key := id.key()
	claims := store.dependencies[key] or { []ecs.ComponentClaim{} }
	store.dependencies.delete(key)
	for claim in claims {
		claim.release()
	}
}

fn (mut store Store) update_dependencies(id RawAssetId, value voidptr) {
	store.release_dependencies(id)
	if isnil(store.dependency_server) {
		return
	}
	mut server := store.dependency_server
	mut claims := []ecs.ComponentClaim{}
	for dependency in store.dependency_ids_fn(value) {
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
	if claims.len > 0 {
		store.dependencies[id.key()] = claims
	}
}

fn (mut store Store) flush_dependencies() {
	ids := store.dirty_dependencies.values()
	store.dirty_dependencies.clear()
	for id in ids {
		value := store.value_ptr(id)
		if value != unsafe { nil } {
			store.update_dependencies(id, value)
		}
	}
}

// Replacement changes dependency resolution and loader destination. Refresh
// only on storage identity changes, never as a per-frame sweep.
fn bind_store(mut server ServerState, target &Store) {
	type_idx := target.type_idx
	server.mu.lock()
	previous := server.types[type_idx] or { AssetType{} }
	if voidptr(previous.store) == voidptr(target) {
		server.mu.unlock()
		return
	}
	server.mu.unlock()
	mut store := unsafe { target }
	store.dependency_server = unsafe { &server }
	entry := AssetType{
		type_idx: type_idx
		alloc:    store.allocator
		store:    store
	}
	server.mu.lock()
	server.types[type_idx] = entry
	for _, path in server.paths {
		if path.type_idx == type_idx {
			mut allocator := store.allocator
			allocator.claim(path.index)
		}
	}
	entries := server.types.values()
	server.mu.unlock()
	if !isnil(previous.store) {
		previous.detach_dependencies()
	}
	for current in entries {
		current.refresh_dependencies()
	}
	server.refresh_pending_claims(type_idx)
	server.reconcile_pending_dependencies()
}

// The server's view of a registered asset type: its store, through which
// loads are inserted and dependencies, lifetimes and audits run.

fn (t AssetType) insert(index AssetIndex, value voidptr) {
	mut store := t.store
	store.insert_at(index, value)
}

fn (t AssetType) own_dependencies(index AssetIndex, ids []UntypedAssetId) {
	mut store := t.store
	store.set_loader_dependencies(RawAssetId{ index: index }, ids)
}

fn (t AssetType) retain(id UntypedAssetId) ?ecs.ComponentClaim {
	mut store := t.store
	lease := store.retain_lease(RawAssetId{ index: id.index, uuid: id.uuid }, false) or {
		return none
	}
	return lease_claim(lease)
}

fn (t AssetType) flush_dependencies() {
	mut store := t.store
	store.flush_dependencies()
}

fn (t AssetType) refresh_dependencies() {
	mut store := t.store
	for id in store.raw_ids() {
		value := store.value_ptr(id)
		if value != unsafe { nil } {
			store.update_dependencies(id, value)
		}
		if dependencies := store.loader_dependencies[id.key()] {
			store.set_loader_dependencies(id, dependencies.ids)
		}
	}
}

fn (t AssetType) detach_dependencies() {
	mut store := t.store
	for id in store.raw_ids() {
		store.release_dependencies(id)
		store.release_loader_dependencies(id)
	}
	store.dependency_server = unsafe { nil }
	mut allocator := store.allocator
	allocator.mu.lock()
	records := allocator.records.values()
	allocator.mu.unlock()
	for refs in records {
		id := RawAssetId{
			index: refs.id.index
		}
		if !store.contains(id) {
			store.invalidate(id)
		}
	}
}

fn (t AssetType) begin_frame() {
	mut store := t.store
	store.sync_reservations()
	store.lifetime_frame++
	mut allocator := store.allocator
	allocator.mu.lock()
	allocator.frame = store.lifetime_frame
	allocator.mu.unlock()
}

fn (t AssetType) collect() int {
	mut store := t.store
	return store.collect()
}

fn (t AssetType) cancel_pending(id UntypedAssetId) {
	mut store := t.store
	raw := RawAssetId{
		index: id.index
		uuid:  id.uuid
	}
	if store.contains(raw) {
		store.remove_raw(raw)
	} else if store.allocator.is_active(id.index) {
		store.invalidate(raw)
	}
}

fn (t AssetType) pin(id UntypedAssetId) ! {
	mut store := t.store
	store.pin_raw(RawAssetId{ index: id.index, uuid: id.uuid })!
}

fn (t AssetType) unpin(id UntypedAssetId) ! {
	mut store := t.store
	store.unpin_raw(RawAssetId{ index: id.index, uuid: id.uuid })!
}

fn (t AssetType) reference_key(id UntypedAssetId) string {
	return t.store.reference_key(RawAssetId{ index: id.index, uuid: id.uuid })
}

fn (t AssetType) audit_dependencies() []string {
	store := t.store
	mut keys := []string{}
	if isnil(store.dependency_server) {
		return keys
	}
	mut server := store.dependency_server
	for id in store.raw_ids() {
		value := store.value_ptr(id)
		if value == unsafe { nil } {
			continue
		}
		for dependency in store.dependency_ids_fn(value) {
			key := server.dependency_key(dependency)
			if key != '' {
				keys << key
			}
		}
		loader := store.loader_dependencies[id.key()] or { LoaderDependencies{} }
		for dependency in loader.ids {
			key := server.dependency_key(dependency)
			if key != '' {
				keys << key
			}
		}
	}
	return keys
}

fn (t AssetType) audit_counts() map[string]ReferenceAuditCount {
	store := t.store
	mut counts := map[string]ReferenceAuditCount{}
	mut allocator := store.allocator
	allocator.mu.lock()
	records := allocator.records.values()
	allocator.mu.unlock()
	for refs in records {
		counts['${store.cache_identity}:${refs.token}'] = refs.snapshot()
	}
	for _, refs in store.pins {
		if refs.id.uuid != '' {
			counts['${store.cache_identity}:${refs.token}'] = refs.snapshot()
		}
	}
	return counts
}
