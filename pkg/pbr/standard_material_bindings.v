module pbr

import volery.pkg.environment_render
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shader

fn standard_texture_view(index int) int {
	offset := if index < 7 { index } else { index - 1 }
	return shader.view_material_first + offset
}

fn standard_texture_sampler(index int) int {
	return if index < 6 {
		shader.sampler_material_first + index
	} else if index == 6 {
		4
	} else {
		-1
	}
}

fn validate_standard_image(index int, gpu &render.GpuImage) ! {
	if gpu.texture.descriptor.dimension != .d2 {
		return error('pbr: StandardMaterial textures must be two-dimensional')
	}
	if index in [2, 3, 4, 6, 7, 8, 9, 10, 11] && gpu.texture.descriptor.is_srgb() {
		return error('pbr: StandardMaterial data textures must use linear encoding')
	}
	if index >= 8 {
		standard_sampler_row(gpu.sampler.descriptor)!
	}
}

fn standard_image_bindings(m &StandardMaterial) ![]MaterialImageBinding {
	mut bindings := []MaterialImageBinding{}
	for index, slot in standard_texture_inputs(m) {
		if index == 7 { continue } // entity lightmap is never a material asset
		mut key := ''
		if texture := slot {
			key = render.asset_key(texture.handle.id)
			gpu := render.render_assets[render.GpuImage]().get_by_key(key) or { return render.RetryNextUpdate{} }
			validate_standard_image(index, &gpu)!
		}
		bindings << MaterialImageBinding{
			image_key:    key
			view_slot:    standard_texture_view(index)
			sampler_slot: standard_texture_sampler(index)
			dimension:    .d2
		}
	}
	return bindings
}

fn standard_sampler_row(sampler render.SamplerDescriptor) ![4]f32 {
	if sampler.address_mode_u == .clamp_to_border || sampler.address_mode_v == .clamp_to_border {
		return error('pbr: extended material textures do not support clamp_to_border')
	}
	return [f32(sampler.address_mode_u), f32(sampler.address_mode_v),
		if sampler.min_filter == .linear { f32(1) } else { f32(0) },
		if sampler.mag_filter == .linear { f32(1) } else { f32(0) }]!
}

// Late sampler metadata follows the same CURRENT images as shared key resolution.
// This is CPU work only; there are no GPU allocation/update calls in a pass.
fn standard_draw_uniform(key render.ViewKey, pm &PreparedMaterial) !StandardMaterialUniform {
	mut u := StandardMaterialUniform{}
	mut found := false
	for block in pm.uniforms {
		if block.binding == shader.ub_material_first && block.bytes.len == int(sizeof(StandardMaterialUniform)) {
			u = unsafe { *(&StandardMaterialUniform(block.bytes.data)) }
			found = true
		}
	}
	if !found { return error('pbr: invalid StandardMaterial uniform ABI') }
	mut view_found := false
	for view in render.context().views {
		if view.entity.to_bits() == u64(key) {
			u.surface[3] = f32(view.format.sample_count)
			view_found = true
			break
		}
	}
	if !view_found { return render.RetryNextUpdate{} }
	images := render.render_assets[render.GpuImage]()
	for binding in pm.image_bindings {
		if binding.view_slot < shader.view_material_first {
			continue // an ExtendedMaterial's own images (views 17-19)
		}
		index := if binding.view_slot < 27 {
			binding.view_slot - 20
		} else {
			binding.view_slot - 20 + 1
		}
		if binding.image_key != '' {
			gpu := images.get_by_key(binding.image_key) or { return render.RetryNextUpdate{} }
			validate_standard_image(index, &gpu)!
			if index >= 8 {
				u.extra_samplers[index - 8] = standard_sampler_row(gpu.sampler.descriptor)!
			}
		}
	}
	return u
}

fn bind_standard_view(key render.ViewKey, pm &PreparedMaterial, mut pass render.TrackedRenderPass) render.DrawResult {
	physical := bind_physical_lighting(key, pm, mut pass)
	if physical != .success { return physical }
	shadows := bind_shadows(key, mut pass)
	if shadows != .success { return shadows }
	environment := bind_environment(key, mut pass)
	if environment != .success { return environment }
	return bind_view_fragment_block(key, mut pass)
}

// bind_view_fragment_block sets the per-view fragment block 6: physical
// lighting (64 bytes), then the environment and fog (112 bytes). Uniform
// block 5 is free for material extensions.
fn bind_view_fragment_block(key render.ViewKey, mut pass render.TrackedRenderPass) render.DrawResult {
	st := physical_lighting_state() or { return .skip }
	lighting := st.views[u64(key)] or { return .skip }
	environment := environment_render.environment_uniform(key) or { return .skip }
	if lighting.uniform.len != 64 || environment.len != environment_render.environment_uniform_size {
		return .failure
	}
	mut block := [176]u8{}
	unsafe {
		vmemcpy(&block[0], lighting.uniform.data, 64)
		vmemcpy(&block[environment_render.environment_uniform_offset], environment.data, environment_render.environment_uniform_size)
	}
	// Reflection probes replace the environment binding and patch the
	// environment fields (T11s).
	mut bytes := block[..]
	bind_reflection_probes(key, mut bytes, mut pass)
	pass.set_uniforms_owned(physical_light_uniform_slot, bytes)
	return .success
}

// Finalize material/view/current-sampler/per-mesh data ONCE, after bind_view.
// There is no per-view scratch uniform cache or duplicate per-draw byte clone.
fn bind_standard_mesh(key render.ViewKey, inst &RenderMeshInstance, pm &PreparedMaterial, mut pass render.TrackedRenderPass) render.DrawResult {
	ctx := render.context()
	fallback := ctx.fallback or { return .skip }
	mut texture := fallback.texture(.d2)
	mut u := standard_draw_uniform(key, pm) or {
		if err is render.RetryNextUpdate { return .skip }
		return .failure
	}
	if lightmap := inst.lightmap {
		if !lightmap.uv_rect.is_finite() { return .failure }
		image_key := render.asset_key(lightmap.image.id)
		for view in ctx.views {
			if view.entity.to_bits() == u64(key) && view.image_key == image_key {
				return .failure // never sample the active attachment
			}
		}
		gpu := render.render_assets[render.GpuImage]().get_by_key(image_key) or { return .skip }
		validate_standard_image(7, &gpu) or { return .failure }
		gm := render.render_assets[render.GpuMesh]().get_by_key(inst.mesh_key) or { return .skip }
		if !gm.layout.contains(mesh.attribute_uv_1.id) { return .failure }
		texture = gpu.texture
		r := lightmap.uv_rect
		u.uv_rows[14] = [r.z - r.x, f32(0), r.x, f32(1)]!
		u.uv_rows[15] = [f32(0), r.w - r.y, r.y, f32(1)]!
		u.lightmap_info[1] = if lightmap.bicubic_sampling { f32(1) } else { f32(0) }
		u.lightmap_info[3] = 1
	}
	// The lightmap reads through the view's nearest sampler (slot 0);
	// sampler slot 3 is the GL 4.1 skinning and morph sampler.
	pass.set_view(14, texture.view)
	// The owned setter copies synchronously if dirty; avoid an intermediate
	// clone and keep cache hits allocation-free.
	bytes := unsafe { (&u8(&u)).vbytes(int(sizeof(StandardMaterialUniform))) }
	pass.set_uniforms_owned(shader.ub_material_first, bytes)
	return .success
}
