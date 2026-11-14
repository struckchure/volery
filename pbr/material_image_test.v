module pbr

fn test_material_feedback_uses_asset_identity_not_stale_gpu_handles() {
	bindings := [
		MaterialImageBinding{ image_key: 'target', view_slot: 20, sampler_slot: 6 },
	]
	assert material_image_feedback(bindings, 'target')
	assert !material_image_feedback(bindings, 'other')
	assert !material_image_feedback(bindings, '')
	assert !material_image_feedback([MaterialImageBinding{ view_slot: 20 }], 'target')
}
