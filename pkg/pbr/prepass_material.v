module pbr

import volery.pkg.math
import volery.pkg.mesh
import volery.pkg.render
import volery.pkg.shader

struct PrepassVertexUniform {
	clip_from_local   [16]f32
	world_from_local  [16]f32
	normal_from_local [16]f32
	options           [4]f32
	clip_from_world   [16]f32
	deform            [4]f32
	// Motion vectors: last frame's clip_from_local (unskinned) and
	// clip_from_world (skinned, with last frame's joints).
	previous_clip_from_local [16]f32
	previous_clip_from_world [16]f32
	// unjittered_from_clip maps this frame's jittered clip positions to
	// unjittered ones (identity without temporal jitter): Bevy's motion
	// vectors use `view.unjittered_clip_from_world`.
	unjittered_from_clip [16]f32
}

struct PrepassMaterialUniform {
	base           [4]f32
	flags          [4]f32
	uv_rows        [4][4]f32
	normal_options [4]f32
}

fn prepass_material_uniform(m &StandardMaterial, normal bool) PrepassMaterialUniform {
	c := m.base_color.to_linear()
	mut rows := [4][4]f32{}
	for i, texture in [m.base_color_texture, m.normal_map_texture] {
		mut transform := m.uv_transform
		mut channel := UvChannel.uv0
		mut present := false
		if t := texture {
			transform = transform * t.transform
			channel = t.channel
			present = true
		}
		tr := transform.to_cols_array()
		rows[i * 2] = [tr[0], tr[2], tr[4], f32(channel)]!
		rows[i * 2 + 1] = [tr[1], tr[3], tr[5],
			if present && (i == 0 || normal) { f32(1) } else { f32(0) }]!
	}
	return PrepassMaterialUniform{
		base:           [c.red, c.green, c.blue, c.alpha]!
		flags:          [f32(m.alpha_mode), m.alpha_cutoff,
			if m.double_sided { f32(1) } else { f32(0) }, 0]!
		uv_rows:        rows
		normal_options: [m.normal_map_scale, if m.flip_normal_map_y { f32(-1) } else { f32(1) },
			0, 0]!
	}
}

fn prepass_vertex_uniform(draw &AuxiliaryMesh, view &render.ExtractedView, previous_clip math.Mat4, previous_world math.Affine3A) !PrepassVertexUniform {
	transform := draw.world_from_local
	if !transform.is_finite() || transform.matrix3.determinant() == 0 {
		return error('prepass: finite invertible mesh transform required')
	}
	world := math.mat4_from_affine3a(transform)
	// Geometry is rasterised with the view's temporal jitter, as in the
	// main pass, so their depths match.
	jittered := view.jittered_clip_from_view()
	clip := jittered * view.world_from_view.inverse()
	if !clip.is_finite() { return error('prepass: finite view projection required') }
	unjitter := if view.temporal_jitter == none {
		math.mat4_identity
	} else {
		view.clip_from_view * jittered.inverse()
	}
	return PrepassVertexUniform{
		clip_from_local:          (clip * world).to_cols_array()
		world_from_local:         world.to_cols_array()
		normal_from_local:        world.inverse().transpose().to_cols_array()
		options:                  [
			if transform.matrix3.determinant() < 0 { f32(-1) } else { f32(1) },
			0,
			0,
			0,
		]!
		clip_from_world:          clip.to_cols_array()
		deform:                   deform_row(draw)
		previous_clip_from_local: (previous_clip * math.mat4_from_affine3a(previous_world)).to_cols_array()
		previous_clip_from_world: previous_clip.to_cols_array()
		unjittered_from_clip:     unjitter.to_cols_array()
	}
}

fn prepass_pipeline_descriptor(gpu &render.GpuMesh, draw &AuxiliaryMesh, normal bool, motion bool) !render.RenderPipelineDescriptor {
	mut attributes := [mesh.attribute_position.at_shader_location(0)]
	mut defs := []shader.ShaderDefVal{}
	if normal {
		if !gpu.layout.contains(mesh.attribute_normal.id) {
			return error('prepass: normal output requires NORMAL')
		}
		attributes << mesh.attribute_normal.at_shader_location(u32(attributes.len))
		defs << shader.def_bool('NORMAL_PREPASS', true)
		if draw.material.normal_map_texture != none && !gpu.layout.contains(mesh.attribute_tangent.id) {
			return error('prepass: normal map requires TANGENT')
		}
	}
	for attribute in [mesh.attribute_uv_0, mesh.attribute_uv_1, mesh.attribute_color,
		mesh.attribute_tangent] {
		if attribute.id == mesh.attribute_tangent.id && !normal { continue }
		if gpu.layout.contains(attribute.id) {
			attributes << attribute.at_shader_location(u32(attributes.len))
			name := if attribute.id == mesh.attribute_uv_0.id {
				'VERTEX_UVS_A'
			} else if attribute.id == mesh.attribute_uv_1.id {
				'VERTEX_UVS_B'
			} else if attribute.id == mesh.attribute_color.id {
				'VERTEX_COLORS'
			} else {
				'VERTEX_TANGENTS'
			}
			defs << shader.def_bool(name, true)
		}
	}
	append_deform_attributes(gpu, mut attributes, mut defs)
	if motion {
		defs << shader.def_bool('MOTION_VECTOR_PREPASS', true)
	}
	for i, slot in [draw.material.base_color_texture, draw.material.normal_map_texture] {
		if i == 0 && !draw.material.alpha_mode.may_discard(1) { continue }
		if i == 1 && !normal { continue }
		if texture := slot {
			id := if texture.channel == .uv1 {
				mesh.attribute_uv_1.id
			} else {
				mesh.attribute_uv_0.id
			}
			if !gpu.layout.contains(id) {
				return error('prepass: texture requires selected UV attribute')
			}
		}
	}
	bias := draw.material.depth_bias
	if !math.Vec2{bias, 0}.is_finite() {
		return error('prepass: finite material depth bias required')
	}
	cull := match draw.material.cull_mode {
		.back { ?render.Face(.back) }
		.front { ?render.Face(.front) }
		.none { none }
	}
	return render.RenderPipelineDescriptor{
		label:         'mesh_prepass'
		shader_module: 'pbr::render::prepass'
		shader_defs:   defs
		vertex:        render.VertexState{ buffers: [gpu.layout.get_layout(attributes)!] }
		primitive:     render.PrimitiveState{
			topology:     gpu.topology
			index_format: if _ := gpu.index_buffer {
				?mesh.IndexFormat(gpu.index_format)
			} else {
				none
			}
			front_face:   if draw.world_from_local.matrix3.determinant() < 0 { .cw } else { .ccw }
			cull_mode:    cull
		}
		depth_stencil: render.DepthStencilState{
			format:              .depth32_float
			depth_write_enabled: true
			depth_compare:       .greater_equal
			bias:                render.DepthBiasState{ constant_f32: bias }
		}
		fragment:      prepass_fragment_state(normal, motion)
	}
}

// prepass_fragment_state is the prepass colour targets: normals (rgba16_float)
// at 0, motion vectors (rg16_float) after them, as Bevy's prepass writes them;
// none for a depth-only prepass.
fn prepass_fragment_state(normal bool, motion bool) ?render.FragmentState {
	mut targets := []render.ColorTargetState{}
	if normal {
		targets << render.ColorTargetState{
			format: .rgba16_float
		}
	}
	if motion {
		targets << render.ColorTargetState{
			format: .rg16_float
		}
	}
	if targets.len == 0 {
		return none
	}
	return render.FragmentState{
		targets: targets
	}
}
