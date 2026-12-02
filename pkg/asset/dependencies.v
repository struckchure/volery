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

fn dependency_ids[A](value &A) []UntypedAssetId {
	mut ids := []UntypedAssetId{}
	$if A is $struct {
		$for field in A.fields {
			append_dependencies(value.$(field.name), mut ids)
		}
	}
	return ids
}

fn (mut store Store[A]) release_dependencies(id AssetId[A]) {
	key := ownership_key(id)
	claims := store.dependencies[key]
	store.dependencies.delete(key)
	for claim in claims {
		claim.release()
	}
}

fn (mut store Store[A]) update_dependencies(id AssetId[A], value &A) {
	store.release_dependencies(id)
	if isnil(store.dependency_server) {
		return
	}
	mut server := store.dependency_server
	mut claims := []ecs.ComponentClaim{}
	for dependency in dependency_ids(value) {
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
		store.dependencies[ownership_key(id)] = claims
	}
}

fn (mut store Store[A]) flush_dependencies() {
	ids := store.dirty_dependencies.values()
	store.dirty_dependencies.clear()
	for id in ids {
		if value := store.get(id) {
			store.update_dependencies(id, value)
		}
	}
}

// Replacement changes dependency resolution and loader destination. Refresh
// only on storage identity changes, never as a per-frame sweep.
fn bind_store[A](mut server ServerState, target &Store[A]) {
	store_ptr := voidptr(target)
	server.mu.lock()
	previous := server.types[typeof[A]().idx] or { AssetType{} }
	if previous.store_ptr == store_ptr {
		server.mu.unlock()
		return
	}
	server.mu.unlock()
	mut store := target
	store.dependency_server = unsafe { &server }
	entry := AssetType{
		type_idx:             typeof[A]().idx
		store_ptr:            store_ptr
		alloc:                store.allocator
		insert:               fn [store_ptr] [A](index AssetIndex, value voidptr) {
			mut store := unsafe { &Store[A](store_ptr) }
			store.insert_at(index, unsafe { *&A(value) })
		}
		own_dependencies:     fn [store_ptr] [A](index AssetIndex, ids []UntypedAssetId) {
			mut store := unsafe { &Store[A](store_ptr) }
			store.set_loader_dependencies(AssetId[A]{ index: index }, ids)
		}
		retain:               fn [store_ptr] [A](id UntypedAssetId) ?ecs.ComponentClaim {
			mut assets := Assets[A]{ store: unsafe { &Store[A](store_ptr) } }
			owner := assets.retain_claim(Handle[A]{ id: AssetId[A]{ index: id.index, uuid: id.uuid } }, false) or { return none }
			return ecs.ComponentClaim{
				source_type: typeof[A]().idx
				release:     fn [owner] [A]() { owner.release() or { panic(err) } }
			}
		}
		flush_dependencies:   fn [store_ptr] [A]() {
			mut store := unsafe { &Store[A](store_ptr) }
			store.flush_dependencies()
		}
		refresh_dependencies: fn [store_ptr] [A]() {
			mut store := unsafe { &Store[A](store_ptr) }
			for id in store.ids() {
				if value := store.get(id) {
					store.update_dependencies(id, value)
				}
				if dependencies := store.loader_dependencies[ownership_key(id)] {
					store.set_loader_dependencies(id, dependencies.ids)
				}
			}
		}
		detach_dependencies:  fn [store_ptr] [A]() {
			mut store := unsafe { &Store[A](store_ptr) }
			for id in store.ids() {
				store.release_dependencies(id)
				store.release_loader_dependencies(id)
			}
			store.dependency_server = unsafe { nil }
			mut allocator := store.allocator
			allocator.mu.lock()
			records := allocator.records.values()
			allocator.mu.unlock()
			for refs in records {
				id := AssetId[A]{ index: refs.id.index }
				if !store.contains(id) {
					store.invalidate(id)
				}
			}
		}
		begin_frame:          fn [store_ptr] [A]() {
			mut store := unsafe { &Store[A](store_ptr) }
			store.sync_reservations()
			store.lifetime_frame++
			mut allocator := store.allocator
			allocator.mu.lock()
			allocator.frame = store.lifetime_frame
			allocator.mu.unlock()
		}
		collect:              fn [store_ptr] [A]() int {
			mut store := unsafe { &Store[A](store_ptr) }
			return store.collect()
		}
		cancel_pending:       fn [store_ptr] [A](id UntypedAssetId) {
			mut store := unsafe { &Store[A](store_ptr) }
			typed := AssetId[A]{ index: id.index, uuid: id.uuid }
			if store.contains(typed) {
				store.remove(typed)
			} else if store.allocator.is_active(id.index) {
				store.invalidate(typed)
			}
		}
		pin:                  fn [store_ptr] [A](id UntypedAssetId) ! {
			mut store := unsafe { &Store[A](store_ptr) }
			store.pin(AssetId[A]{ index: id.index, uuid: id.uuid })!
		}
		unpin:                fn [store_ptr] [A](id UntypedAssetId) ! {
			mut store := unsafe { &Store[A](store_ptr) }
			store.unpin(AssetId[A]{ index: id.index, uuid: id.uuid })!
		}
		reference_key:        fn [store_ptr] [A](id UntypedAssetId) string {
			store := unsafe { &Store[A](store_ptr) }
			return store.reference_key(AssetId[A]{ index: id.index, uuid: id.uuid })
		}
		audit_dependencies:   fn [store_ptr] [A]() []string {
			store := unsafe { &Store[A](store_ptr) }
			mut keys := []string{}
			if isnil(store.dependency_server) {
				return keys
			}
			mut server := store.dependency_server
			for id in store.ids() {
				value := store.get(id) or { continue }
				for dependency in dependency_ids(value) {
					key := server.dependency_key(dependency)
					if key != '' {
						keys << key
					}
				}
				for dependency in store.loader_dependencies[ownership_key(id)].ids {
					key := server.dependency_key(dependency)
					if key != '' {
						keys << key
					}
				}
			}
			return keys
		}
		audit_counts:         fn [store_ptr] [A]() map[string]ReferenceAuditCount {
			store := unsafe { &Store[A](store_ptr) }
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
	}
	server.mu.lock()
	server.types[typeof[A]().idx] = entry
	for _, path in server.paths {
		if path.type_idx == typeof[A]().idx {
			mut allocator := store.allocator
			allocator.claim(path.index)
		}
	}
	entries := server.types.values()
	server.mu.unlock()
	if previous.store_ptr != unsafe { nil } {
		previous.detach_dependencies()
	}
	for current in entries {
		current.refresh_dependencies()
	}
	server.refresh_pending_claims(typeof[A]().idx)
	server.reconcile_pending_dependencies()
}
