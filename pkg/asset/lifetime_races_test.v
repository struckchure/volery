module asset

import volery.pkg.app

struct RaceValue {
	value int
}

struct RaceParent {
	child Handle[RaceValue]
}

struct RaceComponent {
	handle Handle[RaceValue]
}

fn race_app() &app.App {
	mut application := app.App.new()
	application.add_plugins(AssetPlugin{})
	init_asset[RaceValue](mut application)
	init_asset[RaceParent](mut application)
	return application
}

fn race_parent(mut state ServerState) u64 {
	state.reserve_path('parent', typeof[RaceParent]().idx)
	state.mu.lock()
	state.next_request++
	mut info := state.paths['parent']
	info.request = state.next_request
	state.paths['parent'] = info
	state.jobs['parent'] = info.request
	state.mu.unlock()
	return info.request
}

fn test_acquisition_cas_prevents_collection_before_queue_publication() {
	mut application := race_app()
	world := application.world()
	mut values := Assets[RaceValue]{ store: world.resource[Assets[RaceValue]]().store }
	handle := values.add(RaceValue{})
	application.update()
	mut store := values.store
	store.lifetime_frame++
	store.apply_reference_deltas()
	refs := store.pins[RawAssetId{handle.id.index, handle.id.uuid}.key()] or { panic('missing ownership record') }
	mut state := refs.state
	// Exact publication gap: retain won its CAS, but has not linked its node.
	assert state.compare_and_swap(reference_active, reference_active | 1 | (u64(1) << 31))
	assert store.collect() == 0
	assert values.contains(handle.id)
	refs.queue.push(refs)
	refs.change(-1, true)!
	assert store.collect() == 1
	assert !values.contains(handle.id)
	if _ := refs.change(1, true) {
		assert false, 'cannot acquire across automatic invalidation'
	}
}

fn test_loader_hold_after_reconciliation_drain_protects_mature_child() {
	mut application := race_app()
	world := application.world()
	mut values := Assets[RaceValue]{ store: world.resource[Assets[RaceValue]]().store }
	mut state := world.resource[AssetServer]().state
	request := race_parent(mut state)
	child_index := state.reserve_path('child', typeof[RaceValue]().idx)
	child := Handle[RaceValue]{ id: AssetId[RaceValue]{ index: child_index } }
	values.insert(child.id, RaceValue{7})
	mut store := values.store
	store.sync_reservations()
	store.lifetime_frame = 2
	state.reconcile_pending_dependencies()
	// Acquire between main-thread drain and collection, not before boundary.
	mut context := LoadContext{ path: AssetPath.parse('parent'), server: state, request: request }
	assert context.load[RaceValue]('child') == child
	assert values.reference_count(child.id) == 1
	assert state.pending_dependencies.len == 1
	assert store.collect() == 0
	assert values.contains(child.id)
	world.resource[AssetServer]().audit(world)!
	state.reconcile_pending_dependencies()
	assert values.reference_count(child.id) == 1
	assert store.collect() == 0
	state.finish_job('parent', request)
	assert store.collect() == 1
}

fn test_raw_unpin_cannot_consume_a_strong_or_automatic_claim() {
	mut application := race_app()
	mut world := application.world_mut()
	mut values := Assets[RaceValue]{ store: world.resource[Assets[RaceValue]]().store }
	handle := values.add(RaceValue{})
	entity := world.spawn(RaceComponent{handle})
	owner := values.retain(handle)!
	if _ := values.unpin(handle.id) {
		assert false, 'a strong lease is not a raw pin'
	}
	values.pin(handle.id)!
	values.unpin(handle.id)!
	if _ := world.resource[AssetServer]().unpin(handle.id) {
		assert false, 'unbalanced server unpin cannot consume a lease'
	}
	assert values.reference_count(handle.id) == 2
	owner.release()!
	application.update()
	application.update()
	assert values.contains(handle.id)
	assert values.reference_count(handle.id) == 1
	world.despawn(entity)
	application.update()
	assert values.is_empty()
}

fn test_audit_reports_dangling_component_asset_and_pending_handles() {
	mut application := race_app()
	mut world := application.world_mut()
	mut values := Assets[RaceValue]{ store: world.resource[Assets[RaceValue]]().store }
	mut parents := Assets[RaceParent]{ store: world.resource[Assets[RaceParent]]().store }
	server := world.resource[AssetServer]()
	handle := values.add(RaceValue{})
	entity := world.spawn(RaceComponent{handle})
	values.remove(handle.id)?
	if _ := server.audit(world) {
		assert false, 'dangling component must not disappear from the audit'
	}
	world.despawn(entity)
	server.audit(world)!
	parent := parents.add(RaceParent{ child: handle })
	if _ := server.audit(world) {
		assert false, 'dangling dependency must not disappear from the audit'
	}
	parents.remove(parent.id)?
	server.audit(world)!
	mut state := server.state
	request := race_parent(mut state)
	child_index := state.reserve_path('child', typeof[RaceValue]().idx)
	mut context := LoadContext{ path: AssetPath.parse('parent'), server: state, request: request }
	child := context.load[RaceValue]('child')
	assert child.id.index == child_index
	values.remove(child.id)
	if _ := server.audit(world) {
		assert false, 'dangling pending reference must be reported'
	}
	state.reconcile_pending_dependencies()
	state.finish_job('parent', request)
	server.audit(world)!
}

fn test_audit_snapshots_concurrent_strong_transitions_consistently() {
	mut application := race_app()
	mut world := application.world_mut()
	mut values := Assets[RaceValue]{ store: world.resource[Assets[RaceValue]]().store }
	handle := values.add(RaceValue{})
	world.spawn(RaceComponent{handle})
	owner := values.retain(handle)!
	started := chan bool{}
	worker := spawn fn (source StrongHandle[RaceValue], started chan bool) {
		started <- true
		for _ in 0 .. 1000 {
			temporary := source.retain() or { panic(err) }
			temporary.release() or { panic(err) }
		}
	}(owner, started)
	_ = <-started
	for _ in 0 .. 100 {
		world.resource[AssetServer]().audit(world)!
	}
	worker.wait()
	assert values.reference_count(handle.id) == 2
	owner.release()!
}

fn test_removing_assets_detaches_destinations_and_rebinds_on_reinsertion() {
	mut application := race_app()
	mut world := application.world_mut()
	mut values := Assets[RaceValue]{ store: world.resource[Assets[RaceValue]]().store }
	server := world.resource[AssetServer]()
	mut state := server.state
	handle := values.add(RaceValue{1})
	entity := world.spawn(RaceComponent{handle})
	pending := state.reserve_path('pending', typeof[RaceValue]().idx)
	state.next_request++
	mut info := state.paths['pending']
	info.request = state.next_request
	state.paths['pending'] = info
	state.jobs['pending'] = info.request
	late := LoadResult{
		path:     'pending'
		type_idx: typeof[RaceValue]().idx
		index:    pending
		request:  info.request
		value:    &RaceValue{99}
	}
	detached := world.remove_resource[Assets[RaceValue]]()?
	assert typeof[RaceValue]().idx !in state.types
	assert server.get_handle[RaceValue]('pending') == none
	assert !detached.store.allocator.is_active(pending)
	assert values.reference_count(handle.id) == 0
	if _ := server.audit(world) {
		assert false, 'a removed source leaves an unresolved component handle'
	}
	mut replacement := Assets.new[RaceValue]()
	replacement.insert(handle.id, RaceValue{2})
	world.insert_resource(replacement)
	assert replacement.reference_count(handle.id) == 1
	state.done << late
	application.update()
	assert replacement.len() == 1
	assert replacement.get(handle.id)?.value == 2
	assert !replacement.contains(AssetId[RaceValue]{ index: pending })
	server.audit(world)!
	world.remove_resource[Assets[RaceValue]]()?
	world.despawn(entity)
	application.update()
	assert typeof[RaceValue]().idx !in state.types
	server.audit(world)!
}

fn test_bulk_clear_detaches_asset_sources_before_erasing_resources() {
	mut application := race_app()
	mut world := application.world_mut()
	mut values := Assets[RaceValue]{ store: world.resource[Assets[RaceValue]]().store }
	server := world.resource[AssetServer]()
	handle := values.add(RaceValue{})
	world.spawn(RaceComponent{handle})
	mut state := server.state
	pending := state.reserve_path('pending', typeof[RaceValue]().idx)
	world.clear_entities()
	assert state.types.len == 0
	assert state.paths.len == 0
	assert values.reference_count(handle.id) == 0
	assert !values.store.allocator.is_active(pending)
}

fn test_replaced_store_tracks_unowned_transferred_reservations() {
	mut application := race_app()
	mut world := application.world_mut()
	old := world.resource[Assets[RaceValue]]().store
	server := world.resource[AssetServer]()
	mut state := server.state
	index := state.reserve_path('pending', typeof[RaceValue]().idx)
	world.insert_resource(Assets.new[RaceValue]())
	assert !old.allocator.is_active(index)
	application.update()
	assert server.get_handle[RaceValue]('pending') != none
	application.update()
	assert server.get_handle[RaceValue]('pending') == none
}
