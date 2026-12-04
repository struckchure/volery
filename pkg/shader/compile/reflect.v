module compile

import volery.pkg.shader
import volery.internal.spirv_cross as spvc

// Per-stage reflection (reflection.cc parse_snippet_reflection) and the
// program's `shader.ShaderVariant` (Reflection::build, merge_bindings and
// the bare/yaml generators, as `shader.parse_reflection` reads them back).

struct AttrRefl {
	slot      int
	name      string
	base_type shader.AttrBaseType
}

struct UbItem {
	name        string
	typ         shader.UniformType
	array_count int
	offset      int
}

struct UbRefl {
	slot      int
	name      string
	inst_name string
	size      int // rounded up to 16
	flattened bool
	flat_type shader.UniformType // the vec4/ivec4 of a flattened block
	items     []UbItem
	bind      BindSlot
}

struct SbufRefl {
	slot     int
	name     string
	readonly bool
	bind     BindSlot
}

struct SimgRefl {
	slot          int
	name          string
	image_type    shader.ImageType
	access_format string
	writeonly     bool
	bind          BindSlot
}

struct TexRefl {
	slot         int
	name         string
	image_type   shader.ImageType
	sample_type  shader.SampleType
	multisampled bool
	bind         BindSlot
}

struct SmpRefl {
	slot         int
	name         string
	sampler_type shader.SamplerType
	bind         BindSlot
}

struct PairRefl {
	name         string
	texture_name string
	sampler_name string
}

struct StageRefl {
	stage    shader.ShaderStage
	entry    string
	inputs   []AttrRefl
	ubs      []UbRefl
	sbufs    []SbufRefl
	simgs    []SimgRefl
	textures []TexRefl
	samplers []SmpRefl
	pairs    []PairRefl
	// local_size is a compute stage's workgroup size.
	local_size []int
}

// sokol_type is reflection.cc's type tables: (base type, columns, vector
// size) to the uniform type sokol can upload, `invalid` for the rest.
fn sokol_type(t spvc.Type) shader.UniformType {
	cols, vec := t.columns(), t.vector_size()
	return match t.base_type() {
		.fp32 {
			if cols == 1 {
				match vec {
					1 { shader.UniformType.float }
					2 { .float2 }
					3 { .float3 }
					4 { .float4 }
					else { .invalid }
				}
			} else if cols == 4 && vec == 4 {
				.mat4
			} else {
				.invalid
			}
		}
		.int32 {
			if cols == 1 {
				match vec {
					1 { shader.UniformType.int }
					2 { .int2 }
					3 { .int3 }
					4 { .int4 }
					else { .invalid }
				}
			} else {
				.invalid
			}
		}
		else {
			.invalid
		}
	}
}

// attr_base_type is Type::basetype() as `shader.parse_reflection` reads it:
// Int and UInt, else float (bool, matrices).
fn attr_base_type(t spvc.Type) shader.AttrBaseType {
	if t.columns() < 1 || t.columns() > 4 || t.vector_size() < 1 || t.vector_size() > 4 {
		return .float
	}
	return match t.base_type() {
		.int32 { .sint }
		.uint32 { .uint }
		else { .float }
	}
}

// validate is spirvcross.cc's validate_resource_restrictions for what
// volery uses: uniform block member types, storage buffer layout and
// access, no storage images outside compute, separate textures and
// samplers only.
fn validate(c spvc.Compiler) ! {
	for ub in c.resources(.uniform_buffer)! {
		for m in c.type_of(ub.base_type_id).member_types() {
			t := c.type_of(m)
			if t.base_type() != .fp32 && t.base_type() != .int32 {
				return error("uniform block '${ub.name}': uniform blocks can only contain float or int base types")
			}
			arr := t.array()
			if arr.len > 0 {
				if t.vector_size() != 4 {
					return error("uniform block '${ub.name}': arrays must be of type vec4[], ivec4[] or mat4[]")
				}
				if arr.len > 1 {
					return error("uniform block '${ub.name}': arrays must be 1-dimensional")
				}
			}
		}
	}
	for sb in c.resources(.storage_buffer)! {
		members := c.type_of(sb.base_type_id).member_types()
		mut valid := false
		if members.len == 1 {
			item := c.type_of(members[0])
			arr := item.array()
			valid = item.base_type() == .struct && arr.len == 1 && arr[0] == 0
		}
		if !valid {
			return error("storage buffer '${sb.name}': must contain exactly one flexible array of a struct")
		}
		if c.execution_model() == spvc.execution_model_vertex
			&& !c.buffer_block_has(sb.id, spvc.decoration_non_writable)! {
			return error("storage buffer '${sb.name}': only 'readonly' SSBOs are allowed in vertex-shaders")
		}
	}
	for si in c.resources(.storage_image)! {
		if c.execution_model() != spvc.execution_model_glcompute {
			return error("storage image '${si.name}': storage images are only allowed in compute-shaders")
		}
	}
	for tex in c.resources(.separate_image)! {
		image_type(c.type_of(tex.type_id)) or {
			return error("texture '${tex.name}': unsupported texture type (must be texture2D[MS], texture3D, textureCube or texture2DArray)")
		}
	}
	sampled := c.resources(.sampled_image)!
	if sampled.len > 0 {
		return error("combined image sampler '${sampled[0].name}' detected, please use separate textures and samplers")
	}
}

fn image_type(t spvc.Type) ?shader.ImageType {
	if t.image_arrayed() {
		if t.image_dim() == spvc.dim_2d {
			return .array
		}
		return none
	}
	return match t.image_dim() {
		spvc.dim_2d { .dim_2d }
		spvc.dim_cube { .cube }
		spvc.dim_3d { .dim_3d }
		else { none }
	}
}

fn sample_type_of(name string) shader.SampleType {
	return match name {
		'unfilterable_float' { .unfilterable_float }
		'sint' { .sint }
		'uint' { .uint }
		'depth' { .depth }
		else { .float }
	}
}

fn sampler_type_of(name string) shader.SamplerType {
	return match name {
		'nonfiltering' { .nonfiltering }
		'comparison' { .comparison }
		else { .filtering }
	}
}

// reflect reads one stage's reflection from the GLSL compiler sokol-shdc
// sets up for it (spirvcross.cc parse_reflection: GLSL 430, plain
// uniforms, flattened blocks, combined samplers, compiled).
fn reflect(inp &Input, b Blob) !StageRefl {
	mut x := spvc.new_context()!
	defer {
		x.free()
	}
	{
		v := x.compiler(b.words, .glsl)!
		validate(v)!
	}
	c := x.compiler(b.words, .glsl)!
	c.set_options([
		bool_opt(spvc.option_emit_line_directives, false),
		uint_opt(spvc.option_glsl_version, 430),
		bool_opt(spvc.option_glsl_es, false),
		bool_opt(spvc.option_glsl_vulkan_semantics, false),
		bool_opt(spvc.option_glsl_enable_420pack, false),
		bool_opt(spvc.option_glsl_emit_ubo_as_plain_uniforms, true),
	])!
	flatten_uniform_blocks(c)!
	to_combined_image_samplers(c)!
	c.compile()!
	comparisons := spvc.comparison_ids(b.words)!
	stage := match b.kind {
		.vertex { shader.ShaderStage.vertex }
		.fragment { .fragment }
		.compute { .compute }
	}
	mut inputs := []AttrRefl{}
	for r in c.resources(.stage_input)! {
		inputs << AttrRefl{
			slot:      int(c.decoration(r.id, spvc.decoration_location))
			name:      r.name
			base_type: attr_base_type(c.type_of(r.type_id))
		}
	}
	inputs.sort(a.slot < b.slot)
	mut ubs := []UbRefl{}
	for r in c.resources(.uniform_buffer)! {
		slot := b.slots.uniform_block_index(r.name)
		if slot < 0 {
			return error("no binding found for uniformblock '${r.name}' (might be unused in shader code?)")
		}
		t := c.type_of(r.base_type_id)
		if t.base_type() != .struct {
			return error('toplevel item ${r.name} is not a struct')
		}
		size := c.struct_size_runtime_array(t, 1)!
		members := t.member_types()
		mut items := []UbItem{}
		for i, m in members {
			mt := c.type_of(m)
			arr := mt.array()
			if arr.len > 1 {
				return error('arrays of arrays are not supported (struct item ${c.member_name(r.base_type_id, u32(i))})')
			}
			items << UbItem{
				name:        c.member_name(r.base_type_id, u32(i))
				typ:         sokol_type(mt)
				array_count: if arr.len == 1 { int(arr[0]) } else { 0 }
				offset:      c.struct_member_offset(t, i)!
			}
		}
		flattened := can_flatten(c, r)
		mut flat_type := shader.UniformType.invalid
		if flattened && members.len > 0 {
			flat_type = match sokol_type(c.type_of(members[0])) {
				.float, .float2, .float3, .float4, .mat4 { .float4 }
				.int, .int2, .int3, .int4 { .int4 }
				else { .invalid }
			}
		}
		mut inst := c.name(r.id)
		if inst == '' {
			inst = spvc.fallback_name(r.id)
		}
		ubs << UbRefl{
			slot:      slot
			name:      r.name
			inst_name: inst
			size:      (size + 15) / 16 * 16
			flattened: flattened
			flat_type: flat_type
			items:     items
			bind:      b.slots.uniform_blocks[slot]
		}
	}
	mut sbufs := []SbufRefl{}
	for r in c.resources(.storage_buffer)! {
		slot := b.slots.view_index(r.name)
		if slot < 0 {
			return error("no binding found for storagebuffer '${r.name}' (might be unused in shader code?)")
		}
		sbufs << SbufRefl{
			slot:     slot
			name:     r.name
			readonly: c.buffer_block_has(r.id, spvc.decoration_non_writable)!
			bind:     b.slots.views[slot]
		}
	}
	mut simgs := []SimgRefl{}
	for r in c.resources(.storage_image)! {
		slot := b.slots.view_index(r.name)
		if slot < 0 {
			return error("no binding found for storageimage '${r.name}' (might be unused in shader code?)")
		}
		t := c.type_of(r.type_id)
		simgs << SimgRefl{
			slot:          slot
			name:          r.name
			image_type:    image_type(t) or {
				return error('storage image `${r.name}`: unsupported type')
			}
			access_format: storage_format_name(t.image_format()) or {
				return error('storage image `${r.name}`: unsupported access format (SPIR-V ImageFormat ${t.image_format()})')
			}
			writeonly:     b.slots.views[slot].writeonly
			bind:          b.slots.views[slot]
		}
	}
	mut textures := []TexRefl{}
	for r in c.resources(.separate_image)! {
		slot := b.slots.view_index(r.name)
		if slot < 0 {
			return error("no binding found for texture '${r.name}' (might be unused in shader code?)")
		}
		t := c.type_of(r.type_id)
		mut st := if r.id in comparisons {
			shader.SampleType.depth
		} else {
			match c.type_of(t.image_sampled_type()).base_type() {
				.int32, .int16, .int8 { shader.SampleType.sint }
				.uint32, .uint16, .uint8 { .uint }
				else { .float }
			}
		}
		if tag := inp.sample_types[r.name] {
			st = sample_type_of(tag)
		}
		textures << TexRefl{
			slot:         slot
			name:         r.name
			image_type:   image_type(t) or { return error('texture `${r.name}`: unsupported type') }
			sample_type:  st
			multisampled: t.image_multisampled()
			bind:         b.slots.views[slot]
		}
	}
	mut samplers := []SmpRefl{}
	for r in c.resources(.separate_sampler)! {
		slot := b.slots.sampler_index(r.name)
		if slot < 0 {
			return error("no binding found for sampler '${r.name}' (might be unused in shader code?)")
		}
		mut stype := if r.id in comparisons {
			shader.SamplerType.comparison
		} else {
			shader.SamplerType.filtering
		}
		if tag := inp.smp_types[r.name] {
			stype = sampler_type_of(tag)
		}
		samplers << SmpRefl{
			slot:         slot
			name:         r.name
			sampler_type: stype
			bind:         b.slots.samplers[slot]
		}
	}
	mut pairs := []PairRefl{}
	for p in c.combined_image_samplers()! {
		pairs << PairRefl{
			name:         c.name(p.combined_id)
			texture_name: c.name(p.image_id)
			sampler_name: c.name(p.sampler_id)
		}
	}
	return StageRefl{
		local_size: if stage == .compute { c.local_size()[..] } else { []int{} }
		stage:      stage
		entry:      c.entry_point()!
		inputs:     inputs
		ubs:        ubs
		sbufs:      sbufs
		simgs:      simgs
		textures:   textures
		samplers:   samplers
		pairs:      pairs
	}
}

// storage_format_name maps a SPIR-V ImageFormat to sokol's pixel format
// name (the storage image formats sokol supports on every backend).
fn storage_format_name(f int) ?string {
	return match f {
		1 { 'rgba32f' }
		2 { 'rgba16f' }
		3 { 'r32f' }
		4 { 'rgba8' }
		9 { 'r16f' }
		7 { 'rg16f' }
		24 { 'r32si' }
		30 { 'rgba32ui' }
		33 { 'r32ui' }
		38 { 'r16ui' }
		else { none }
	}
}

// compute_variant is a compute program's variant: the one stage's
// resources, its function and workgroup size.
fn compute_variant(name string, cs StageRefl, cs_src string, dialect shader.Dialect) !shader.ShaderVariant {
	v := program_variant(name, cs, StageRefl{ stage: .compute }, cs_src, '', dialect)!
	return shader.ShaderVariant{
		...v
		vertex:         shader.StageFunc{}
		fragment:       shader.StageFunc{}
		compute:        stage_func(cs, cs_src, dialect)
		workgroup_size: cs.local_size
	}
}

fn opt_n(on bool, n int) int {
	return if on { n } else { -1 }
}

// program_variant merges a program's two stages (merge_bindings: the
// vertex stage's resources first, a name seen twice kept once) and maps
// them as the yaml generator writes and `shader.parse_reflection` reads
// them for `dialect`.
fn program_variant(name string, vs StageRefl, fs StageRefl, vs_src string, fs_src string, dialect shader.Dialect) !shader.ShaderVariant {
	gl := dialect.is_gl()
	hlsl := dialect == .hlsl5
	msl := dialect == .metal_macos
	mut attrs := []shader.VertexAttr{}
	for a in vs.inputs {
		attrs << shader.VertexAttr{
			slot:           a.slot
			base_type:      a.base_type
			glsl_name:      if gl { a.name } else { '' }
			hlsl_sem_name:  if hlsl { 'TEXCOORD' } else { '' }
			hlsl_sem_index: if hlsl { a.slot } else { 0 }
		}
	}
	mut ub_seen := map[string]bool{}
	mut ubs := []shader.UniformBlock{}
	mut sbufs := []SbufRefl{}
	mut sbuf_stage := map[string]shader.ShaderStage{}
	mut simgs := []SimgRefl{}
	mut simg_stage := map[string]shader.ShaderStage{}
	mut texs := []TexRefl{}
	mut tex_stage := map[string]shader.ShaderStage{}
	mut smps := []SmpRefl{}
	mut smp_stage := map[string]shader.ShaderStage{}
	mut pairs := []PairRefl{}
	mut pair_stage := map[string]shader.ShaderStage{}
	for st in [vs, fs] {
		for u in st.ubs {
			if u.name in ub_seen {
				continue
			}
			ub_seen[u.name] = true
			mut gl_uniforms := []shader.GlslUniform{}
			if gl {
				if u.flattened {
					gl_uniforms << shader.GlslUniform{
						typ:         u.flat_type
						array_count: u.size / 16
						offset:      0
						glsl_name:   u.name
					}
				} else {
					for it in u.items {
						gl_uniforms << shader.GlslUniform{
							typ:         it.typ
							array_count: it.array_count
							offset:      it.offset
							glsl_name:   if u.inst_name.len == 0 {
								it.name
							} else {
								'${u.inst_name}.${it.name}'
							}
						}
					}
				}
			}
			ubs << shader.UniformBlock{
				stage:             st.stage
				slot:              u.slot
				size:              u.size
				struct_name:       u.name
				msl_buffer_n:      opt_n(msl, u.bind.msl_buffer_n)
				hlsl_register_b_n: opt_n(hlsl, u.bind.hlsl_register_b_n)
				glsl_uniforms:     gl_uniforms
			}
		}
		for s in st.sbufs {
			if s.name !in sbuf_stage {
				sbuf_stage[s.name] = st.stage
				sbufs << s
			}
		}
		for s in st.simgs {
			if s.name !in simg_stage {
				simg_stage[s.name] = st.stage
				simgs << s
			}
		}
		for t in st.textures {
			if t.name !in tex_stage {
				tex_stage[t.name] = st.stage
				texs << t
			}
		}
		for s in st.samplers {
			if s.name !in smp_stage {
				smp_stage[s.name] = st.stage
				smps << s
			}
		}
		for p in st.pairs {
			if p.name !in pair_stage {
				pair_stage[p.name] = st.stage
				pairs << p
			}
		}
	}
	// Views are listed by sokol slot.
	mut views := []shader.ShaderView{}
	for slot in 0 .. max_views {
		for t in texs {
			if t.slot == slot {
				views << shader.ShaderView{
					kind:              .texture
					stage:             tex_stage[t.name]
					slot:              t.slot
					name:              t.name
					image_type:        t.image_type
					sample_type:       t.sample_type
					multisampled:      t.multisampled
					msl_texture_n:     opt_n(msl, t.bind.msl_texture_n)
					hlsl_register_t_n: opt_n(hlsl, t.bind.hlsl_register_t_n)
				}
			}
		}
		for s in sbufs {
			if s.slot == slot {
				views << shader.ShaderView{
					kind:              .storage_buffer
					stage:             sbuf_stage[s.name]
					slot:              s.slot
					name:              s.name
					readonly:          s.readonly
					msl_buffer_n:      opt_n(msl, s.bind.msl_buffer_n)
					hlsl_register_t_n: opt_n(hlsl && s.bind.hlsl_register_t_n >= 0, s.bind.hlsl_register_t_n)
					hlsl_register_u_n: opt_n(hlsl && s.bind.hlsl_register_u_n >= 0, s.bind.hlsl_register_u_n)
					glsl_binding_n:    opt_n(gl, s.bind.glsl_binding_n)
				}
			}
		}
		for s in simgs {
			if s.slot == slot {
				views << shader.ShaderView{
					kind:              .storage_image
					stage:             simg_stage[s.name]
					slot:              s.slot
					name:              s.name
					image_type:        s.image_type
					access_format:     s.access_format
					writeonly:         s.writeonly
					msl_texture_n:     opt_n(msl, s.bind.msl_texture_n)
					hlsl_register_u_n: opt_n(hlsl, s.bind.hlsl_register_u_n)
					glsl_binding_n:    opt_n(gl, s.bind.glsl_binding_n)
				}
			}
		}
	}
	mut samplers := []shader.ShaderSampler{}
	for s in smps {
		samplers << shader.ShaderSampler{
			stage:             smp_stage[s.name]
			slot:              s.slot
			name:              s.name
			sampler_type:      s.sampler_type
			msl_sampler_n:     opt_n(msl, s.bind.msl_sampler_n)
			hlsl_register_s_n: opt_n(hlsl, s.bind.hlsl_register_s_n)
		}
	}
	mut tex_pairs := []shader.TextureSamplerPair{}
	for p in pairs {
		mut tex_slot := -1
		for t in texs {
			if t.name == p.texture_name {
				tex_slot = t.slot
			}
		}
		mut sampler_slot := -1
		for s in smps {
			if s.name == p.sampler_name {
				sampler_slot = s.slot
			}
		}
		if tex_slot < 0 || sampler_slot < 0 {
			return error('texture-sampler pair `${p.name}`: texture or sampler not found')
		}
		tex_pairs << shader.TextureSamplerPair{
			stage:        pair_stage[p.name]
			view_slot:    tex_slot
			sampler_slot: sampler_slot
			glsl_name:    if gl { p.name } else { '' }
		}
	}
	return shader.ShaderVariant{
		program:        name
		dialect:        dialect
		vertex:         stage_func(vs, vs_src, dialect)
		fragment:       stage_func(fs, fs_src, dialect)
		attrs:          attrs
		uniform_blocks: ubs
		views:          views
		samplers:       samplers
		pairs:          tex_pairs
	}
}

fn stage_func(st StageRefl, src string, dialect shader.Dialect) shader.StageFunc {
	return shader.StageFunc{
		source:       src
		entry:        if dialect == .metal_macos { st.entry + '0' } else { st.entry }
		d3d11_target: if dialect == .hlsl5 {
			match st.stage {
				.vertex { 'vs_5_0' }
				.compute { 'cs_5_0' }
				else { 'ps_5_0' }
			}
		} else {
			''
		}
	}
}
