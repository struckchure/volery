@[has_globals]
module asset

import sync.stdatomic

__global volery_asset_store_id u64

fn next_asset_store_id() u64 {
	return stdatomic.add_u64(&volery_asset_store_id, 1)
}

// revision returns the storage/id-scoped revision, or none if the asset is absent.
// Writable access conservatively advances the revision.
fn (store &Store) revision(id RawAssetId) ?u64 {
	if !store.contains(id) {
		return none
	}
	if id.is_uuid() {
		return store.uuid_revisions[id.uuid]
	}
	return store.entries[id.index.index].revision
}

fn (mut store Store) mark_revision(id RawAssetId) {
	store.next_revision++
	if id.is_uuid() {
		store.uuid_revisions[id.uuid] = store.next_revision
	} else {
		store.entries[id.index.index].revision = store.next_revision
	}
}

// revision returns the underlying store's revision for the id, or none if the asset is absent.
pub fn (assets &Assets[A]) revision(id AssetId[A]) ?u64 {
	return assets.store.revision(RawAssetId{id.index, id.uuid})
}

// cache_key identifies an asset id within its type and storage instance.
// Pair with revision to distinguish ids across types and replacement stores.
pub fn (assets &Assets[A]) cache_key(id AssetId[A]) string {
	return '${assets.store.cache_identity}:${assets.store.type_idx}:${RawAssetId{id.index, id.uuid}.key()}'
}
