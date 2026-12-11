module asset

import sync
import sync.stdatomic

// Storage and acquisition are exclusive owning-thread operations.
// StrongHandle release is thread-safe and queues a delta for PreUpdate.

@[heap]
struct AssetReferences {
	id     UntypedAssetId
	key    string
	token  u64 = next_asset_store_id()
	born   u64
	queue  &ReferenceQueue
	domain &sync.Mutex = sync.new_mutex()
	// One CAS word linearizes acquisition and automatic invalidation, and
	// gives audits a consistent total/explicit pair (31 bits per count).
	state &stdatomic.AtomicVal[u64] = stdatomic.new_atomic(reference_active)
mut:
	raw_pins int
}

// pin_raw adds an explicit ownership claim for an existing asset or active indexed reservation.
fn (mut s Store) pin_raw(id RawAssetId) ! {
	s.claim(id, true)!
	mut refs := s.pins[id.key()] or { return error('asset: missing ownership record') }
	refs.raw_pins++
}

fn (mut s Store) claim(id RawAssetId, explicit bool) ! {
	if !s.contains(id) && (id.is_uuid() || !s.allocator.is_active(id.index)) {
		return error('asset: cannot pin a missing asset')
	}
	refs := s.track(id)
	refs.change(1, explicit)!
}

// unpin_raw releases one explicit pin, reporting unbalanced releases for live assets.
// Removing an asset invalidates its claims, so unpinning a removed id is safe.
fn (mut s Store) unpin_raw(id RawAssetId) ! {
	if !s.contains(id) && (id.is_uuid() || !s.allocator.is_active(id.index)) {
		return
	}
	mut refs := s.pins[id.key()] or { return error('asset: unbalanced unpin') }
	if refs.raw_pins == 0 {
		return error('asset: unbalanced unpin')
	}
	refs.change(-1, true)!
	refs.raw_pins--
}

// V copies share a lease. Release is idempotent across aliases; retain makes
// a separate lease. There is no destructor: explicit owners must be released.
@[heap]
struct AssetLease {
	store    &Store
	id       RawAssetId
	refs     &AssetReferences
	explicit bool
	released &stdatomic.AtomicVal[bool] = stdatomic.new_atomic(false)
}

pub struct StrongHandle[A] {
pub:
	handle Handle[A]
mut:
	lease &AssetLease = unsafe { nil }
}

// retain_lease claims `id` and returns the lease that releases the claim.
fn (mut s Store) retain_lease(id RawAssetId, explicit bool) !&AssetLease {
	s.claim(id, explicit)!
	refs := s.pins[id.key()] or { return error('asset: missing ownership record') }
	return &AssetLease{
		store:    s
		id:       id
		refs:     refs
		explicit: explicit
	}
}

// retain acquires a strong ownership lease that must be explicitly released.
pub fn (mut a Assets[A]) retain(handle Handle[A]) !StrongHandle[A] {
	mut s := a.store
	return StrongHandle[A]{
		handle: handle
		lease:  s.retain_lease(RawAssetId{handle.id.index, handle.id.uuid}, true)!
	}
}

// retain acquires an independent explicit lease, failing if this owner has already been released.
pub fn (h StrongHandle[A]) retain() !StrongHandle[A] {
	return StrongHandle[A]{
		handle: h.handle
		lease:  h.lease.retain()!
	}
}

fn (lease &AssetLease) retain() !&AssetLease {
	if isnil(lease) {
		return error('asset: cannot retain a released owner')
	}
	domain := lease.refs.domain
	if !isnil(domain) {
		domain.lock()
		defer { domain.unlock() }
	}
	mut released := lease.released
	if released.load() {
		return error('asset: cannot retain a released owner')
	}
	lease.refs.change(1, true)!
	return &AssetLease{
		store:    lease.store
		id:       lease.id
		refs:     lease.refs
		explicit: true
	}
}

// release relinquishes this lease once; repeated calls and copied aliases do not release it again.
pub fn (h StrongHandle[A]) release() ! {
	h.lease.release()!
}

fn (lease &AssetLease) release() ! {
	if isnil(lease) {
		return
	}
	domain := lease.refs.domain
	if lease.explicit && !isnil(domain) {
		domain.lock()
		defer { domain.unlock() }
	}
	mut released := lease.released
	if !released.compare_and_swap(false, true) {
		return
	}
	lease.refs.change(-1, lease.explicit)!
}

// pin adds an explicit ownership claim in the underlying store.
pub fn (mut a Assets[A]) pin(id AssetId[A]) ! {
	mut s := a.store
	s.pin_raw(RawAssetId{id.index, id.uuid})!
}

// unpin releases one explicit pin in the underlying store.
pub fn (mut a Assets[A]) unpin(id AssetId[A]) ! {
	mut s := a.store
	s.unpin_raw(RawAssetId{id.index, id.uuid})!
}

// reference_count returns the underlying store's effective ownership count for the id, or zero if the id has no tracked claims.
pub fn (a &Assets[A]) reference_count(id AssetId[A]) int {
	refs := a.store.pins[RawAssetId{id.index, id.uuid}.key()] or { return 0 }
	return refs.snapshot().actual
}
