module asset

import volery.pkg.app

struct LabelLeaf {
	value int
}

struct LabelRoot {
	leaf Handle[LabelLeaf]
}

struct LabelComponent {
	leaf Handle[LabelLeaf]
}

fn blocked_label_worker(mut state ServerState, index AssetIndex, request u64,
	ready chan Handle[LabelLeaf], finish chan bool, done chan LoadResult) {
	mut context := LoadContext{
		path:    AssetPath.parse('root')
		server:  unsafe { &state }
		request: request
	}
	assert context.load[LabelRoot]('root') == Handle[LabelRoot]{}
	assert context.add_labeled_asset[LabelRoot]('', LabelRoot{}) == Handle[LabelRoot]{}
	leaf := context.add_labeled_asset('leaf', LabelLeaf{17})
	ready <- leaf
	_ = <-finish
	done <- LoadResult{
		path:     'root'
		type_idx: typeof[LabelRoot]().idx
		index:    index
		request:  request
		value:    &LabelRoot{leaf}
		labeled:  context.labeled
	}
}

// 0: strong root; 1: no owner; 2: component label owner;
// 3: new label gets a grace boundary before component insertion.
fn run_blocked_label_scenario(mode int) ! {
	mut application := app.App.new()
	application.add_plugins(AssetPlugin{})
	init_asset[LabelLeaf](mut application)
	init_asset[LabelRoot](mut application)
	mut world := application.world_mut()
	mut leaves := Assets[LabelLeaf]{ store: world.resource[Assets[LabelLeaf]]().store }
	mut roots := Assets[LabelRoot]{ store: world.resource[Assets[LabelRoot]]().store }
	server := world.resource[AssetServer]()
	mut state := server.state
	index := state.reserve_path('root', typeof[LabelRoot]().idx)
	state.next_request++
	mut info := state.paths['root']
	info.request = state.next_request
	state.paths['root'] = info
	state.jobs['root'] = info.request
	root_id := AssetId[LabelRoot]{ index: index }
	mut owner := StrongHandle[LabelRoot]{}
	if mode == 0 {
		owner = roots.retain(Handle[LabelRoot]{ id: root_id })!
	}
	if mode == 3 {
		application.update()
	}
	ready := chan Handle[LabelLeaf]{}
	finish := chan bool{}
	done := chan LoadResult{}
	worker := spawn blocked_label_worker(mut state, index, info.request, ready, finish, done)
	leaf := <-ready
	entity := world.spawn(LabelComponent{ leaf: if mode == 2 { leaf } else { Handle[LabelLeaf]{} } })
	assert roots.reference_count(root_id) == if mode == 0 { 1 } else { 0 }
	if mode == 3 {
		application.update()
		assert server.load_state('root') == .not_loaded
		assert leaves.store.allocator.is_active(leaf.id.index)
		mut grace_context := LoadContext{
			path:    AssetPath.parse('root')
			server:  state
			request: info.request
		}
		assert grace_context.add_labeled_asset('extension', LabelLeaf{}) == Handle[LabelLeaf]{}
		world.insert(entity, LabelComponent{ leaf: leaf })!
	}
	for _ in 0 .. 3 {
		application.update()
	}
	if mode == 0 {
		assert server.load_state('root') == .loading
		assert leaves.reference_count(leaf.id) == 1
		assert leaves.store.allocator.is_active(leaf.id.index)
	} else {
		assert server.load_state('root') == .not_loaded
		assert !roots.store.allocator.is_active(index)
		if mode == 1 {
			assert !leaves.store.allocator.is_active(leaf.id.index)
			assert state.request_holds.len == 0
		} else {
			assert leaves.store.allocator.is_active(leaf.id.index)
			assert leaves.reference_count(leaf.id) == 2
		}
	}
	server.audit(world)!
	finish <- true
	result := <-done
	worker.wait()
	state.done << result
	application.update()
	if mode == 1 {
		assert leaves.is_empty()
		assert roots.is_empty()
	} else {
		leaf_value := leaves.get(leaf.id) or { return error('missing generated label') }
		assert leaf_value.value == 17
		assert leaves.reference_count(leaf.id) == 1
		if mode == 0 {
			root_value := roots.get(root_id) or { return error('missing root') }
			assert root_value.leaf == leaf
		} else {
			assert roots.is_empty()
		}
	}
	assert state.request_holds.len == 0
	assert state.pending_claims.len == 0
	server.audit(world)!
	if mode == 0 {
		owner.release()!
	}
	world.despawn(entity)
	application.update()
	assert leaves.is_empty() && roots.is_empty()
	server.audit(world)!
}

fn test_generated_label_survives_blocked_loader_until_root_field_transfer() {
	run_blocked_label_scenario(0)!
}

fn test_generated_labels_do_not_keep_abandoned_request_alive() {
	run_blocked_label_scenario(1)!
}

fn test_component_owned_label_finishes_without_its_cancelled_root() {
	run_blocked_label_scenario(2)!
}

fn test_new_label_grace_preserves_request_without_allowing_self_extension() {
	run_blocked_label_scenario(3)!
}

fn test_rejected_self_requests_cancel_without_an_external_root_owner() {
	run_blocked_label_scenario(1)!
}

fn test_rejected_self_requests_preserve_an_external_strong_root() {
	run_blocked_label_scenario(0)!
}
