module asset

import sync.stdatomic

// Immutable GC-managed nodes are never reused, avoiding ABA reuse. Producers
// publish; the exclusive consumer detaches the whole list.
@[heap]
struct ReferenceDelta {
	refs &AssetReferences
	next voidptr
}

@[heap]
struct ReferenceQueue {
	head &stdatomic.AtomicVal[voidptr] = stdatomic.new_atomic(voidptr(0))
}

fn (queue &ReferenceQueue) push(refs &AssetReferences) {
	mut head := queue.head
	for {
		previous := head.load()
		node := &ReferenceDelta{refs, previous}
		if head.compare_and_swap(previous, voidptr(node)) {
			return
		}
	}
}

const reference_active = u64(1) << 63
const reference_mask = (u64(1) << 31) - 1

fn (refs &AssetReferences) snapshot() ReferenceAuditCount {
	mut state := refs.state
	bits := state.load()
	return ReferenceAuditCount{ actual: int(bits & reference_mask), explicit: int((bits >> 31) & reference_mask) }
}

fn (refs &AssetReferences) change(delta int, explicit bool) ! {
	mut state := refs.state
	for {
		old := state.load()
		if delta > 0 && old & reference_active == 0 {
			return error('asset: cannot retain a removed asset')
		}
		total := i64(old & reference_mask) + delta
		external := i64((old >> 31) & reference_mask) + if explicit { delta } else { 0 }
		if total < 0 || external < 0 || external > total || total > i64(reference_mask) {
			return error('asset: invalid ownership count')
		}
		next := (old & reference_active) | u64(total) | (u64(external) << 31)
		if state.compare_and_swap(old, next) {
			refs.queue.push(refs)
			return
		}
	}
}

fn (refs &AssetReferences) invalidate_if_unused() bool {
	mut state := refs.state
	// A concurrent acquisition that wins first defeats this CAS, even when
	// its queue publication is late. No acquisition can succeed afterwards.
	return state.compare_and_swap(reference_active, 0)
}

fn (refs &AssetReferences) invalidate() {
	mut state := refs.state
	for {
		old := state.load()
		if old & reference_active == 0 || state.compare_and_swap(old, old & ~reference_active) {
			return
		}
	}
}

fn (mut allocator IndexAllocator) is_active(index AssetIndex) bool {
	allocator.mu.lock()
	defer { allocator.mu.unlock() }
	return index.index in allocator.active && allocator.active[index.index] == index.generation
}

// Caller holds allocator.mu.
fn (mut allocator IndexAllocator) create_reference(index AssetIndex) {
	refs := &AssetReferences{
		id:     UntypedAssetId{ index: index }
		key:    'index:${index.to_bits()}'
		born:   allocator.frame
		queue:  allocator.queue
		domain: allocator.domain
	}
	allocator.records[index.index] = refs
	allocator.queue.push(refs)
}

fn (mut allocator IndexAllocator) reference(index AssetIndex) ?&AssetReferences {
	allocator.mu.lock()
	defer { allocator.mu.unlock() }
	if index.index !in allocator.active || allocator.active[index.index] != index.generation {
		return none
	}
	return allocator.records[index.index] or { none }
}

fn (mut allocator IndexAllocator) hold(index AssetIndex) ?&AssetReferences {
	refs := allocator.reference(index)?
	refs.change(1, false) or { return none }
	return refs
}

fn (mut store Store) track(id RawAssetId) &AssetReferences {
	key := id.key()
	if refs := store.pins[key] {
		return refs
	}
	refs := if id.is_uuid() {
		&AssetReferences{ id: store.untyped(id), key: key, born: store.lifetime_frame, queue: store.allocator.queue, domain: store.allocator.domain }
	} else {
		store.allocator.reference(id.index) or { panic('asset: inactive reservation') }
	}
	store.pins[key] = refs
	store.allocator.queue.push(refs)
	return refs
}

fn (mut store Store) sync_reservations() {
	mut allocator := store.allocator
	allocator.mu.lock()
	reserved := allocator.reserved.clone()
	allocator.reserved.clear()
	allocator.mu.unlock()
	for index in reserved {
		if allocator.is_active(index) {
			store.track(RawAssetId{ index: index })
		}
	}
}

fn (mut store Store) invalidate(id RawAssetId) {
	key := id.key()
	if refs := store.pins[key] {
		refs.invalidate()
	}
	store.pins.delete(key)
	store.candidates.delete(key)
	store.release_dependencies(id)
	store.release_loader_dependencies(id)
	store.dirty_dependencies.delete(key)
	if !id.is_uuid() {
		mut allocator := store.allocator
		allocator.release(id.index)
	}
	if !isnil(store.dependency_server) {
		mut server := store.dependency_server
		server.cancel_id(store.untyped(id))
	}
	store.queued << RawAssetEvent{.unused, id}
	store.queued << RawAssetEvent{.removed, id}
}

fn (mut store Store) apply_reference_deltas() {
	mut head := store.allocator.queue.head
	mut node := head.swap(voidptr(0))
	for node != unsafe { nil } {
		delta := unsafe { &ReferenceDelta(node) }
		refs := delta.refs
		mut state := refs.state
		if state.load() & reference_active != 0 {
			// Token separates a UUID's old queued release from a new lifetime.
			if current := store.pins[refs.key] {
				if current.token == refs.token {
					store.candidates[refs.key] = RawAssetId{ index: refs.id.index, uuid: refs.id.uuid }
				}
			}
		}
		node = delta.next
	}
}

// Only queued candidates are examined. New ids survive one complete tracking
// boundary; after grace expires a release can cascade in the same PreUpdate.
fn (mut store Store) collect() int {
	store.apply_reference_deltas()
	mut removed := 0
	for key, id in store.candidates.clone() {
		refs := store.pins[key] or {
			store.candidates.delete(key)
			continue
		}
		if refs.snapshot().actual != 0 {
			store.candidates.delete(key)
			continue
		}
		if store.lifetime_frame <= refs.born + 1 {
			continue
		}
		if !refs.invalidate_if_unused() {
			continue
		}
		if store.contains(id) {
			store.remove_raw(id)
		} else {
			store.invalidate(id)
		}
		removed++
	}
	return removed
}

fn (mut server ServerState) cancel_id(id UntypedAssetId) {
	server.mu.lock()
	defer { server.mu.unlock() }
	if id.uuid != '' {
		return
	}
	key := '${id.type_idx}:${id.index.to_bits()}'
	if path := server.index_paths[key] {
		if info := server.paths[path] {
			if info.index == id.index && info.type_idx == id.type_idx {
				server.paths.delete(path)
			}
		}
		server.index_paths.delete(key)
	}
}

// pin adds an explicit ownership claim through the registered asset store, failing for an unregistered type.
pub fn (server &AssetServer) pin[A](id AssetId[A]) ! {
	mut state := server.state
	state.mu.lock()
	entry := state.types[typeof[A]().idx] or {
		state.mu.unlock()
		return error('asset: unregistered asset type')
	}
	state.mu.unlock()
	entry.pin(id.untyped())!
}

// unpin releases an explicit pin through the registered asset store, failing for an unregistered type.
pub fn (server &AssetServer) unpin[A](id AssetId[A]) ! {
	mut state := server.state
	state.mu.lock()
	entry := state.types[typeof[A]().idx] or {
		state.mu.unlock()
		return error('asset: unregistered asset type')
	}
	state.mu.unlock()
	entry.unpin(id.untyped())!
}

// reserve allocates a handle before its value is inserted.
// An unfilled reservation has the same grace and ownership as load.
pub fn (mut assets Assets[A]) reserve() Handle[A] {
	mut store := assets.store
	return Handle[A]{
		id: AssetId[A]{
			index: store.reserve()
		}
	}
}

fn (mut store Store) reserve() AssetIndex {
	mut allocator := store.allocator
	index := allocator.reserve()
	store.track(RawAssetId{ index: index })
	return index
}

// try_insert inserts a value only if its indexed reservation is still active.
// Unlike manual insert, it cannot revive cancelled/recycled indexed handles.
pub fn (mut assets Assets[A]) try_insert(id AssetId[A], value A) ! {
	if !id.is_uuid() && !assets.store.allocator.is_active(id.index) {
		return error('asset: reservation is no longer alive')
	}
	assets.insert(id, value)
}
