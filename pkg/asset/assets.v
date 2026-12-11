// Module asset is Bevy's `bevy_asset`: typed asset storage (`Assets[A]`),
// handles that are plain ids (D11), an `AssetServer` that loads files on
// the IO task pool with blocking loaders (D12), `.meta` settings, embedded
// assets and polling hot reload.
module asset

import sync
import volery.pkg.ecs

// AssetIndex is a generational index into an asset type's storage.
pub struct AssetIndex {
pub:
	generation u32
	index      u32
}

// to_bits packs the index as Bevy does (`generation << 32 | index`).
pub fn (i AssetIndex) to_bits() u64 {
	return (u64(i.generation) << 32) | u64(i.index)
}

// AssetId identifies an asset of type `A`: an index, or a UUID for assets
// referenced by constant ids (Bevy's `AssetId`).
pub struct AssetId[A] {
pub:
	index AssetIndex
	uuid  string
}

// is_uuid reports whether the id is a UUID.
pub fn (id AssetId[A]) is_uuid() bool {
	return id.uuid != ''
}

// untyped erases the asset type.
pub fn (id AssetId[A]) untyped() UntypedAssetId {
	return UntypedAssetId{
		type_idx: typeof[A]().idx
		index:    id.index
		uuid:     id.uuid
	}
}

// UntypedAssetId is an id with its asset type as a value.
pub struct UntypedAssetId {
pub:
	type_idx int
	index    AssetIndex
	uuid     string
}

// Handle refers to an asset of type `A` (Bevy's `Handle`). It is a plain
// id: copying it is free and does not keep the asset alive by itself.
pub struct Handle[A] {
pub:
	id AssetId[A]
}

// handle_from_uuid returns a UUID handle (Bevy's `uuid_handle!`).
pub fn handle_from_uuid[A](uuid string) Handle[A] {
	return Handle[A]{AssetId[A]{
		uuid: uuid
	}}
}

// IndexAllocator hands out asset indices, reusing freed ones with a new
// generation; any thread may reserve (Bevy's `AssetIndexAllocator`).
@[heap]
pub struct IndexAllocator {
mut:
	mu       &sync.Mutex = sync.new_mutex()
	next     u32         = 1 // Index zero is the invalid/default handle.
	freed    []AssetIndex
	active   map[u32]u32
	reserved []AssetIndex
	records  map[u32]&AssetReferences
	queue    &ReferenceQueue = &ReferenceQueue{}
	frame    u64
	domain   &sync.Mutex = sync.new_mutex()
}

// reserve returns a fresh or recycled index.
pub fn (mut a IndexAllocator) reserve() AssetIndex {
	a.mu.lock()
	defer {
		a.mu.unlock()
	}
	if a.freed.len > 0 {
		f := a.freed.pop()
		i := AssetIndex{f.generation + 1, f.index}
		a.active[i.index] = i.generation
		a.reserved << i
		a.create_reference(i)
		return i
	}
	i := a.next
	a.next++
	a.active[i] = 0
	a.reserved << AssetIndex{0, i}
	a.create_reference(AssetIndex{0, i})
	return AssetIndex{0, i}
}

// release returns an index for reuse.
pub fn (mut a IndexAllocator) release(i AssetIndex) {
	a.mu.lock()
	if i.index !in a.active || a.active[i.index] != i.generation {
		a.mu.unlock()
		return
	}
	a.active.delete(i.index)
	if refs := a.records[i.index] {
		refs.invalidate()
	}
	a.records.delete(i.index)
	a.freed << i
	a.mu.unlock()
}

// Explicit insertion removes an index from the reusable pool.
fn (mut a IndexAllocator) claim(i AssetIndex) {
	a.mu.lock()
	defer { a.mu.unlock() }
	a.freed = a.freed.filter(it.index != i.index)
	if i.index !in a.active || a.active[i.index] != i.generation {
		a.create_reference(i)
		a.reserved << i
	}
	a.active[i.index] = i.generation
	if i.index >= a.next {
		assert i.index < u32(0xffff_ffff), 'asset index exceeds allocator capacity'
		a.next = i.index + 1
	}
}

// AssetEventKind is the kind of an `AssetEvent` (Bevy's variants).
pub enum AssetEventKind {
	added
	modified
	removed
	unused
	loaded_with_dependencies
}

// AssetEvent reports a change to an asset of type `A` (Bevy's message).
pub struct AssetEvent[A] {
pub:
	kind AssetEventKind
	id   AssetId[A]
}

// RawAssetId is an asset id without its type. It has the fields of
// `AssetId[A]` in the same order, so an array of one is an array of the other.
struct RawAssetId {
	index AssetIndex
	uuid  string
}

fn (id RawAssetId) is_uuid() bool {
	return id.uuid != ''
}

// key names the id in the store's ownership maps.
fn (id RawAssetId) key() string {
	if id.uuid != '' {
		return 'uuid:${id.uuid}'
	}
	return 'index:${id.index.to_bits()}'
}

// RawAssetEvent is `AssetEvent[A]` without its type (same layout).
struct RawAssetEvent {
	kind AssetEventKind
	id   RawAssetId
}

// EntrySlot is the bookkeeping of one indexed slot; the value lives in the
// store's value buffer at the same index.
struct EntrySlot {
mut:
	generation u32
	present    bool
	revision   u64
}

// Store holds the assets of one type without knowing the type: values are
// `elem_size` bytes each in one buffer, and the only typed work (finding the
// asset handles inside a value) is the `dependency_ids_fn` of its descriptor.
// `Assets[A]` (the resource) and the server share it through a pointer, so
// the server inserts loaded assets without looking the resource up by type.
// The typed API is `Assets[A]`, a thin shim that casts.
@[heap]
pub struct Store {
mut:
	type_idx            int
	elem_size           int
	dependency_ids_fn   fn (value voidptr) []UntypedAssetId = unsafe { nil }
	entries             []EntrySlot
	values              &u8 = unsafe { nil }
	capacity            int
	by_uuid             map[string]voidptr
	allocator           &IndexAllocator = &IndexAllocator{}
	queued              []RawAssetEvent
	count               int
	uuid_revisions      map[string]u64
	pins                map[string]&AssetReferences
	dependency_server   &ServerState = unsafe { nil }
	dependencies        map[string][]ecs.ComponentClaim
	loader_dependencies map[string]LoaderDependencies
	dirty_dependencies  map[string]RawAssetId
	cache_identity      u64 = next_asset_store_id()
	next_revision       u64
	candidates          map[string]RawAssetId
	lifetime_frame      u64
	source_available    bool = true
}

// new_store returns an empty store for values of `elem_size` bytes of the
// asset type `type_idx`.
fn new_store(type_idx int, elem_size int, dependency_ids_fn fn (value voidptr) []UntypedAssetId) &Store {
	return &Store{
		type_idx:          type_idx
		elem_size:         if elem_size > 0 { elem_size } else { 1 }
		dependency_ids_fn: dependency_ids_fn
	}
}

fn (s &Store) untyped(id RawAssetId) UntypedAssetId {
	return UntypedAssetId{
		type_idx: s.type_idx
		index:    id.index
		uuid:     id.uuid
	}
}

// slot is the address of the value at `index` (which must be below entries.len).
@[inline]
fn (s &Store) slot(index u32) voidptr {
	return unsafe { s.values + int(index) * s.elem_size }
}

// grow makes room for `len` slots. The buffer is scanned memory from the
// heap (not a scoped arena), so pointers inside the values keep their
// targets alive, as the fields of a typed array would.
fn (mut s Store) grow(len int) {
	if len > s.capacity {
		mut capacity := if s.capacity < 8 { 8 } else { s.capacity * 2 }
		for capacity < len {
			capacity *= 2
		}
		values := unsafe { vcalloc_heap(capacity * s.elem_size) }
		if s.capacity > 0 {
			unsafe { vmemcpy(values, s.values, s.capacity * s.elem_size) }
		}
		s.values = values
		s.capacity = capacity
	}
	for s.entries.len < len {
		s.entries << EntrySlot{}
	}
}

// value_ptr returns the address of a present asset, or nil. An indexed id is
// a direct index into the buffer.
fn (s &Store) value_ptr(id RawAssetId) voidptr {
	if id.uuid != '' {
		return s.by_uuid[id.uuid] or { unsafe { nil } }
	}
	if int(id.index.index) >= s.entries.len {
		return unsafe { nil }
	}
	e := unsafe { &s.entries[id.index.index] }
	if e.generation != id.index.generation || !e.present {
		return unsafe { nil }
	}
	return s.slot(id.index.index)
}

// add_raw stores a copy of the value at `value` under a new index.
fn (mut s Store) add_raw(value voidptr) AssetIndex {
	mut alloc := s.allocator
	i := alloc.reserve()
	s.insert_at(i, value)
	return i
}

fn (mut s Store) insert_at(i AssetIndex, value voidptr) {
	assert i.index != 0, 'asset: index zero is an invalid handle'
	s.grow(int(i.index) + 1)
	if s.entries[i.index].present && s.entries[i.index].generation != i.generation {
		old := RawAssetId{
			index: AssetIndex{s.entries[i.index].generation, i.index}
		}
		s.invalidate(old)
		s.count--
	}
	existed := s.entries[i.index].present && s.entries[i.index].generation == i.generation
	s.next_revision++
	s.entries[i.index] = EntrySlot{
		generation: i.generation
		present:    true
		revision:   s.next_revision
	}
	dst := s.slot(i.index)
	unsafe { vmemcpy(dst, value, s.elem_size) }
	id := RawAssetId{
		index: i
	}
	s.release_loader_dependencies(id)
	s.track(id)
	s.update_dependencies(id, dst)
	if existed {
		s.queued << RawAssetEvent{.modified, id}
	} else {
		s.count++
		s.queued << RawAssetEvent{.added, id}
	}
}

// insert_raw stores a copy of the value at `value` under `id`, replacing any
// asset there.
fn (mut s Store) insert_raw(id RawAssetId, value voidptr) {
	if id.is_uuid() {
		existed := id.uuid in s.by_uuid
		mut dst := s.by_uuid[id.uuid] or { unsafe { nil } }
		if dst == unsafe { nil } {
			dst = unsafe { vcalloc_heap(s.elem_size) }
			s.by_uuid[id.uuid] = dst
		}
		unsafe { vmemcpy(dst, value, s.elem_size) }
		s.next_revision++
		s.uuid_revisions[id.uuid] = s.next_revision
		if !existed {
			s.count++
		}
		s.release_loader_dependencies(id)
		s.track(id)
		s.update_dependencies(id, dst)
		s.queued << RawAssetEvent{if existed { .modified } else { .added }, id}
		return
	}
	mut allocator := s.allocator
	allocator.claim(id.index)
	s.insert_at(id.index, value)
}

// get_mut_raw returns a present asset for changing, or nil. `tracked` queues
// `Modified` (Bevy's `AssetMut`, which queues it when written through).
fn (mut s Store) get_mut_raw(id RawAssetId, tracked bool) voidptr {
	p := s.value_ptr(id)
	if p == unsafe { nil } {
		return p
	}
	s.mark_revision(id)
	s.dirty_dependencies[id.key()] = id
	if tracked {
		s.queued << RawAssetEvent{.modified, id}
	}
	return p
}

fn (s &Store) contains(id RawAssetId) bool {
	return s.value_ptr(id) != unsafe { nil }
}

// remove_raw removes an asset now (the caller has copied it out if it wants
// it); `Unused` then `Removed` are queued (Bevy's `Assets::remove`).
fn (mut s Store) remove_raw(id RawAssetId) bool {
	if !s.contains(id) {
		if !id.is_uuid() && s.allocator.is_active(id.index) {
			s.invalidate(id)
		}
		return false
	}
	if id.is_uuid() {
		s.by_uuid.delete(id.uuid)
		s.uuid_revisions.delete(id.uuid)
	} else {
		// Do not keep removed payloads rooted until the slot is recycled.
		s.entries[id.index.index] = EntrySlot{
			generation: id.index.generation
		}
		unsafe { vmemset(s.slot(id.index.index), 0, s.elem_size) }
	}
	s.invalidate(id)
	s.count--
	return true
}

// len returns the number of assets.
pub fn (s &Store) len() int {
	return s.count
}

// is_empty reports whether there are no assets.
pub fn (s &Store) is_empty() bool {
	return s.count == 0
}

fn (s &Store) raw_ids() []RawAssetId {
	mut out := []RawAssetId{}
	for i, e in s.entries {
		if e.present {
			out << RawAssetId{
				index: AssetIndex{e.generation, u32(i)}
			}
		}
	}
	for u, _ in s.by_uuid {
		out << RawAssetId{
			uuid: u
		}
	}
	return out
}

// take_events returns and clears the queued events.
fn (mut s Store) take_events() []RawAssetEvent {
	ev := s.queued.clone()
	s.queued.clear()
	return ev
}

// Assets is the resource giving access to the assets of type `A` (Bevy's
// `Assets<A>`); it shares its `Store` with the server. Its methods cast and
// call the untyped store.
pub struct Assets[A] {
pub mut:
	store &Store = unsafe { nil }
mut:
	// event_type is never used. It names `AssetEvent[A]` here, in its own
	// module, before other modules name it. When `A` is generic itself
	// (`pbr.ExtendedMaterial[B, E]` with a `main` extension) and the first
	// use is render's `asset.AssetEvent[A]`, V 9b07bd5 with patch X still
	// emits C code for the short spelling without declaring its type
	// (examples/shader/extended_material, 3d/decal, 3d/mirror).
	event_type []AssetEvent[A]
}

// Assets.new returns empty storage for `A`.
pub fn Assets.new[A]() Assets[A] {
	return Assets[A]{
		store: new_store(typeof[A]().idx, int(sizeof(A)), dependency_ids_of[A])
	}
}

// add stores a new asset and returns its handle.
pub fn (mut a Assets[A]) add(value A) Handle[A] {
	mut s := a.store
	return Handle[A]{AssetId[A]{
		index: s.add_raw(&value)
	}}
}

// insert stores `value` under `id`, replacing any asset there.
pub fn (mut a Assets[A]) insert(id AssetId[A], value A) {
	mut s := a.store
	s.insert_raw(RawAssetId{id.index, id.uuid}, &value)
}

// get returns an asset.
pub fn (a &Assets[A]) get(id AssetId[A]) ?&A {
	p := a.store.value_ptr(RawAssetId{id.index, id.uuid})
	if p == unsafe { nil } {
		return none
	}
	return unsafe { &A(p) }
}

// get_handle returns the asset of a handle.
pub fn (a &Assets[A]) get_handle(h Handle[A]) ?&A {
	return a.get(h.id)
}

// get_mut returns an asset for changing and queues `Modified` (Bevy's
// `AssetMut`, which queues it when written through).
pub fn (mut a Assets[A]) get_mut(id AssetId[A]) ?&A {
	mut s := a.store
	p := s.get_mut_raw(RawAssetId{id.index, id.uuid}, true)
	if p == unsafe { nil } {
		return none
	}
	return unsafe { &A(p) }
}

// get_mut_untracked returns an asset for changing without an event.
pub fn (mut a Assets[A]) get_mut_untracked(id AssetId[A]) ?&A {
	mut s := a.store
	p := s.get_mut_raw(RawAssetId{id.index, id.uuid}, false)
	if p == unsafe { nil } {
		return none
	}
	return unsafe { &A(p) }
}

// contains reports whether an asset exists.
pub fn (a &Assets[A]) contains(id AssetId[A]) bool {
	return a.store.contains(RawAssetId{id.index, id.uuid})
}

// remove removes an asset now and returns it; `Unused` then `Removed` are
// queued (Bevy's `Assets::remove`).
pub fn (mut a Assets[A]) remove(id AssetId[A]) ?A {
	mut s := a.store
	raw := RawAssetId{id.index, id.uuid}
	p := s.value_ptr(raw)
	if p == unsafe { nil } {
		s.remove_raw(raw)
		return none
	}
	v := unsafe { *&A(p) }
	s.remove_raw(raw)
	return v
}

// len returns the number of assets.
pub fn (a &Assets[A]) len() int {
	return a.store.count
}

// is_empty reports whether there are no assets.
pub fn (a &Assets[A]) is_empty() bool {
	return a.store.count == 0
}

// ids returns every asset id.
pub fn (a &Assets[A]) ids() []AssetId[A] {
	ids := a.store.raw_ids()
	// RawAssetId and AssetId[A] have the same fields.
	return unsafe { *(&[]AssetId[A](&ids)) }
}
