// volery.pkg.shader.compile compiles a composed shader (the annotated GLSL
// `shader.compose` writes) into `shader.ShaderVariant`s at run time, with
// glslang, SPIRV-Tools and SPIRV-Cross. It does what sokol-shdc does for
// those inputs (sokol-tools 8ddcfe3: input.cc, spirv.cc, spirvcross.cc,
// reflection.cc and the bare/yaml generators), so a variant compiled here
// equals the one `tools/shaders.vsh` builds with sokol-shdc: the same
// reflection and byte-identical stage sources (`tools/shader_parity.vsh`).
//
// It is a submodule of `shader` so that only programs compiling shaders
// link the C++ libraries.
module compile

import volery.pkg.shader
import volery.internal.glslang
import volery.internal.spirv_cross as spvc

struct Blob {
	snippet int
	kind    SnippetKind
	words   []u32
	slots   BindSlotMap
}

// compile compiles every program in `source` for `dialect`. `name` names
// the source in error messages. The variants' `module`, `key` and `defs`
// are left for the caller.
pub fn compile(source string, dialect shader.Dialect, name string) ![]shader.ShaderVariant {
	inp := parse_input(source) or { return error('${name}: ${err.msg()}') }
	mut blobs := []Blob{}
	for i, sn in inp.snippets {
		merged := merge_source(inp, sn, dialect)
		stage := match sn.kind {
			.vertex { glslang.Stage.vertex }
			.fragment { glslang.Stage.fragment }
			.compute { glslang.Stage.compute }
		}
		r := glslang.compile(stage, merged, name) or {
			return error('${name} (${sn.name}, ${dialect}): ${err.msg()}')
		}
		slots := new_bind_slot_map(r.bindings, sn.kind, r.max_fs_output_location) or {
			return error('${name} (${sn.name}): ${err.msg()}')
		}
		blobs << Blob{
			snippet: i
			kind:    sn.kind
			words:   r.words
			slots:   slots
		}
	}
	mut sources := map[int]string{}
	mut refls := map[int]StageRefl{}
	for b in blobs {
		sn := inp.snippets[b.snippet]
		refl := reflect(inp, b) or { return error('${name} (${sn.name}): ${err.msg()}') }
		sources[b.snippet] = cross_compile(b, dialect) or {
			return error('${name} (${sn.name}, ${dialect}): ${err.msg()}')
		}
		refls[b.snippet] = refl
	}
	mut out := []shader.ShaderVariant{}
	for p in inp.programs {
		if p.cs_name != '' {
			if dialect == .glsl300es {
				return error('${name} (program ${p.name}): OpenGL ES 3.0 has no compute shaders')
			}
			cs := inp.snippet(p.cs_name) or { return error('${name}: ${p.cs_name} missing') }
			out << compute_variant(p.name, refls[cs], sources[cs], dialect) or {
				return error('${name} (program ${p.name}): ${err.msg()}')
			}
			continue
		}
		vs := inp.snippet(p.vs_name) or { return error('${name}: ${p.vs_name} missing') }
		fs := inp.snippet(p.fs_name) or { return error('${name}: ${p.fs_name} missing') }
		variant := program_variant(p.name, refls[vs], refls[fs], sources[vs], sources[fs],
			dialect) or { return error('${name} (program ${p.name}): ${err.msg()}') }
		check_image_units(variant, dialect) or {
			return error('${name} (program ${p.name}): ${err.msg()}')
		}
		check_es3_storage(variant, dialect) or {
			return error('${name} (program ${p.name}): ${err.msg()}')
		}
		out << variant
	}
	return out
}

// merge_source is the GLSL glslang compiles for one snippet (spirv.cc
// merge_source): a version line, the backend define, the snippet's lines.
fn merge_source(inp &Input, sn &Snippet, dialect shader.Dialect) string {
	mut b := []string{cap: sn.lines.len + 3}
	b << '#version 450'
	b << match dialect {
		.glsl410, .glsl430, .glsl300es { '#define SOKOL_GLSL (1)' }
		.hlsl5 { '#define SOKOL_HLSL (1)' }
		.metal_macos { '#define SOKOL_MSL (1)' }
	}
	for i in sn.lines {
		b << inp.lines[i]
	}
	return b.join('\n') + '\n'
}

fn bool_opt(option int, value bool) spvc.Option {
	return spvc.Option{
		option: option
		value:  if value { u32(1) } else { u32(0) }
	}
}

fn uint_opt(option int, value u32) spvc.Option {
	return spvc.Option{
		option: option
		value:  value
		is_int: true
	}
}

// can_flatten is Spirvcross::can_flatten_uniform_block: every member has
// the same base type, float or int.
fn can_flatten(c spvc.Compiler, ub spvc.Resource) bool {
	mut basic := spvc.BaseType.unknown
	for m in c.type_of(ub.base_type_id).member_types() {
		t := c.type_of(m).base_type()
		if basic == .unknown {
			basic = t
			if basic != .fp32 && basic != .int32 {
				return false
			}
		} else if basic != t {
			return false
		}
	}
	return true
}

fn flatten_uniform_blocks(c spvc.Compiler) ! {
	for ub in c.resources(.uniform_buffer)! {
		if can_flatten(c, ub) {
			c.flatten_buffer_block(ub.id)!
		}
	}
}

// to_combined_image_samplers combines textures with their samplers and
// names each pair `<texture>_<sampler>`, numbering their bindings.
fn to_combined_image_samplers(c spvc.Compiler) ! {
	c.build_combined_image_samplers()!
	mut binding := u32(0)
	for r in c.combined_image_samplers()! {
		c.set_name(r.combined_id, c.name(r.image_id) + '_' + c.name(r.sampler_id))
		c.set_decoration(r.combined_id, spvc.decoration_binding, binding)
		binding++
	}
}

// fix_bind_slots sets each resource's descriptor set and binding to its
// backend slot (spirvcross.cc fix_bind_slots). GL looks uniform blocks,
// textures and samplers up by name, so only storage resources get one.
fn fix_bind_slots(c spvc.Compiler, slots &BindSlotMap, dialect shader.Dialect) ! {
	gl := dialect.is_gl()
	if !gl {
		for r in c.resources(.uniform_buffer)! {
			i := slots.uniform_block_index(r.name)
			if i < 0 {
				return error('no bind slot for uniform block `${r.name}`')
			}
			c.set_decoration(r.id, spvc.decoration_descriptor_set, 0)
			c.set_decoration(r.id, spvc.decoration_binding, u32(ub_slot(slots.uniform_blocks[i],
				dialect)))
		}
		for r in c.resources(.separate_image)! {
			i := slots.view_index(r.name)
			if i < 0 {
				return error('no bind slot for texture `${r.name}`')
			}
			c.set_decoration(r.id, spvc.decoration_descriptor_set, 0)
			c.set_decoration(r.id, spvc.decoration_binding, u32(view_slot(slots.views[i],
				dialect)))
		}
	}
	for typ in [spvc.ResourceType.storage_buffer, .storage_image] {
		for r in c.resources(typ)! {
			i := slots.view_index(r.name)
			if i < 0 {
				return error('no bind slot for `${r.name}`')
			}
			c.set_decoration(r.id, spvc.decoration_descriptor_set, 0)
			c.set_decoration(r.id, spvc.decoration_binding, u32(view_slot(slots.views[i],
				dialect)))
		}
	}
	if !gl {
		for r in c.resources(.separate_sampler)! {
			i := slots.sampler_index(r.name)
			if i < 0 {
				return error('no bind slot for sampler `${r.name}`')
			}
			s := slots.samplers[i]
			n := if dialect == .hlsl5 { s.hlsl_register_s_n } else { s.msl_sampler_n }
			c.set_decoration(r.id, spvc.decoration_descriptor_set, 0)
			c.set_decoration(r.id, spvc.decoration_binding, u32(n))
		}
	}
}

// ub_slot and view_slot are BindSlot::get_slot_by_slang for the backends
// that bind by number.
fn ub_slot(s BindSlot, dialect shader.Dialect) int {
	return if dialect == .hlsl5 { s.hlsl_register_b_n } else { s.msl_buffer_n }
}

fn view_slot(s BindSlot, dialect shader.Dialect) int {
	if dialect.is_gl() {
		return s.glsl_binding_n
	}
	if dialect == .hlsl5 {
		return match s.kind {
			.storage_buffer {
				if s.readonly { s.hlsl_register_t_n } else { s.hlsl_register_u_n }
			}
			.storage_image { s.hlsl_register_u_n }
			else { s.hlsl_register_t_n }
		}
	}
	return match s.kind {
		.storage_buffer { s.msl_buffer_n }
		else { s.msl_texture_n }
	}
}

// cross_compile is spirvcross.cc's to_glsl / to_hlsl / to_msl.
fn cross_compile(b Blob, dialect shader.Dialect) !string {
	mut x := spvc.new_context()!
	defer {
		x.free()
	}
	match dialect {
		.glsl410, .glsl430, .glsl300es {
			c := x.compiler(b.words, .glsl)!
			es := dialect == .glsl300es
			mut opts := [
				bool_opt(spvc.option_emit_line_directives, false),
				uint_opt(spvc.option_glsl_version, match dialect {
					.glsl410 { 410 }
					.glsl300es { 300 }
					else { 430 }
				}),
				bool_opt(spvc.option_glsl_es, es),
				bool_opt(spvc.option_glsl_vulkan_semantics, false),
				bool_opt(spvc.option_glsl_emit_ubo_as_plain_uniforms, true),
				bool_opt(spvc.option_glsl_enable_420pack, false),
				bool_opt(spvc.option_glsl_support_nonzero_base_instance, false),
			]
			if es {
				// sokol-shdc's glsl300es: highp by default in fragment shaders.
				opts << bool_opt(spvc.option_glsl_es_default_float_precision_highp, true)
				opts << bool_opt(spvc.option_glsl_es_default_int_precision_highp, true)
			}
			c.set_options(opts)!
			if es {
				name_es_varyings(c)!
			}
			flatten_uniform_blocks(c)!
			to_combined_image_samplers(c)!
			fix_bind_slots(c, &b.slots, dialect)!
			return c.compile()!
		}
		.hlsl5 {
			c := x.compiler(b.words, .hlsl)!
			c.set_options([
				bool_opt(spvc.option_emit_line_directives, false),
				// sokol-shdc also clears the common `vertex.support_nonzero_base_instance`;
				// the C API takes it on GLSL only, and HLSL output does not read it
				// (`hlsl_support_nonzero_base` below is the one it does).
				uint_opt(spvc.option_hlsl_shader_model, 50),
				bool_opt(spvc.option_hlsl_point_size_compat, true),
				bool_opt(spvc.option_hlsl_support_nonzero_base, false),
			])!
			fix_bind_slots(c, &b.slots, dialect)!
			return c.compile()!
		}
		.metal_macos {
			c := x.compiler(b.words, .msl)!
			c.set_options([
				bool_opt(spvc.option_emit_line_directives, false),
				// Variants are compiled where they run, so an iOS build asks
				// SPIRV-Cross for iOS MSL (sokol-shdc's `metal_ios`).
				uint_opt(spvc.option_msl_platform, $if ios {
					spvc.msl_platform_ios
				} $else {
					spvc.msl_platform_macos
				}),
				bool_opt(spvc.option_msl_enable_decoration_binding, true),
			])!
			fix_bind_slots(c, &b.slots, dialect)!
			return c.compile()!
		}
	}
}

// name_es_varyings names the vertex outputs and fragment inputs after their
// location (`volery_io_<n>`). GLSL ES 3.00 matches varyings between stages
// by name only, and SPIRV-Cross flattens an interface block into
// `<instance>_<member>` varyings there, so blocks whose instance names
// differ per stage (`fullscreen_out` / `fullscreen`, `vertex_output` /
// `mesh`) would not link. Desktop GL matches blocks by type name instead.
fn name_es_varyings(c spvc.Compiler) ! {
	typ := match c.execution_model() {
		spvc.execution_model_vertex { spvc.ResourceType.stage_output }
		spvc.execution_model_fragment { spvc.ResourceType.stage_input }
		else { return }
	}
	for r in c.resources(typ)! {
		if c.has_decoration(r.id, spvc.decoration_location) {
			c.set_name(r.id, 'volery_io_${c.decoration(r.id, spvc.decoration_location)}')
		}
	}
}

// check_es3_storage rejects a GLSL ES 3.00 variant with storage buffers or
// storage images, which OpenGL ES 3.0 lacks (they came with ES 3.1).
// SPIRV-Cross writes them anyway, and the device's GL compiler would refuse
// them at pipeline creation; this names them at variant compile time.
fn check_es3_storage(v shader.ShaderVariant, dialect shader.Dialect) ! {
	if dialect != .glsl300es {
		return
	}
	storage := v.views.filter(it.kind != .texture)
	if storage.len > 0 {
		names := storage.map('${it.name} (${it.kind})').join(', ')
		return error('OpenGL ES 3.0 has no storage buffers or images: ${names}')
	}
}

// gl41_image_units is GL 4.1's per-stage texture image unit count on macOS
// (GL_MAX_TEXTURE_IMAGE_UNITS), sokol's portable limit too.
pub const gl41_image_units = 16

// check_image_units rejects a GLSL 410 or GLSL ES 300 variant whose fragment
// stage needs more than sixteen image units (GL 4.1 on macOS; the OpenGL ES
// 3.0 minimum). On GL every texture-sampler pair is a combined sampler and
// takes one unit, so the pairs are counted.
fn check_image_units(v shader.ShaderVariant, dialect shader.Dialect) ! {
	if dialect !in [.glsl410, .glsl300es] {
		return
	}
	pairs := v.pairs.filter(it.stage == .fragment)
	if pairs.len > gl41_image_units {
		names := pairs.map(it.glsl_name).join(', ')
		api := if dialect == .glsl300es { 'GLES 3.0' } else { 'GL 4.1' }
		return error('the fragment stage samples ${pairs.len} images, ${api} allows ${gl41_image_units}: ${names}')
	}
}
