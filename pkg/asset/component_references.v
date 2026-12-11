module asset

import volery.pkg.ecs

// component_reference marks `Handle` as ComponentReference; it is never called.
pub fn (_ Handle[A]) component_reference() {}

// component_claim acquires an ECS ownership claim for this handle.
// Pending reservations participate, not just inserted values.
pub fn (h Handle[A]) component_claim(mut world ecs.DeferredWorld) ?ecs.ComponentClaim {
	if h.id.uuid == '' && h.id.index.to_bits() == 0 {
		return none
	}
	if !world.contains_resource[Assets[A]]() {
		return unresolved_component_claim(typeof[A]().idx)
	}
	mut store := world.resource[Assets[A]]().store
	return store.component_claim(RawAssetId{h.id.index, h.id.uuid})
}

fn (mut store Store) component_claim(id RawAssetId) ecs.ComponentClaim {
	if !store.source_available {
		return unresolved_component_claim(store.type_idx)
	}
	lease := store.retain_lease(id, false) or { return unresolved_component_claim(store.type_idx) }
	return lease_claim(lease)
}

// lease_claim is the ECS claim that releases `lease`.
fn lease_claim(lease &AssetLease) ecs.ComponentClaim {
	return ecs.ComponentClaim{
		source_type: lease.store.type_idx
		release_fn:  release_lease
		data:        lease
	}
}

// release_lease is `lease_claim`'s release function; `data` is the
// claim's `&AssetLease`.
fn release_lease(data voidptr) {
	lease := unsafe { &AssetLease(data) }
	lease.release() or { panic(err) }
}

fn unresolved_component_claim(type_idx int) ecs.ComponentClaim {
	return ecs.ComponentClaim{
		source_type: type_idx
	}
}

// reference_source_type returns the asset type tracked by this resource's ownership claims.
pub fn (assets Assets[A]) reference_source_type() int {
	return typeof[A]().idx
}

// reference_source marks `Assets` as ComponentReferenceSource; it is never called.
pub fn (_ Assets[A]) reference_source() {}

// reference_source_changed marks this store available and binds it to the world's asset server, if present.
pub fn (assets Assets[A]) reference_source_changed(mut world ecs.DeferredWorld) {
	mut store := assets.store
	store.source_changed(mut world)
}

fn (mut store Store) source_changed(mut world ecs.DeferredWorld) {
	store.source_available = true
	if world.contains_resource[AssetServer]() {
		mut server := world.resource[AssetServer]().state
		bind_store(mut server, store)
	}
}

// reference_source_removal marks `Assets` as ComponentReferenceSourceRemoval; it is never called.
pub fn (_ Assets[A]) reference_source_removal() {}

// reference_source_removed marks this store unavailable and unbinds it from the world's asset server, if present.
pub fn (assets Assets[A]) reference_source_removed(mut world ecs.DeferredWorld) {
	mut store := assets.store
	store.source_removed(mut world)
}

fn (mut store Store) source_removed(mut world ecs.DeferredWorld) {
	store.source_available = false
	if world.contains_resource[AssetServer]() {
		mut server := world.resource[AssetServer]().state
		unbind_store(mut server, store)
	}
}
