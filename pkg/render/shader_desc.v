module render

import volery.pkg.shader
import volery.internal.sokol_gfx as sg

// Shaders from the generated variant table (T10) as sokol shaders: the
// variant mirrors `sg_shader_desc`, so this is a field-by-field copy. The
// strings stay alive because the table embeds them for the whole program.

// dialect_for returns the shader dialect a backend runs: GL on macOS stops
// at 4.1. iOS devices and the simulator run the Metal dialect too; its MSL
// is generated for the iOS platform there (`volery.pkg.shader.compile`).
// Android's OpenGL ES 3.0 runs GLSL ES 3.00, compiled on the device.
pub fn dialect_for(b sg.Backend) !shader.Dialect {
	return match b {
		.metal_macos, .metal_ios, .metal_simulator { .metal_macos }
		.d3d11 { .hlsl5 }
		.glcore {
			$if macos {
				shader.Dialect.glsl410
			} $else {
				shader.Dialect.glsl430
			}
		}
		.gles3 { .glsl300es }
		else { error('render: no shader dialect for backend ${b}') }
	}
}

fn stage(s shader.ShaderStage) sg.ShaderStage {
	return match s {
		.none { .none }
		.vertex { .vertex }
		.fragment { .fragment }
		.compute { .compute }
	}
}

fn stage_func(f shader.StageFunc) C.sg_shader_function {
	if f.is_empty() {
		return C.sg_shader_function{}
	}
	mut out := C.sg_shader_function{
		source: &char(f.source.str)
		entry:  &char(f.entry.str)
	}
	if f.d3d11_target != '' {
		out.d3d11_target = &char(f.d3d11_target.str)
	}
	return out
}

fn cstr(s string) &char {
	return if s == '' { unsafe { nil } } else { &char(s.str) }
}

// storage_access_format maps a storage image's access format name (as
// `pkg/shader/compile` reflects it) to sokol's pixel format.
fn storage_access_format(name string) ?sg.PixelFormat {
	return match name {
		'rgba32f' { sg.PixelFormat.rgba32f }
		'rgba16f' { .rgba16f }
		'r32f' { .r32f }
		'rgba8' { .rgba8 }
		'r16f' { .r16f }
		'rg16f' { .rg16f }
		'r32si' { .r32si }
		'rgba32ui' { .rgba32ui }
		'r32ui' { .r32ui }
		'r16ui' { .r16ui }
		else { none }
	}
}

// shader_desc builds the sokol description of a variant.
pub fn shader_desc(v &shader.ShaderVariant) !&sg.ShaderDesc {
	mut d := &sg.ShaderDesc{
		vertex_func:   stage_func(v.vertex)
		fragment_func: stage_func(v.fragment)
		compute_func:  stage_func(v.compute)
		label:         cstr(v.module)
	}
	for a in v.attrs {
		if a.slot < 0 || a.slot >= sg.max_vertex_attributes {
			return error('render: ${v.module}: vertex attribute slot ${a.slot} out of range')
		}
		d.attrs[a.slot] = C.sg_shader_vertex_attr{
			base_type:      match a.base_type {
				.float { sg.ShaderAttrBaseType.float }
				.sint { .sint }
				.uint { .uint }
			}
			glsl_name:      cstr(a.glsl_name)
			hlsl_sem_name:  cstr(a.hlsl_sem_name)
			hlsl_sem_index: u8(a.hlsl_sem_index)
		}
	}
	for ub in v.uniform_blocks {
		if ub.slot < 0 || ub.slot >= sg.max_uniformblock_bindslots {
			return error('render: ${v.module}: uniform block slot ${ub.slot} out of range')
		}
		if ub.glsl_uniforms.len > sg.max_uniformblock_members {
			return error('render: ${v.module}: uniform block ${ub.struct_name} has ${ub.glsl_uniforms.len} members (sokol allows ${sg.max_uniformblock_members})')
		}
		mut b := C.sg_shader_uniform_block{
			stage:             stage(ub.stage)
			size:              u32(ub.size)
			hlsl_register_b_n: u8(ub.hlsl_register_b_n)
			msl_buffer_n:      u8(ub.msl_buffer_n)
			layout:            .std140
		}
		for i, u in ub.glsl_uniforms {
			b.glsl_uniforms[i] = C.sg_glsl_shader_uniform{
				@type:       unsafe { sg.UniformType(int(u.typ)) }
				array_count: u16(u.array_count)
				glsl_name:   cstr(u.glsl_name)
			}
		}
		d.uniform_blocks[ub.slot] = b
	}
	for sv in v.views {
		if sv.slot < 0 || sv.slot >= sg.max_view_bindslots {
			return error('render: ${v.module}: view slot ${sv.slot} out of range')
		}
		match sv.kind {
			.texture {
				d.views[sv.slot].texture = C.sg_shader_texture_view{
					stage:             stage(sv.stage)
					image_type:        match sv.image_type {
						.dim_2d { sg.ImageType._2d }
						.cube { .cube }
						.dim_3d { ._3d }
						.array { .array }
					}
					sample_type:       match sv.sample_type {
						.float { sg.ImageSampleType.float }
						.unfilterable_float { .unfilterable_float }
						.sint { .sint }
						.uint { .uint }
						.depth { .depth }
					}
					multisampled:      sv.multisampled
					hlsl_register_t_n: u8(sv.hlsl_register_t_n)
					msl_texture_n:     u8(sv.msl_texture_n)
				}
			}
			.storage_buffer {
				d.views[sv.slot].storage_buffer = C.sg_shader_storage_buffer_view{
					stage:             stage(sv.stage)
					readonly:          sv.readonly
					hlsl_register_t_n: u8(sv.hlsl_register_t_n)
					hlsl_register_u_n: u8(sv.hlsl_register_u_n)
					msl_buffer_n:      u8(sv.msl_buffer_n)
					glsl_binding_n:    u8(sv.glsl_binding_n)
				}
			}
			.storage_image {
				d.views[sv.slot].storage_image = C.sg_shader_storage_image_view{
					stage:             stage(sv.stage)
					image_type:        match sv.image_type {
						.dim_2d { sg.ImageType._2d }
						.cube { .cube }
						.dim_3d { ._3d }
						.array { .array }
					}
					access_format:     storage_access_format(sv.access_format) or {
						return error('render: ${v.module}: storage image `${sv.name}` has unsupported access format `${sv.access_format}`')
					}
					writeonly:         sv.writeonly
					hlsl_register_u_n: u8(sv.hlsl_register_u_n)
					msl_texture_n:     u8(sv.msl_texture_n)
					glsl_binding_n:    u8(sv.glsl_binding_n)
				}
			}
		}
	}
	for s in v.samplers {
		if s.slot < 0 || s.slot >= sg.max_sampler_bindslots {
			return error('render: ${v.module}: sampler slot ${s.slot} out of range')
		}
		d.samplers[s.slot] = C.sg_shader_sampler{
			stage:             stage(s.stage)
			sampler_type:      match s.sampler_type {
				.filtering { sg.SamplerType.filtering }
				.nonfiltering { .nonfiltering }
				.comparison { .comparison }
			}
			hlsl_register_s_n: u8(s.hlsl_register_s_n)
			msl_sampler_n:     u8(s.msl_sampler_n)
		}
	}
	if v.workgroup_size.len == 3 {
		d.mtl_threads_per_threadgroup = C.sg_mtl_shader_threads_per_threadgroup{
			x: v.workgroup_size[0]
			y: v.workgroup_size[1]
			z: v.workgroup_size[2]
		}
	}
	if v.pairs.len > sg.max_texture_sampler_pairs {
		return error('render: ${v.module}: too many texture-sampler pairs')
	}
	for i, p in v.pairs {
		d.texture_sampler_pairs[i] = C.sg_shader_texture_sampler_pair{
			stage:        stage(p.stage)
			view_slot:    u8(p.view_slot)
			sampler_slot: u8(p.sampler_slot)
			glsl_name:    cstr(p.glsl_name)
		}
	}
	return d
}

// ShaderVariants looks shader variants up for the device's backend.
pub struct ShaderVariants {
pub:
	table   shader.VariantTable
	dialect shader.Dialect
}

// make_shader creates the sokol shader of `module` with `defs`.
pub fn (s &ShaderVariants) make_shader(module string, defs []shader.ShaderDefVal) !sg.Shader {
	v := s.table.get(module, s.dialect, defs)!
	d := shader_desc(v)!
	h := sg.make_shader(d)
	if sg.query_shader_state(h) != .valid {
		return error('render: creating shader ${module} [${v.defs}] failed')
	}
	return h
}
