module pbr

import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shader

// The mesh pipeline as a building block for custom rendering (Bevy's
// `MeshPipeline` as a `SpecializedMeshPipeline`, `ViewKeyCache`, and the
// render commands `SetMeshViewBindGroup`, `SetMeshBindGroup` and
// `DrawMesh`). Material pipelines start from it; so do programs that queue
// their own items into `Opaque3d` or `Transparent3d` (see
// examples/shader_advanced).

// no_material_type marks a mesh instance without a material (Bevy's
// `RenderMeshInstances` hold every visible mesh, material or not).
pub const no_material_type = u16(0xffff)

// MeshPipeline specialises the default mesh pipeline (`pbr::render::mesh`)
// for a `MeshPipelineKey` and a mesh vertex layout. Custom specialisers
// call it and replace the shader or vertex buffers, as Bevy's examples
// do.
pub struct MeshPipeline {}

// vertex attributes the mesh pipeline reads, at Bevy's shader locations.
const mesh_attributes = [
	mesh.attribute_position,
	mesh.attribute_normal,
	mesh.attribute_uv_0,
	mesh.attribute_uv_1,
	mesh.attribute_tangent,
	mesh.attribute_color,
]

const mesh_attribute_defs = ['VERTEX_POSITIONS', 'VERTEX_NORMALS', 'VERTEX_UVS_A', 'VERTEX_UVS_B',
	'VERTEX_TANGENTS', 'VERTEX_COLORS']

// specialize returns the mesh pipeline's descriptor for `key` (a
// `MeshPipelineKey`) and `layout` (Bevy's `MeshPipeline::specialize`): the
// layout's attributes and their defs, the view's tonemapping defs, the
// key's blend, depth, MSAA and target format.
pub fn (p &MeshPipeline) specialize(key u64, layout &mesh.MeshVertexBufferLayout) !render.RenderPipelineDescriptor {
	k := MeshPipelineKey(key)
	mut defs := []shader.ShaderDefVal{}
	mut descriptors := []mesh.VertexAttributeDescriptor{}
	for i, attr in mesh_attributes {
		if layout.contains(attr.id) {
			defs << shader.def_bool(mesh_attribute_defs[i], true)
			descriptors << attr.at_shader_location(u32(i))
		}
	}
	// Skinning and morph targets (Bevy's `setup_morph_and_skinning_defs`).
	if skinned_layout(layout) || k.has(mesh_key_morph_targets) {
		defs << deform_dialect_defs()
		if skinned_layout(layout) {
			defs << shader.def_bool('SKINNED', true)
			descriptors << mesh.attribute_joint_index.at_shader_location(6)
			descriptors << mesh.attribute_joint_weight.at_shader_location(7)
		}
		if k.has(mesh_key_morph_targets) {
			defs << shader.def_bool('MORPH_TARGETS', true)
		}
	}
	// The view's effects (Bevy's `DEPTH_PREPASS`, `SCREEN_SPACE_AMBIENT_OCCLUSION`
	// and `CONTACT_SHADOWS`).
	if k.has(mesh_key_depth_prepass) {
		defs << shader.def_bool('DEPTH_PREPASS', true)
	}
	if k.has(mesh_key_screen_space_ambient_occlusion) {
		defs << shader.def_bool('SCREEN_SPACE_AMBIENT_OCCLUSION', true)
	}
	if k.has(mesh_key_contact_shadows) {
		defs << shader.def_bool('CONTACT_SHADOWS', true)
	}
	if k.has(mesh_key_may_discard) {
		defs << shader.def_bool('MAY_DISCARD', true)
	}
	if k.has(mesh_key_area_light_luts) {
		defs << shader.def_bool('AREA_LIGHT_LUTS', true)
	}
	if k.has(mesh_key_pcss) {
		defs << shader.def_bool('PCSS_SAMPLERS_AVAILABLE', true)
	}
	if k.has(mesh_key_light_textures) {
		defs << shader.def_bool('LIGHT_TEXTURES', true)
	}
	if k.has(mesh_key_irradiance_volume) {
		defs << shader.def_bool('IRRADIANCE_VOLUME', true)
	}
	// Bevy's `CLUSTERED_DECALS_ARE_USABLE`.
	if k.has(mesh_key_clustered_decals) {
		defs << shader.def_bool('CLUSTERED_DECALS_ARE_USABLE', true)
	}
	if k.has(mesh_key_atmosphere) {
		defs << shader.def_bool('ATMOSPHERE', true)
	}
	if k.has(mesh_key_visibility_range_dither) {
		defs << shader.def_bool('VISIBILITY_RANGE_DITHER', true)
	}
	// Screen-space transmission (Bevy's `VIEW_TRANSMISSION_TEXTURE` and
	// `SCREEN_SPACE_SPECULAR_TRANSMISSION_BLUR_TAPS`).
	if k.has(mesh_key_view_transmission_texture) {
		defs << shader.def_bool('VIEW_TRANSMISSION_TEXTURE', true)
		defs << shader.def_int('SCREEN_SPACE_SPECULAR_TRANSMISSION_BLUR_TAPS', i32(k.specular_transmission_quality().blur_taps()))
	}
	// In-shader tonemapping: LDR views tonemap in their mesh shaders.
	if m := k.tonemapping() {
		defs << render.tonemap_in_shader_defs(false, m, k.has(mesh_key_deband_dither))
	}
	defs << p.per_object_buffer_defs()
	vb := layout.get_layout(descriptors)!
	blend := k.blend()
	transparent := blend == mesh_key_blend_alpha || blend == mesh_key_blend_premultiplied_alpha
		|| blend == mesh_key_blend_multiply
	blend_state := match blend {
		mesh_key_blend_alpha {
			?render.BlendState(render.BlendState.alpha_blending())
		}
		mesh_key_blend_premultiplied_alpha {
			?render.BlendState(render.BlendState.premultiplied_alpha_blending())
		}
		mesh_key_blend_multiply {
			?render.BlendState(render.BlendState{
				color: render.BlendComponent{
					src_factor: .dst
					dst_factor: .one_minus_src_alpha
				}
				alpha: render.BlendComponent{
					src_factor: .one
					dst_factor: .one_minus_src_alpha
				}
			})
		}
		else {
			none
		}
	}
	mut depth := ?render.DepthStencilState(none)
	if f := k.depth_format() {
		depth = render.DepthStencilState{
			format:              f
			depth_write_enabled: !transparent
			// Reverse-Z (Bevy's `CompareFunction::GreaterEqual`).
			depth_compare:       .greater_equal
		}
	}
	return render.RenderPipelineDescriptor{
		label:         'pbr_mesh_pipeline'
		shader_module: 'pbr::render::mesh'
		shader_defs:   defs
		vertex:        render.VertexState{
			buffers: [vb]
		}
		primitive:     render.PrimitiveState{
			topology:     k.primitive_topology()
			index_format: k.index_format()
			// Bevy's `INVERT_CULLING`: the view swaps front faces.
			front_face:   if k & mesh_key_invert_culling != mesh_key_none { .cw } else { .ccw }
			cull_mode:    render.Face.back
		}
		depth_stencil: depth
		multisample:   render.MultisampleState{
			count:                     k.msaa_samples()
			alpha_to_coverage_enabled: blend == mesh_key_blend_alpha_to_coverage
				&& k.msaa_samples() > 1
		}
		fragment:      render.FragmentState{
			targets: [
				render.ColorTargetState{
					format: k.target_format()
					blend:  blend_state
				},
			]
		}
	}
}

// per_object_buffer_defs returns the mesh bindings' defs for the device:
// PER_OBJECT_BUFFER_BATCH_SIZE on the uniform-batch path (Bevy's
// `MeshPipeline::per_object_buffer_batch_size`, from the device limits;
// the size matches shaders/variants.manifest). Shaders that import the
// mesh bindings need it.
pub fn (p &MeshPipeline) per_object_buffer_defs() []shader.ShaderDefVal {
	if dialect := render.context().shader_dialect() {
		if !dialect.has_storage() {
			return [shader.def_uint('PER_OBJECT_BUFFER_BATCH_SIZE', 64)]
		}
	}
	return []
}

// deform_sampler_slot is the vertex-stage sampler of the GL 4.1 joint and
// morph data textures (pbr::render::deform_textures).
const deform_sampler_slot = 3

// deform_dialect_defs returns SKINS_USE_UNIFORM_BUFFERS on GL 4.1 (Bevy
// sets it on devices without storage buffers), for skinned or morphed
// pipelines: joints and morph data come from data textures there.
fn deform_dialect_defs() []shader.ShaderDefVal {
	if storage_dialect() {
		return []
	}
	return [shader.def_bool('SKINS_USE_UNIFORM_BUFFERS', true)]
}

// storage_dialect reports whether the device's shaders have storage
// buffers (every dialect but GL 4.1), without querying sokol, so it is safe
// before the device exists.
fn storage_dialect() bool {
	if dialect := render.context().shader_dialect() {
		return dialect.has_storage()
	}
	return false
}

// mesh_view_key returns the mesh pipeline key bits of a view: its target
// formats, MSAA, projection and in-shader tonemapping (the entries of
// Bevy's `ViewKeyCache`).
pub fn mesh_view_key(v &render.ExtractedView) MeshPipelineKey {
	// An orthographic projection has w_axis.w == 1 (Bevy's check).
	perspective := v.clip_from_view.w_axis.w != 1
	invert := if v.invert_culling { mesh_key_invert_culling } else { mesh_key_none }
	return MeshPipelineKey(u64(key_from_view(v.format, perspective)) | u64(key_from_tonemapping(v.hdr,
		v.tonemapping, v.deband)) | u64(invert))
}

// render_mesh_instance returns the visible mesh instance of a main entity
// this frame (Bevy's `RenderMeshInstances::render_mesh_queue_data`).
pub fn (st &MeshMaterialState) render_mesh_instance(main_entity_bits u64) ?RenderMeshInstance {
	return st.instances[main_entity_bits] or { return none }
}

// set_mesh_view_bind_group sets the drawn view's uniform blocks, view and
// globals (Bevy's `SetMeshViewBindGroup<0>`); blocks the pipeline's shader
// does not declare are dropped by the pass. Call it from draw functions
// of the phases pbr draws.
pub fn (st &MeshMaterialState) set_mesh_view_bind_group(mut pass render.TrackedRenderPass) {
	pass.set_uniforms(shader.ub_view, st.view_uniform)
	pass.set_uniforms(shader.ub_view_fragment, st.view_uniform)
	pass.set_uniforms(shader.ub_globals, st.globals_uniform)
}

// set_mesh_bind_group binds the mesh uniforms of an item's instances
// (Bevy's `SetMeshBindGroup<2>`): the first instance in uniform block 2,
// and the storage buffer or the uniform batch.
pub fn (st &MeshMaterialState) set_mesh_bind_group(mut pass render.TrackedRenderPass, item &render.PhaseItem) {
	if isnil(st.instance_buffer) {
		return
	}
	mut buf := st.instance_buffer
	buf.bind(mut pass, item.batch_start, item.extra_index)
}

// draw_mesh binds an item's mesh and draws its instances (Bevy's
// `DrawMesh`).
pub fn (st &MeshMaterialState) draw_mesh(mut pass render.TrackedRenderPass, item &render.PhaseItem) render.DrawResult {
	inst := st.instances[item.main_entity.to_bits()] or { return .skip }
	gm := render.render_assets[render.GpuMesh]().get_by_key(inst.mesh_key) or { return .skip }
	if isnil(st.instance_buffer) || item.batch_len() == 0 {
		return .skip
	}
	st.skin_morph.bind(mut pass, &gm)
	mut buf := st.instance_buffer
	render.draw_mesh(mut pass, &gm, item, mut buf)
	return .success
}
