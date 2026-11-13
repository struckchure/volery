// Module asset is Bevy's `bevy_asset`: typed asset storage (`Assets[A]`),
// handles that are plain ids (D11), an `AssetServer` that loads files on
// the IO task pool with blocking loaders (D12), `.meta` settings, embedded
// assets and polling hot reload.
module asset

import sync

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
	mu    &sync.Mutex = sync.new_mutex()
	next  u32
	freed []AssetIndex
}

// reserve returns a fresh or recycled index.
pub fn (mut a IndexAllocator) reserve() AssetIndex {
	a.mu.lock()
	defer {
		a.mu.unlock()
	}
	if a.freed.len > 0 {
		f := a.freed.pop()
		return AssetIndex{f.generation + 1, f.index}
	}
	i := a.next
	a.next++
	return AssetIndex{0, i}
}

// release returns an index for reuse.
pub fn (mut a IndexAllocator) release(i AssetIndex) {
	a.mu.lock()
	a.freed << i
	a.mu.unlock()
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

struct Entry[A] {
mut:
	generation u32
	present    bool
	value      A
}

// Store holds the assets of one type. `Assets[A]` (the resource) and the
// server share it through a pointer, so the server inserts loaded assets
// without looking the resource up by type.
@[heap]
pub struct Store[A] {
mut:
	entries   []Entry[A]
	by_uuid   map[string]A
	allocator &IndexAllocator = &IndexAllocator{}
	queued    []AssetEvent[A]
	count     int
}

// add stores a new asset and returns its handle.
pub fn (mut s Store[A]) add(value A) Handle[A] {
	mut alloc := s.allocator
	i := alloc.reserve()
	s.insert_at(i, value)
	return Handle[A]{AssetId[A]{
		index: i
	}}
}

fn (mut s Store[A]) insert_at(i AssetIndex, value A) {
	for s.entries.len <= int(i.index) {
		s.entries << Entry[A]{}
	}
	existed := s.entries[i.index].present && s.entries[i.index].generation == i.generation
	s.entries[i.index] = Entry[A]{
		generation: i.generation
		present:    true
		value:      value
	}
	id := AssetId[A]{
		index: i
	}
	if existed {
		s.queued << AssetEvent[A]{.modified, id}
	} else {
		s.count++
		s.queued << AssetEvent[A]{.added, id}
	}
}

// insert stores `value` under `id`, replacing any asset there.
pub fn (mut s Store[A]) insert(id AssetId[A], value A) {
	if id.is_uuid() {
		existed := id.uuid in s.by_uuid
		s.by_uuid[id.uuid] = value
		if !existed {
			s.count++
		}
		s.queued << AssetEvent[A]{if existed { .modified } else { .added }, id}
		return
	}
	s.insert_at(id.index, value)
}

// get returns an asset.
pub fn (s &Store[A]) get(id AssetId[A]) ?&A {
	if id.is_uuid() {
		if id.uuid in s.by_uuid {
			return unsafe { &s.by_uuid[id.uuid] }
		}
		return none
	}
	if int(id.index.index) >= s.entries.len {
		return none
	}
	e := unsafe { &s.entries[id.index.index] }
	if e.generation != id.index.generation || !e.present {
		return none
	}
	return &e.value
}

// get_handle returns the asset of a handle.
pub fn (s &Store[A]) get_handle(h Handle[A]) ?&A {
	return s.get(h.id)
}

// get_mut returns an asset for changing and queues `Modified` (Bevy's
// `AssetMut`, which queues it when written through).
pub fn (mut s Store[A]) get_mut(id AssetId[A]) ?&A {
	p := s.get(id)?
	s.queued << AssetEvent[A]{.modified, id}
	return p
}

// get_mut_untracked returns an asset for changing without an event.
pub fn (mut s Store[A]) get_mut_untracked(id AssetId[A]) ?&A {
	return s.get(id)
}

// contains reports whether an asset exists.
pub fn (s &Store[A]) contains(id AssetId[A]) bool {
	return s.get(id) != none
}

// remove removes an asset now and returns it; `Unused` then `Removed` are
// queued (Bevy's `Assets::remove`).
pub fn (mut s Store[A]) remove(id AssetId[A]) ?A {
	p := s.get(id)?
	v := *p
	if id.is_uuid() {
		s.by_uuid.delete(id.uuid)
	} else {
		s.entries[id.index.index].present = false
		mut alloc := s.allocator
		alloc.release(id.index)
	}
	s.count--
	s.queued << AssetEvent[A]{.unused, id}
	s.queued << AssetEvent[A]{.removed, id}
	return v
}

// len returns the number of assets.
pub fn (s &Store[A]) len() int {
	return s.count
}

// is_empty reports whether there are no assets.
pub fn (s &Store[A]) is_empty() bool {
	return s.count == 0
}

// ids returns the ids of the indexed assets.
pub fn (s &Store[A]) ids() []AssetId[A] {
	mut out := []AssetId[A]{}
	for i, e in s.entries {
		if e.present {
			out << AssetId[A]{
				index: AssetIndex{e.generation, u32(i)}
			}
		}
	}
	for u, _ in s.by_uuid {
		out << AssetId[A]{
			uuid: u
		}
	}
	return out
}

// take_events returns and clears the queued events.
pub fn (mut s Store[A]) take_events() []AssetEvent[A] {
	ev := s.queued.clone()
	s.queued.clear()
	return ev
}

// Assets is the resource giving access to the assets of type `A` (Bevy's
// `Assets<A>`); it shares its `Store` with the server.
pub struct Assets[A] {
pub mut:
	store &Store[A] = unsafe { nil }
}

// Assets.new returns empty storage for `A`.
pub fn Assets.new[A]() Assets[A] {
	return Assets[A]{
		store: &Store[A]{}
	}
}

// add stores a new asset and returns its handle.
pub fn (mut a Assets[A]) add(value A) Handle[A] {
	mut s := a.store
	return s.add(value)
}

// insert stores `value` under `id`.
pub fn (mut a Assets[A]) insert(id AssetId[A], value A) {
	mut s := a.store
	s.insert(id, value)
}

// get returns an asset.
pub fn (a &Assets[A]) get(id AssetId[A]) ?&A {
	return a.store.get(id)
}

// get_handle returns the asset of a handle.
pub fn (a &Assets[A]) get_handle(h Handle[A]) ?&A {
	return a.store.get(h.id)
}

// get_mut returns an asset for changing and queues `Modified`.
pub fn (mut a Assets[A]) get_mut(id AssetId[A]) ?&A {
	mut s := a.store
	return s.get_mut(id)
}

// get_mut_untracked returns an asset for changing without an event.
pub fn (mut a Assets[A]) get_mut_untracked(id AssetId[A]) ?&A {
	return a.store.get(id)
}

// contains reports whether an asset exists.
pub fn (a &Assets[A]) contains(id AssetId[A]) bool {
	return a.store.contains(id)
}

// remove removes an asset now.
pub fn (mut a Assets[A]) remove(id AssetId[A]) ?A {
	mut s := a.store
	return s.remove(id)
}

// len returns the number of assets.
pub fn (a &Assets[A]) len() int {
	return a.store.len()
}

// is_empty reports whether there are no assets.
pub fn (a &Assets[A]) is_empty() bool {
	return a.store.is_empty()
}

// ids returns every asset id.
pub fn (a &Assets[A]) ids() []AssetId[A] {
	return a.store.ids()
}
