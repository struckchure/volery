module pbr

fn test_device_release_invalidates_specialization_and_borrowed_bindings() {
	mut state := MeshMaterialState{}
	state.pipelines[11] = 1
	state.uniform_blocks[1] = 255
	state.luts[1] = .tony_mc_mapface
	state.failed[11] = true
	state.slot_lookup['material'] = 0
	state.release_device()
	assert state.pipelines.len == 0
	assert state.uniform_blocks.len == 0
	assert state.luts.len == 0
	assert state.tonemapping_lut == none
	assert state.failed.len == 0
	assert state.slot_lookup.len == 0
	state.release_device()
}
