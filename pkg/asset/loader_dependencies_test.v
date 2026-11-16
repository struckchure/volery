module asset

import volery.pkg.app

struct LoaderValue {
	value int
}

struct LoaderParent {
	child Handle[LoaderValue]
}

fn loader_app() &app.App {
	mut application := app.App.new()
	application.add_plugins(AssetPlugin{})
	init_asset[LoaderValue](mut application)
	init_asset[LoaderParent](mut application)
	return application
}

fn loader_parent(mut state ServerState) u64 {
	state.reserve_path('parent', typeof[LoaderParent]().idx)
	state.mu.lock()
	state.next_request++
	mut info := state.paths['parent']
	info.request = state.next_request
	state.paths['parent'] = info
	state.jobs['parent'] = info.request
	state.mu.unlock()
	return info.request
}

// Drive publication/result boundaries without IO timing. Reserved child paths
// prevent ctx.load from scheduling real jobs.
fn loader_child(mut state ServerState, mut values Assets[LoaderValue], path string) Handle[LoaderValue] {
	index := state.reserve_path(path, typeof[LoaderValue]().idx)
	handle := Handle[LoaderValue]{ id: AssetId[LoaderValue]{ index: index } }
	values.insert(handle.id, LoaderValue{7})
	return handle
}

fn loader_result(mut state ServerState, request u64, err string) {
	info := state.paths['parent']
	state.done << LoadResult{
		path:     'parent'
		type_idx: typeof[LoaderParent]().idx
		index:    info.index
		request:  request
		value:    &LoaderParent{}
		err:      err
	}
}

fn test_owned_loader_dependencies_survive_field_refresh_and_collect_with_root() {
	mut application := loader_app()
	world := application.world()
	mut values := Assets[LoaderValue]{ store: world.resource[Assets[LoaderValue]]().store }
	mut parents := Assets[LoaderParent]{ store: world.resource[Assets[LoaderParent]]().store }
	server := world.resource[AssetServer]()
	mut state := server.state
	request := loader_parent(mut state)
	parent := Handle[LoaderParent]{ id: AssetId[LoaderParent]{ index: state.paths['parent'].index } }
	owner := parents.retain(parent)!
	child := loader_child(mut state, mut values, 'child')
	temporary := loader_child(mut state, mut values, 'temporary')
	mut context := LoadContext{ path: AssetPath.parse('parent'), server: state, request: request }
	assert context.load_owned[LoaderParent]('parent') == Handle[LoaderParent]{}
	assert context.load_owned[LoaderValue]('child') == child
	assert context.load_owned[LoaderValue]('child') == child
	assert context.load[LoaderValue]('temporary') == temporary
	// A generated label must not be adopted merely because it has a pending hold.
	label := context.add_labeled_asset('label', LoaderValue{8})
	loader_result(mut state, request, '')
	application.update()
	assert values.reference_count(child.id) == 2
	assert values.reference_count(temporary.id) == 0
	assert values.reference_count(label.id) == 0
	assert parents.get(parent.id)?.child == Handle[LoaderValue]{}
	parents.get_mut_untracked(parent.id)?
	for _ in 0 .. 4 {
		application.update()
		assert values.contains(child.id)
		assert values.reference_count(child.id) == 2
		server.audit(world)!
	}
	assert !values.contains(temporary.id)
	assert !values.store.allocator.is_active(label.id.index)
	assert state.pending_loader_ids.len == 0
	assert state.request_holds.len == 0
	owner.release()!
	application.update()
	assert parents.is_empty()
	assert values.is_empty()
	server.audit(world)!
}

fn test_owned_loader_reload_failure_preserves_old_then_success_replaces_claims() {
	mut application := loader_app()
	world := application.world()
	mut values := Assets[LoaderValue]{ store: world.resource[Assets[LoaderValue]]().store }
	mut parents := Assets[LoaderParent]{ store: world.resource[Assets[LoaderParent]]().store }
	server := world.resource[AssetServer]()
	mut state := server.state
	first := loader_parent(mut state)
	parent := Handle[LoaderParent]{ id: AssetId[LoaderParent]{ index: state.paths['parent'].index } }
	owner := parents.retain(parent)!
	old := loader_child(mut state, mut values, 'old')
	mut context := LoadContext{ path: AssetPath.parse('parent'), server: state, request: first }
	context.load_owned[LoaderValue]('old')
	loader_result(mut state, first, '')
	application.update()
	failed := loader_parent(mut state)
	rejected := loader_child(mut state, mut values, 'rejected')
	context = LoadContext{ path: AssetPath.parse('parent'), server: state, request: failed }
	context.load_owned[LoaderValue]('rejected')
	loader_result(mut state, failed, 'expected failure')
	application.update()
	assert values.reference_count(old.id) == 1
	assert values.reference_count(rejected.id) == 0
	assert parents.contains(parent.id)
	server.audit(world)!
	next := loader_parent(mut state)
	new_child := loader_child(mut state, mut values, 'new')
	context = LoadContext{ path: AssetPath.parse('parent'), server: state, request: next }
	context.load_owned[LoaderValue]('new')
	loader_result(mut state, next, '')
	application.update()
	assert values.reference_count(old.id) == 0
	assert values.reference_count(new_child.id) == 1
	server.audit(world)!
	// Manual replacement has no loader sidecar to inherit.
	parents.insert(parent.id, LoaderParent{})
	assert values.reference_count(new_child.id) == 0
	owner.release()!
	for _ in 0 .. 3 {
		application.update()
	}
	assert parents.is_empty() && values.is_empty()
	server.audit(world)!
}

fn test_owned_loader_cancelled_requests_release_pending_holds() {
	for reconcile_first in [false, true] {
		mut application := loader_app()
		world := application.world()
		mut values := Assets[LoaderValue]{ store: world.resource[Assets[LoaderValue]]().store }
		mut parents := Assets[LoaderParent]{ store: world.resource[Assets[LoaderParent]]().store }
		server := world.resource[AssetServer]()
		mut state := server.state
		request := loader_parent(mut state)
		index := state.paths['parent'].index
		child := loader_child(mut state, mut values, 'child')
		mut context := LoadContext{ path: AssetPath.parse('parent'), server: state, request: request }
		context.load_owned[LoaderValue]('child')
		if reconcile_first {
			state.reconcile_pending_dependencies()
		}
		// No external root owner: opt-in must not turn into a permanent pin.
		for _ in 0 .. 4 {
			application.update()
		}
		assert parents.is_empty() && values.is_empty()
		assert values.reference_count(child.id) == 0
		assert state.pending_loader_ids.len == 0
		assert state.pending_claims.len == 0
		assert state.pending_dependencies.len == 0
		assert state.request_holds.len == 0
		// A late successful result cannot install a sidecar on a dead root.
		state.done << LoadResult{
			path:     'parent'
			type_idx: typeof[LoaderParent]().idx
			index:    index
			request:  request
			value:    &LoaderParent{}
		}
		application.update()
		assert parents.is_empty() && values.is_empty()
		server.audit(world)!
	}
}

fn test_owned_loader_superseded_result_does_not_adopt_stale_dependencies() {
	mut application := loader_app()
	world := application.world()
	mut values := Assets[LoaderValue]{ store: world.resource[Assets[LoaderValue]]().store }
	mut parents := Assets[LoaderParent]{ store: world.resource[Assets[LoaderParent]]().store }
	server := world.resource[AssetServer]()
	mut state := server.state
	stale := loader_parent(mut state)
	parent := Handle[LoaderParent]{ id: AssetId[LoaderParent]{ index: state.paths['parent'].index } }
	owner := parents.retain(parent)!
	child := loader_child(mut state, mut values, 'child')
	mut context := LoadContext{ path: AssetPath.parse('parent'), server: state, request: stale }
	context.load_owned[LoaderValue]('child')
	current := loader_parent(mut state)
	loader_result(mut state, stale, '')
	loader_result(mut state, current, '')
	application.update()
	assert parents.contains(parent.id)
	assert values.reference_count(child.id) == 0
	assert parents.store.loader_dependencies.len == 0
	assert state.pending_loader_ids.len == 0
	assert state.request_holds.len == 0
	server.audit(world)!
	owner.release()!
}

fn test_owned_loader_sidecars_rebind_sources_and_release_on_owner_store_detach() {
	for replace_owner in [false, true] {
		mut application := loader_app()
		mut world := application.world_mut()
		mut values := Assets[LoaderValue]{ store: world.resource[Assets[LoaderValue]]().store }
		mut parents := Assets[LoaderParent]{ store: world.resource[Assets[LoaderParent]]().store }
		server := world.resource[AssetServer]()
		mut state := server.state
		request := loader_parent(mut state)
		parent := Handle[LoaderParent]{ id: AssetId[LoaderParent]{ index: state.paths['parent'].index } }
		owner := parents.retain(parent)!
		child := loader_child(mut state, mut values, 'child')
		mut context := LoadContext{ path: AssetPath.parse('parent'), server: state, request: request }
		context.load_owned[LoaderValue]('child')
		loader_result(mut state, request, '')
		application.update()
		mut replacement := Assets.new[LoaderValue]()
		replacement.insert(child.id, LoaderValue{9})
		world.insert_resource(replacement)
		assert values.reference_count(child.id) == 0
		assert replacement.reference_count(child.id) == 1
		server.audit(world)!
		if replace_owner {
			world.insert_resource(Assets.new[LoaderParent]())
		} else {
			world.remove_resource[Assets[LoaderParent]]()?
		}
		assert replacement.reference_count(child.id) == 0
		assert parents.store.loader_dependencies.len == 0
		owner.release()!
		application.update()
		application.update()
		assert replacement.is_empty()
		server.audit(world)!
	}
}

fn test_owned_loader_publication_after_drain_releases_holds_on_completion() {
	for fail in [false, true] {
		mut application := loader_app()
		world := application.world()
		mut values := Assets[LoaderValue]{ store: world.resource[Assets[LoaderValue]]().store }
		mut parents := Assets[LoaderParent]{ store: world.resource[Assets[LoaderParent]]().store }
		server := world.resource[AssetServer]()
		mut state := server.state
		request := loader_parent(mut state)
		parent := Handle[LoaderParent]{ id: AssetId[LoaderParent]{ index: state.paths['parent'].index } }
		owner := parents.retain(parent)!
		child := loader_child(mut state, mut values, 'child')
		state.reconcile_pending_dependencies()
		// A worker can publish and complete after the main-thread drain. The raw
		// hold protects insertion, then the next reconciliation releases it.
		mut context := LoadContext{ path: AssetPath.parse('parent'), server: state, request: request }
		context.load_owned[LoaderValue]('child')
		loader_result(mut state, request, if fail { 'expected failure' } else { '' })
		errors := state.apply_results()
		assert errors.len == if fail { 1 } else { 0 }
		assert parents.contains(parent.id) == !fail
		server.audit(world)!
		state.reconcile_pending_dependencies()
		assert values.reference_count(child.id) == if fail { 0 } else { 1 }
		assert state.pending_loader_ids.len == 0
		assert state.pending_dependencies.len == 0
		assert state.pending_claims.len == 0
		assert state.request_holds.len == 0
		server.audit(world)!
		owner.release()!
		application.update()
		application.update()
		assert parents.is_empty() && values.is_empty()
	}
}
