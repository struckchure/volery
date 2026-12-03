module render

import strings
import volery.pkg.mesh
import volery.pkg.shader as shaders
import volery.internal.sokol_gfx as sg

// Render pipeline descriptors (Bevy's `RenderPipelineDescriptor` and the
// wgpu state structs it holds), mapped onto one `sg.PipelineDesc`. sokol
// has one shader program per pipeline instead of separate vertex and
// fragment modules, and its index format is part of the pipeline, so the
// descriptor names one shader and carries `primitive.index_format`.
// Shaders are compiled at build time (T10): a descriptor names a compiled
// variant by module and defs (Bevy's `shader` and `shader_defs`), or holds
// a ready `sg.Shader` or the descriptor function sokol-shdc generates; the
// cache makes the shader once.

// ShaderDescFn returns a shader's descriptor for a backend (the
// `<name>_shader_desc(sg_backend)` function sokol-shdc generates).
pub type ShaderDescFn = fn (backend sg.Backend) &sg.ShaderDesc

// FrontFace is the winding of front-facing triangles.
pub enum FrontFace {
	ccw
	cw
}

// Face is a triangle face, for culling.
pub enum Face {
	front
	back
}

// PrimitiveState is how vertices form primitives (wgpu's
// `PrimitiveState`). `index_format` is the index buffer's format for
// indexed draws (sokol bakes it into the pipeline); none draws
// non-indexed.
pub struct PrimitiveState {
pub:
	topology     mesh.PrimitiveTopology = .triangle_list
	index_format ?mesh.IndexFormat
	front_face   FrontFace = .ccw
	cull_mode    ?Face
}

// StencilOperation is what a stencil test does to the stored value.
pub enum StencilOperation {
	keep
	zero
	replace
	invert
	increment_clamp
	decrement_clamp
	increment_wrap
	decrement_wrap
}

// StencilFaceState is the stencil test of one face.
pub struct StencilFaceState {
pub:
	compare       CompareFunction  = .always
	fail_op       StencilOperation = .keep
	depth_fail_op StencilOperation = .keep
	pass_op       StencilOperation = .keep
}

// StencilState is the stencil test. sokol bakes the reference value into
// the pipeline (wgpu sets it on the pass).
pub struct StencilState {
pub:
	front      StencilFaceState
	back       StencilFaceState
	read_mask  u8
	write_mask u8
	reference  u8
}

// is_enabled reports whether the stencil test does anything (wgpu's rule).
pub fn (s &StencilState) is_enabled() bool {
	return s.front != StencilFaceState{} || s.back != StencilFaceState{}
		|| (s.read_mask != 0 && s.write_mask != 0)
}

// DepthBiasState is the depth bias of a pipeline.
pub struct DepthBiasState {
pub:
	constant int
	// Sokol accepts fractional bias. Preserve the integer API for existing
	// clients, but let physical materials author an exact finite f32 override.
	constant_f32 ?f32
	slope_scale  f32
	clamp        f32
}

// effective_constant resolves the optional fractional override or legacy integer.
pub fn (bias &DepthBiasState) effective_constant() f32 {
	return bias.constant_f32 or { f32(bias.constant) }
}

// key preserves the exact GPU bias values in pipeline cache identity.
pub fn (bias &DepthBiasState) key() string {
	constant := bias.effective_constant()
	return '${f32_bits(if constant == 0 { f32(0) } else { constant })}:${f32_bits(bias.slope_scale)}:${f32_bits(bias.clamp)}'
}

// DepthStencilState is the depth and stencil state (wgpu's
// `DepthStencilState`).
pub struct DepthStencilState {
pub:
	format              TextureFormat = .depth32_float
	depth_write_enabled bool
	depth_compare       CompareFunction = .always
	stencil             StencilState
	bias                DepthBiasState
}

// MultisampleState is the sample count (wgpu's `MultisampleState`).
pub struct MultisampleState {
pub:
	count                     int = 1
	alpha_to_coverage_enabled bool
}

// BlendFactor is a blend factor (wgpu's names).
pub enum BlendFactor {
	zero
	one
	src
	one_minus_src
	src_alpha
	one_minus_src_alpha
	dst
	one_minus_dst
	dst_alpha
	one_minus_dst_alpha
	src_alpha_saturated
	constant
	one_minus_constant
}

// BlendOperation combines source and destination.
pub enum BlendOperation {
	add
	subtract
	reverse_subtract
	min
	max
}

// BlendComponent is the blend of the colour or the alpha channel.
pub struct BlendComponent {
pub:
	src_factor BlendFactor    = .one
	dst_factor BlendFactor    = .zero
	operation  BlendOperation = .add
}

// BlendState is a colour target's blend (wgpu's `BlendState`).
pub struct BlendState {
pub:
	color BlendComponent
	alpha BlendComponent
}

// BlendState.replace overwrites the target (wgpu's `REPLACE`).
pub fn BlendState.replace() BlendState {
	return BlendState{}
}

// BlendState.alpha_blending is straight alpha blending (wgpu's
// `ALPHA_BLENDING`).
pub fn BlendState.alpha_blending() BlendState {
	return BlendState{
		color: BlendComponent{
			src_factor: .src_alpha
			dst_factor: .one_minus_src_alpha
		}
		alpha: BlendComponent{
			src_factor: .one
			dst_factor: .one_minus_src_alpha
		}
	}
}

// BlendState.premultiplied_alpha_blending blends premultiplied colours
// (wgpu's `PREMULTIPLIED_ALPHA_BLENDING`).
pub fn BlendState.premultiplied_alpha_blending() BlendState {
	c := BlendComponent{
		src_factor: .one
		dst_factor: .one_minus_src_alpha
	}
	return BlendState{
		color: c
		alpha: c
	}
}

// ColorWrites are the channels a colour target writes.
@[flag]
pub enum ColorWrites {
	red
	green
	blue
	alpha
}

// ColorTargetState is one colour attachment's format, blend and mask.
pub struct ColorTargetState {
pub:
	format     TextureFormat = .rgba8_unorm_srgb
	blend      ?BlendState
	write_mask ColorWrites = .red | .green | .blue | .alpha
}

// VertexState lists the vertex buffers a pipeline reads; attribute
// `shader_location`s are sokol's vertex attribute slots.
pub struct VertexState {
pub:
	buffers []mesh.VertexBufferLayout
}

// FragmentState lists the colour targets.
pub struct FragmentState {
pub:
	targets []ColorTargetState
}

// RenderPipelineDescriptor describes a render pipeline (Bevy's
// `RenderPipelineDescriptor`). Set `shader_module` (with `shader_defs`),
// `shader` or `shader_desc`. A pipeline without `fragment` writes depth
// only.
pub struct RenderPipelineDescriptor {
pub:
	label string
	// shader_module and shader_defs name a compiled variant of the program's
	// or the engine's tables (`RenderContext.cached_shader`): Bevy's
	// `vertex.shader` / `fragment.shader` and their `shader_defs`, one sokol
	// program for both stages.
	shader_module string
	shader_defs   []shaders.ShaderDefVal
	shader        sg.Shader
	shader_desc   ?ShaderDescFn
	vertex        VertexState
	primitive     PrimitiveState
	depth_stencil ?DepthStencilState
	multisample   MultisampleState
	fragment      ?FragmentState
}

// key returns a string identifying the descriptor, so equal descriptors
// share one cached pipeline. Called only when a pipeline is queued.
pub fn (d &RenderPipelineDescriptor) key() string {
	mut b := strings.new_builder(128)
	b.write_string('${d.label}|${d.shader.id}|')
	if d.shader_module != '' {
		b.write_string('${d.shader_module}[${shaders.defs_string(d.shader_defs)}]|')
	}
	if f := d.shader_desc {
		b.write_string('${u64(voidptr(f))}')
	}
	for l in d.vertex.buffers {
		b.write_string('|v${l.array_stride}:${int(l.step_mode)}')
		for a in l.attributes {
			b.write_string(',${int(a.format)}@${a.offset}#${a.shader_location}')
		}
	}
	p := d.primitive
	b.write_string('|p${int(p.topology)}:${int(p.front_face)}')
	if f := p.index_format {
		b.write_string(':i${int(f)}')
	}
	if c := p.cull_mode {
		b.write_string(':c${int(c)}')
	}
	if ds := d.depth_stencil {
		b.write_string('|d${int(ds.format)}:${ds.depth_write_enabled}:${int(ds.depth_compare)}:${ds.stencil}')
		b.write_string('|bias${ds.bias.key()}')
	}
	b.write_string('|m${d.multisample.count}:${d.multisample.alpha_to_coverage_enabled}')
	if f := d.fragment {
		for t in f.targets {
			b.write_string('|t${int(t.format)}:${int(t.write_mask)}')
			if bl := t.blend {
				b.write_string(':${bl}')
			}
		}
	} else {
		b.write_string('|nofrag')
	}
	return b.str()
}

// to_sg maps the descriptor onto sokol's pipeline description, with
// `shader` as the program. The label must outlive the description.
pub fn (d &RenderPipelineDescriptor) to_sg(shader sg.Shader) !sg.PipelineDesc {
	mut desc := sg.PipelineDesc{
		shader:         shader
		primitive_type: primitive_type(d.primitive.topology)
		sample_count:   d.multisample.count
		label:          &char(d.label.str)
	}
	desc.alpha_to_coverage_enabled = d.multisample.alpha_to_coverage_enabled
	if d.vertex.buffers.len > sg.max_vertexbuffer_bindslots {
		return error('render: pipeline `${d.label}` has ${d.vertex.buffers.len} vertex buffers, sokol allows ${sg.max_vertexbuffer_bindslots}')
	}
	mut used := u32(0)
	for bi, l in d.vertex.buffers {
		desc.layout.buffers[bi].stride = int(l.array_stride)
		desc.layout.buffers[bi].step_func = if l.step_mode == .instance {
			sg.VertexStep.instance
		} else {
			sg.VertexStep.vertex
		}
		for a in l.attributes {
			loc := int(a.shader_location)
			if loc >= sg.max_vertex_attributes {
				return error("render: pipeline `${d.label}`: shader location ${loc} is past sokol's ${sg.max_vertex_attributes} attributes")
			}
			desc.layout.attrs[loc].buffer_index = bi
			desc.layout.attrs[loc].offset = int(a.offset)
			desc.layout.attrs[loc].format = vertex_format(a.format)!
			used |= u32(1) << loc
		}
	}
	// sokol needs attribute slots without gaps; wgpu, which Bevy's fixed
	// mesh locations assume, does not (a sprite quad has position at 0 and
	// uv_0 at 2, no normal at 1). Fill each gap below the highest location
	// with a float read of buffer 0 at offset 0: the shader declares no
	// input there, so every backend ignores it.
	if used != 0 {
		for loc := 0; used >> loc != 0; loc++ {
			if used & (u32(1) << loc) == 0 {
				desc.layout.attrs[loc].buffer_index = 0
				desc.layout.attrs[loc].offset = 0
				desc.layout.attrs[loc].format = .float
			}
		}
	}
	desc.index_type = if f := d.primitive.index_format {
		if f == .uint16 { sg.IndexType.uint16 } else { sg.IndexType.uint32 }
	} else {
		sg.IndexType.none
	}
	desc.cull_mode = if c := d.primitive.cull_mode {
		if c == .front { sg.CullMode.front } else { sg.CullMode.back }
	} else {
		sg.CullMode.none
	}
	// GL vertex shaders flip clip-space y (D18), which mirrors every
	// triangle's winding on screen, so GL swaps the front face (as wgpu's GL
	// backend does).
	ccw := (d.primitive.front_face == .ccw) != gl_y_flipped()
	desc.face_winding = if ccw { sg.FaceWinding.ccw } else { sg.FaceWinding.cw }
	if ds := d.depth_stencil {
		desc.depth.pixel_format = ds.format.pixel_format()
		desc.depth.compare = ds.depth_compare.sg()
		desc.depth.write_enabled = ds.depth_write_enabled
		desc.depth.bias = ds.bias.effective_constant()
		desc.depth.bias_slope_scale = ds.bias.slope_scale
		desc.depth.bias_clamp = ds.bias.clamp
		s := ds.stencil
		if s.is_enabled() {
			desc.stencil.enabled = true
			desc.stencil.front = stencil_face(s.front)
			desc.stencil.back = stencil_face(s.back)
			desc.stencil.read_mask = s.read_mask
			desc.stencil.write_mask = s.write_mask
			desc.stencil.ref = s.reference
		}
	} else {
		desc.depth.pixel_format = .none
		desc.depth.compare = .always
	}
	if f := d.fragment {
		if f.targets.len > sg.max_color_attachments {
			return error('render: pipeline `${d.label}` has ${f.targets.len} colour targets, sokol allows ${sg.max_color_attachments}')
		}
		desc.color_count = f.targets.len
		for i, t in f.targets {
			desc.colors[i].pixel_format = t.format.pixel_format()
			desc.colors[i].write_mask = color_mask(t.write_mask)
			if bl := t.blend {
				desc.colors[i].blend = C.sg_blend_state{
					enabled:          true
					src_factor_rgb:   blend_factor(bl.color.src_factor)
					dst_factor_rgb:   blend_factor(bl.color.dst_factor)
					op_rgb:           blend_op(bl.color.operation)
					src_factor_alpha: blend_factor(bl.alpha.src_factor)
					dst_factor_alpha: blend_factor(bl.alpha.dst_factor)
					op_alpha:         blend_op(bl.alpha.operation)
				}
			}
		}
	} else {
		desc.color_count = 0
	}
	// Sokol defaults a zero count back to one unless the first format is NONE.
	// This applies both to absent fragment state and an explicitly empty list.
	if desc.color_count == 0 {
		desc.colors[0].pixel_format = .none
	}
	return desc
}

fn primitive_type(t mesh.PrimitiveTopology) sg.PrimitiveType {
	return match t {
		.point_list { .points }
		.line_list { .lines }
		.line_strip { .line_strip }
		.triangle_list { .triangles }
		.triangle_strip { .triangle_strip }
	}
}

// vertex_format maps a mesh vertex format to sokol's; two-component 8-bit
// formats have no sokol equivalent.
pub fn vertex_format(f mesh.VertexFormat) !sg.VertexFormat {
	return match f {
		.float32 { .float }
		.float32x2 { .float2 }
		.float32x3 { .float3 }
		.float32x4 { .float4 }
		.uint32 { .uint }
		.uint32x2 { .uint2 }
		.uint32x3 { .uint3 }
		.uint32x4 { .uint4 }
		.sint32 { .int }
		.sint32x2 { .int2 }
		.sint32x3 { .int3 }
		.sint32x4 { .int4 }
		.uint16x2 { .ushort2 }
		.uint16x4 { .ushort4 }
		.sint16x2 { .short2 }
		.sint16x4 { .short4 }
		.unorm16x2 { .ushort2n }
		.unorm16x4 { .ushort4n }
		.snorm16x2 { .short2n }
		.snorm16x4 { .short4n }
		.float16x2 { .half2 }
		.float16x4 { .half4 }
		.uint8x4 { .ubyte4 }
		.sint8x4 { .byte4 }
		.unorm8x4 { .ubyte4n }
		.snorm8x4 { .byte4n }
		.uint8x2, .sint8x2, .unorm8x2, .snorm8x2 {
			return error('render: vertex format ${f} has no sokol equivalent')
		}
	}
}

fn stencil_op(o StencilOperation) sg.StencilOp {
	return match o {
		.keep { .keep }
		.zero { .zero }
		.replace { .replace }
		.invert { .invert }
		.increment_clamp { .incr_clamp }
		.decrement_clamp { .decr_clamp }
		.increment_wrap { .incr_wrap }
		.decrement_wrap { .decr_wrap }
	}
}

fn stencil_face(f StencilFaceState) C.sg_stencil_face_state {
	return C.sg_stencil_face_state{
		compare:       f.compare.sg()
		fail_op:       stencil_op(f.fail_op)
		depth_fail_op: stencil_op(f.depth_fail_op)
		pass_op:       stencil_op(f.pass_op)
	}
}

fn blend_factor(f BlendFactor) sg.BlendFactor {
	return match f {
		.zero { .zero }
		.one { .one }
		.src { .src_color }
		.one_minus_src { .one_minus_src_color }
		.src_alpha { .src_alpha }
		.one_minus_src_alpha { .one_minus_src_alpha }
		.dst { .dst_color }
		.one_minus_dst { .one_minus_dst_color }
		.dst_alpha { .dst_alpha }
		.one_minus_dst_alpha { .one_minus_dst_alpha }
		.src_alpha_saturated { .src_alpha_saturated }
		.constant { .blend_color }
		.one_minus_constant { .one_minus_blend_color }
	}
}

fn blend_op(o BlendOperation) sg.BlendOp {
	return match o {
		.add { .add }
		.subtract { .subtract }
		.reverse_subtract { .reverse_subtract }
		.min { .min }
		.max { .max }
	}
}

// color_mask maps write flags onto sokol's mask (bits r=1, g=2, b=4, a=8;
// nothing written is sokol's `none`).
fn color_mask(w ColorWrites) sg.ColorMask {
	bits := int(w)
	if bits == 0 {
		return .none
	}
	return unsafe { sg.ColorMask(bits) }
}
