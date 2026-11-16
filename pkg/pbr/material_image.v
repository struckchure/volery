module pbr

import volery.pkg.render

// MaterialImageBinding retains asset identity, not replaceable GPU handles.
// Image reloads and render-target substitution therefore become visible at the
// next draw without re-preparing every dependent material. Empty keys select
// the canonical fallback; a removed nonempty key skips the draw.
pub struct MaterialImageBinding {
pub:
	image_key    string
	view_slot    int
	sampler_slot int = -1
	dimension    render.TextureDimension
}

fn material_image_feedback(bindings []MaterialImageBinding, target_image string) bool {
	if target_image == '' {
		return false
	}
	for binding in bindings {
		if binding.image_key == target_image {
			return true
		}
	}
	return false
}

fn bind_material_images(prepared &PreparedMaterial, target_image string, mut pass render.TrackedRenderPass) render.DrawResult {
	group := resolve_material_bind_group(prepared, target_image) or {
		if err is render.RetryNextUpdate {
			return .skip
		}
		return .failure
	}
	pass.set_bind_group(3, &group)
	return .success
}

fn resolve_material_bind_group(prepared &PreparedMaterial, target_image string) !render.BindGroup {
	if material_image_feedback(prepared.image_bindings, target_image) {
		// Reading an attachment currently being written is undefined on all
		// supported backends, even if its old uploaded image once existed.
		return error('pbr: material samples its active render target')
	}
	if prepared.image_bindings.len == 0 {
		return prepared.bind_group
	}
	mut ctx := render.context()
	fallback := ctx.fallback or { return render.RetryNextUpdate{} }
	images := render.render_assets[render.GpuImage]()
	mut views := prepared.bind_group.views.clone()
	mut samplers := prepared.bind_group.samplers.clone()
	for binding in prepared.image_bindings {
		mut view := fallback.texture(binding.dimension).view
		mut sampler := fallback.sampler.handle
		if binding.image_key != '' {
			gpu := images.get_by_key(binding.image_key) or { return render.RetryNextUpdate{} }
			view = gpu.texture.view
			sampler = gpu.sampler.handle
		}
		views << render.BindGroupView{ slot: binding.view_slot, view: view }
		if binding.sampler_slot >= 0 {
			samplers << render.BindGroupSampler{ slot: binding.sampler_slot, sampler: sampler }
		}
	}
	return render.BindGroup.new(views, samplers)
}
