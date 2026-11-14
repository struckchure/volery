module asset

import sync
import sync.stdatomic

// Storage and acquisition are exclusive owning-thread operations.
// StrongHandle release is thread-safe and queues a delta for PreUpdate.
fn ownership_key[A](id AssetId[A]) string {
	if id.is_uuid() {
		return 'uuid:${id.uuid}'
	}
	return 'index:${id.index.to_bits()}'
}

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

// pin adds an explicit ownership claim for an existing asset or active indexed reservation.
pub fn (mut s Store[A]) pin(id AssetId[A]) ! {
	s.claim(id, true)!
	mut refs := s.pins[ownership_key(id)]
	refs.raw_pins++
}

fn (mut s Store[A]) claim(id AssetId[A], explicit bool) ! {
	if !s.contains(id) && (id.is_uuid() || !s.allocator.is_active(id.index)) {
		return error('asset: cannot pin a missing asset')
	}
	refs := s.track(id)
	refs.change(1, explicit)!
}

// unpin releases one explicit pin, reporting unbalanced releases for live assets.
// Removing an asset invalidates its claims, so unpinning a removed id is safe.
pub fn (mut s Store[A]) unpin(id AssetId[A]) ! {
	if !s.contains(id) && (id.is_uuid() || !s.allocator.is_active(id.index)) {
		return
	}
	key := ownership_key(id)
	mut refs := s.pins[key] or { return error('asset: unbalanced unpin') }
	if refs.raw_pins == 0 {
		return error('asset: unbalanced unpin')
	}
	refs.change(-1, true)!
	refs.raw_pins--
}

// reference_count returns the effective ownership count, or zero if the id has no tracked claims.
pub fn (s &Store[A]) reference_count(id AssetId[A]) int {
	refs := s.pins[ownership_key(id)] or { return 0 }
	return refs.snapshot().actual
}

// V copies share a lease. Release is idempotent across aliases; retain makes
// a separate lease. There is no destructor: explicit owners must be released.
@[heap]
struct AssetLease[A] {
	store    &Store[A]
	id       AssetId[A]
	refs     &AssetReferences
	explicit bool
	released &stdatomic.AtomicVal[bool] = stdatomic.new_atomic(false)
}

pub struct StrongHandle[A] {
pub:
	handle Handle[A]
mut:
	lease &AssetLease[A] = unsafe { nil }
}

// retain acquires a strong ownership lease that must be explicitly released.
pub fn (mut a Assets[A]) retain(handle Handle[A]) !StrongHandle[A] {
	return a.retain_claim(handle, true)
}

fn (mut a Assets[A]) retain_claim(handle Handle[A], explicit bool) !StrongHandle[A] {
	mut s := a.store
	s.claim(handle.id, explicit)!
	return StrongHandle[A]{
		handle: handle
		lease:  &AssetLease[A]{
			store:    s
			id:       handle.id
			refs:     s.pins[ownership_key(handle.id)]
			explicit: explicit
		}
	}
}

// retain acquires an independent explicit lease, failing if this owner has already been released.
pub fn (h StrongHandle[A]) retain() !StrongHandle[A] {
	if isnil(h.lease) {
		return error('asset: cannot retain a released owner')
	}
	domain := h.lease.refs.domain
	if !isnil(domain) {
		domain.lock()
		defer { domain.unlock() }
	}
	mut released := h.lease.released
	if released.load() {
		return error('asset: cannot retain a released owner')
	}
	h.lease.refs.change(1, true)!
	return StrongHandle[A]{
		handle: h.handle
		lease:  &AssetLease[A]{
			store:    h.lease.store
			id:       h.lease.id
			refs:     h.lease.refs
			explicit: true
		}
	}
}

// release relinquishes this lease once; repeated calls and copied aliases do not release it again.
pub fn (h StrongHandle[A]) release() ! {
	if isnil(h.lease) {
		return
	}
	lease := h.lease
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
	s.pin(id)!
}

// unpin releases one explicit pin in the underlying store.
pub fn (mut a Assets[A]) unpin(id AssetId[A]) ! {
	mut s := a.store
	s.unpin(id)!
}

// reference_count returns the underlying store's effective ownership count for the id.
pub fn (a &Assets[A]) reference_count(id AssetId[A]) int {
	return a.store.reference_count(id)
}
