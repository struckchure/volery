module pbr

// release_device clears all borrowed material/view bindings before render frees
// their textures. Pipeline ids remain stable in render's device-reset cache.
fn (mut state MeshMaterialState) release_device() {
	if state.instance_buffer != unsafe { nil } {
		state.instance_buffer.destroy()
	}
	state.preprocess.release()
	state.skin_morph.release()
	state.slots.clear()
	state.slot_lookup.clear()
	state.views.clear()
	// Specialization acquires LUTs alongside pipeline reflection. Force that
	// path again after reopen; render's descriptor cache still reuses ids.
	state.pipelines.clear()
	state.uniform_blocks.clear()
	state.luts.clear()
	state.tonemapping_lut = none
	state.samples_area_luts.clear()
	if luts := state.area_light_luts {
		luts.destroy()
	}
	state.area_light_luts = none
	state.samples_transmission.clear()
	state.samples_irradiance.clear()
	state.samples_decals.clear()
	state.samples_atmosphere.clear()
	// Texture-cache textures: render frees them.
	state.transmission_textures.clear()
	state.failed.clear()
}
