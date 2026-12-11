module asset

import volery.pkg.app

struct LifetimeValue {
	value int
}

struct LifetimeMaterial {
mut:
	image Handle[LifetimeValue]
}

struct LifetimeScene {
	material Handle[LifetimeMaterial]
}

struct LifetimeComponent {
pub mut:
	image Handle[LifetimeValue]
}

fn lifetime_app() &app.App {
	mut application := app.App.new()
	application.add_plugins(AssetPlugin{})
	init_asset[LifetimeValue](mut application)
	init_asset[LifetimeMaterial](mut application)
	init_asset[LifetimeScene](mut application)
	return application
}

// Inject on the owning thread for exact boundary tests; real worker
// cancellation is covered separately by a channel-gated loader.
fn lifetime_request(mut server ServerState, path string) Handle[LifetimeValue] {
	index := server.reserve_path(path, typeof[LifetimeValue]().idx)
	server.mu.lock()
	server.next_request++
	mut info := server.paths[path]
	info.request = server.next_request
	server.paths[path] = info
	server.jobs[path] = info.request
	server.mu.unlock()
	return Handle[LifetimeValue]{ id: AssetId[LifetimeValue]{ index: index } }
}

fn lifetime_result(mut server ServerState, path string, value int) LoadResult {
	info := server.paths[path]
	return LoadResult{
		path:     path
		index:    info.index
		type_idx: info.type_idx
		request:  info.request
		value:    &LifetimeValue{value}
	}
}

fn test_one_frame_grace_manual_assets_and_reserved_slots() {
	mut application := lifetime_app()
	world := application.world()
	mut values := Assets[LifetimeValue]{ store: world.resource[Assets[LifetimeValue]]().store }
	added := values.add(LifetimeValue{1})
	reserved := values.reserve()
	uuid := handle_from_uuid[LifetimeValue]('manual')
	values.insert(uuid.id, LifetimeValue{2})
	mut store := values.store
	store.take_events()
	application.update()
	assert values.contains(added.id)
	assert values.store.allocator.is_active(reserved.id.index)
	assert values.contains(uuid.id)
	application.update()
	assert values.is_empty()
	assert unsafe { &LifetimeValue(store.slot(added.id.index.index)) }.value == 0
	assert !values.store.allocator.is_active(reserved.id.index)
	fresh := values.add(LifetimeValue{3})
	store.take_events()
	store.lifetime_frame += 2
	assert store.collect() == 1
	events := store.take_events()
	assert events.map(it.kind) == [.unused, .removed]
	assert events.all(it.id.index == fresh.id.index && it.id.uuid == fresh.id.uuid)
	if _ := values.try_insert(reserved.id, LifetimeValue{}) {
		assert false, 'cancelled reservations cannot be filled'
	}
	// Manual insertion deliberately remains an escape hatch.
	values.insert(reserved.id, LifetimeValue{4})
	assert values.get(reserved.id)?.value == 4
	world.resource[AssetServer]().audit(world)!
	filled := values.reserve()
	values.pin(filled.id)!
	application.update()
	values.try_insert(filled.id, LifetimeValue{10})!
	application.update()
	assert values.get(filled.id)?.value == 10
	values.unpin(filled.id)!
	application.update()
	assert values.is_empty()
}

fn test_pending_component_dependency_and_pin_owners_prevent_reclamation() {
	mut application := lifetime_app()
	mut world := application.world_mut()
	mut values := Assets[LifetimeValue]{ store: world.resource[Assets[LifetimeValue]]().store }
	mut materials := Assets[LifetimeMaterial]{ store: world.resource[Assets[LifetimeMaterial]]().store }
	server := world.resource[AssetServer]()
	mut state := server.state
	pending := lifetime_request(mut state, 'pending')
	entity := world.spawn(LifetimeComponent{ image: pending })
	material := materials.add(LifetimeMaterial{ image: pending })
	materials.pin(material.id)!
	server.pin(pending.id)!
	assert values.reference_count(pending.id) == 3
	assert server.get_handle[LifetimeMaterial]('pending') == none
	application.update()
	application.update()
	server.audit(world)!
	assert server.load_state('pending') == .loading
	assert !values.contains(pending.id)
	state.done << lifetime_result(mut state, 'pending', 7)
	application.update()
	assert values.get(pending.id)?.value == 7
	assert values.reference_count(pending.id) == 3
	world.despawn(entity)
	materials.unpin(material.id)!
	server.unpin(pending.id)!
	application.update()
	assert materials.is_empty()
	assert values.is_empty()
	assert server.load_state('pending') == .not_loaded
	server.audit(world)!
}

fn test_dependency_cascade_shared_roots_and_explicit_lease() {
	mut application := lifetime_app()
	world := application.world()
	mut values := Assets[LifetimeValue]{ store: world.resource[Assets[LifetimeValue]]().store }
	mut materials := Assets[LifetimeMaterial]{ store: world.resource[Assets[LifetimeMaterial]]().store }
	mut scenes := Assets[LifetimeScene]{ store: world.resource[Assets[LifetimeScene]]().store }
	image := values.add(LifetimeValue{})
	material := materials.add(LifetimeMaterial{image})
	first := scenes.add(LifetimeScene{material})
	second := scenes.add(LifetimeScene{material})
	owner := scenes.retain(first)!
	scenes.pin(second.id)!
	application.update()
	application.update()
	assert scenes.len() == 2 && materials.len() == 1 && values.len() == 1
	scenes.unpin(second.id)!
	application.update()
	assert scenes.len() == 1 && materials.len() == 1 && values.len() == 1
	owner.release()!
	application.update()
	assert scenes.is_empty() && materials.is_empty() && values.is_empty()
	world.resource[AssetServer]().audit(world)!
}

fn test_pre_update_reconciles_mutations_before_collecting_old_zero_counts() {
	mut application := lifetime_app()
	mut world := application.world_mut()
	mut values := Assets[LifetimeValue]{ store: world.resource[Assets[LifetimeValue]]().store }
	mut materials := Assets[LifetimeMaterial]{ store: world.resource[Assets[LifetimeMaterial]]().store }
	first := values.add(LifetimeValue{})
	second := values.add(LifetimeValue{})
	material := materials.add(LifetimeMaterial{ image: first })
	materials.pin(material.id)!
	entity := world.spawn(LifetimeComponent{ image: first })
	application.update()
	// Both journals must precede collection as second's grace expires.
	mut component := world.get_mut[LifetimeComponent](entity)?
	component.get_mut().image = second
	mut parent := materials.get_mut(material.id)?
	parent.image = second
	if _ := world.resource[AssetServer]().audit(world) {
		assert false, 'the independent audit must catch unreconciled fields'
	}
	application.update()
	assert !values.contains(first.id)
	assert values.contains(second.id)
	assert values.reference_count(second.id) == 2
	world.resource[AssetServer]().audit(world)!
}

fn test_cancelled_results_and_errors_cannot_touch_a_new_generation() {
	mut application := lifetime_app()
	world := application.world()
	mut values := Assets[LifetimeValue]{ store: world.resource[Assets[LifetimeValue]]().store }
	mut state := world.resource[AssetServer]().state
	old := lifetime_request(mut state, 'same')
	stale := lifetime_result(mut state, 'same', 1)
	application.update()
	application.update()
	assert state.paths.len == 0
	fresh := lifetime_request(mut state, 'same')
	assert fresh.id.index.index == old.id.index.index
	assert fresh.id.index.generation != old.id.index.generation
	values.pin(fresh.id)!
	state.done << stale
	state.done << LoadResult{ ...stale, err: 'stale failure' }
	application.update()
	assert !values.contains(old.id)
	assert !values.contains(fresh.id)
	assert world.resource[AssetServer]().load_state('same') == .loading
	state.done << lifetime_result(mut state, 'same', 2)
	application.update()
	assert values.get(fresh.id)?.value == 2
	old_reload := lifetime_result(mut state, 'same', 3)
	state.next_request++
	mut info := state.paths['same']
	info.request = state.next_request
	state.paths['same'] = info
	state.jobs['same'] = info.request
	state.done << lifetime_result(mut state, 'same', 4)
	state.done << old_reload
	application.update()
	assert values.get(fresh.id)?.value == 4
	world.resource[AssetServer]().audit(world)!
}

fn test_live_labels_survive_cancelled_parent_and_dead_labels_stay_dead() {
	mut application := lifetime_app()
	world := application.world()
	mut values := Assets[LifetimeValue]{ store: world.resource[Assets[LifetimeValue]]().store }
	mut state := world.resource[AssetServer]().state
	parent := lifetime_request(mut state, 'parent')
	mut context := LoadContext{
		path:    AssetPath.parse('parent')
		server:  state
		request: state.paths['parent'].request
	}
	live := context.add_labeled_asset('live', LifetimeValue{8})
	dead := context.add_labeled_asset('dead', LifetimeValue{9})
	result := LoadResult{
		...lifetime_result(mut state, 'parent', 1)
		labeled: context.labeled
	}
	values.pin(live.id)!
	application.update()
	application.update()
	assert !state.paths.keys().contains('parent')
	// The live label keeps its producer alive; generated siblings remain
	// provisionally held until result transfer.
	assert values.reference_count(dead.id) == 1
	assert !values.contains(parent.id)
	state.done << result
	application.update()
	assert values.get(live.id)?.value == 8
	assert !values.contains(dead.id)
	assert !values.contains(parent.id)
	server := world.resource[AssetServer]()
	got := server.get_handle[LifetimeValue]('parent#live')?
	owner := values.retain(got)!
	values.unpin(live.id)!
	application.update()
	assert server.is_loaded('parent#live')
	assert values.get(got.id)?.value == 8
	owner.release()!
	application.update()
	assert values.is_empty()
	server.audit(world)!
}

struct GatedLifetimeLoader {
	started   chan bool
	finish    chan bool
	completed chan bool
}

fn (loader &GatedLifetimeLoader) extensions() []string {
	return ['gate']
}

fn (loader &GatedLifetimeLoader) load(bytes []u8, settings &LifetimeValue, mut ctx LoadContext) !LifetimeValue {
	_ = bytes
	_ = settings
	loader.started <- true
	_ = <-loader.finish
	ctx.add_labeled_asset('late', LifetimeValue{99})
	loader.completed <- true
	return LifetimeValue{42}
}

fn test_dropping_handle_while_loading_cancels_real_worker() {
	$if volery_single_threaded ? {
		return
	}
	mut application := lifetime_app()
	started := chan bool{}
	finish := chan bool{}
	completed := chan bool{}
	register_loader[GatedLifetimeLoader, LifetimeValue, LifetimeValue](mut application,
		GatedLifetimeLoader{started, finish, completed})
	world := application.world()
	server := world.resource[AssetServer]()
	server.embed('blocked.gate', [u8(1)])
	handle := server.load[LifetimeValue]('embedded://blocked.gate')
	_ = <-started
	application.update()
	application.update()
	assert server.load_state('embedded://blocked.gate') == .not_loaded
	finish <- true
	_ = <-completed
	assert !world.resource[Assets[LifetimeValue]]().contains(handle.id)
	assert server.get_handle[LifetimeValue]('embedded://blocked.gate#late') == none
}

fn test_concurrent_alias_release_queues_exactly_one_delta() {
	mut application := lifetime_app()
	world := application.world()
	mut values := Assets[LifetimeValue]{ store: world.resource[Assets[LifetimeValue]]().store }
	handle := values.add(LifetimeValue{})
	owner := values.retain(handle)!
	application.update()
	application.update()
	mut retainers := []thread{}
	for _ in 0 .. 8 {
		retainers << spawn fn (source StrongHandle[LifetimeValue]) {
			temporary := source.retain() or { panic(err) }
			temporary.release() or { panic(err) }
		}(owner)
	}
	retainers.wait()
	assert values.reference_count(handle.id) == 1
	mut threads := []thread{}
	for _ in 0 .. 8 {
		threads << spawn fn (alias StrongHandle[LifetimeValue]) {
			alias.release() or { panic(err) }
		}(owner)
	}
	threads.wait()
	assert values.reference_count(handle.id) == 0
	application.update()
	assert !values.contains(handle.id)
	world.resource[AssetServer]().audit(world)!
}

fn test_running_loader_dependencies_transfer_or_cascade_on_cancellation() {
	mut application := lifetime_app()
	mut world := application.world_mut()
	mut values := Assets[LifetimeValue]{ store: world.resource[Assets[LifetimeValue]]().store }
	mut materials := Assets[LifetimeMaterial]{ store: world.resource[Assets[LifetimeMaterial]]().store }
	mut state := world.resource[AssetServer]().state
	child := lifetime_request(mut state, 'child')
	root_index := state.reserve_path('root', typeof[LifetimeMaterial]().idx)
	state.next_request++
	mut root := state.paths['root']
	root.request = state.next_request
	state.paths['root'] = root
	state.jobs['root'] = root.request
	root_id := AssetId[LifetimeMaterial]{ index: root_index }
	materials.pin(root_id)!
	mut context := LoadContext{
		path:    AssetPath.parse('root')
		server:  state
		request: root.request
	}
	assert context.load[LifetimeValue]('child') == child
	state.done << lifetime_result(mut state, 'child', 5)
	application.update()
	application.update()
	assert values.contains(child.id)
	assert values.reference_count(child.id) == 1
	world.resource[AssetServer]().audit(world)!
	old_values := values
	mut replacement := Assets.new[LifetimeValue]()
	replacement.insert(child.id, LifetimeValue{6})
	world.insert_resource(replacement)
	assert old_values.reference_count(child.id) == 0
	assert replacement.reference_count(child.id) == 1
	values = replacement
	world.resource[AssetServer]().audit(world)!
	state.done << LoadResult{
		path:     'root'
		type_idx: typeof[LifetimeMaterial]().idx
		index:    root_index
		request:  root.request
		value:    &LifetimeMaterial{ image: child }
	}
	application.update()
	assert values.reference_count(child.id) == 1
	assert state.pending_claims.len == 0
	world.resource[AssetServer]().audit(world)!
	materials.unpin(root_id)!
	application.update()
	assert materials.is_empty() && values.is_empty()
	// An abandoned parent releases temporary claims in its cancellation cascade.
	second := lifetime_request(mut state, 'second-parent')
	dependency := lifetime_request(mut state, 'second-child')
	mut abandoned := LoadContext{
		path:    AssetPath.parse('second-parent')
		server:  state
		request: state.paths['second-parent'].request
	}
	assert abandoned.load[LifetimeValue]('second-child') == dependency
	application.update()
	assert values.reference_count(dependency.id) == 1
	application.update()
	assert state.pending_claims.len == 0
	assert !values.store.allocator.is_active(second.id.index)
	assert !values.store.allocator.is_active(dependency.id.index)
	world.resource[AssetServer]().audit(world)!
}

fn test_pending_strong_owners_keep_load_alive_until_last_independent_release() {
	mut application := lifetime_app()
	world := application.world()
	mut values := Assets[LifetimeValue]{ store: world.resource[Assets[LifetimeValue]]().store }
	mut state := world.resource[AssetServer]().state
	handle := lifetime_request(mut state, 'owned-pending')
	late := lifetime_result(mut state, 'owned-pending', 11)
	owner := values.retain(handle)!
	alias := owner
	independent := owner.retain()!
	application.update()
	application.update()
	assert values.reference_count(handle.id) == 2
	owner.release()!
	alias.release()!
	application.update()
	assert world.resource[AssetServer]().load_state('owned-pending') == .loading
	assert values.reference_count(handle.id) == 1
	independent.release()!
	application.update()
	assert world.resource[AssetServer]().load_state('owned-pending') == .not_loaded
	state.done << late
	application.update()
	assert !values.contains(handle.id)
	world.resource[AssetServer]().audit(world)!
}
