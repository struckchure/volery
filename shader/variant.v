module shader

import hash.fnv1a

// Dialect is a backend shader language sokol-shdc compiles to (its
// `--slang` names). Each variant is built for every dialect.
pub enum Dialect {
	metal_macos // Metal on macOS
	hlsl5       // D3D11
	glsl430     // GL 4.3 (Linux, Windows)
	glsl410     // GL 4.1 (macOS)
}

// all_dialects lists every dialect the build compiles.
pub fn all_dialects() []Dialect {
	return [.metal_macos, .hlsl5, .glsl430, .glsl410]
}

// dialect_from returns the dialect named `slang` (sokol-shdc's name).
pub fn dialect_from(slang string) ?Dialect {
	for d in all_dialects() {
		if d.str() == slang {
			return d
		}
	}
	return none
}

// is_gl reports whether the dialect is a GL one (D18's depth remap and
// y-flip apply).
pub fn (d Dialect) is_gl() bool {
	return d in [.glsl430, .glsl410]
}

// ShaderStage is a pipeline stage of a variant.
pub enum ShaderStage {
	none
	vertex
	fragment
	compute
}

// StageFunc is one stage's code (sokol's `sg_shader_function`).
pub struct StageFunc {
pub:
	source       string
	entry        string
	d3d11_target string
}

// is_empty reports whether the variant has no code for this stage.
pub fn (f StageFunc) is_empty() bool {
	return f.source.len == 0
}

// AttrBaseType is a vertex attribute's base type.
pub enum AttrBaseType {
	float
	sint
	uint
}

// VertexAttr is a vertex input (sokol's `sg_shader_vertex_attr`).
pub struct VertexAttr {
pub:
	slot           int
	base_type      AttrBaseType
	glsl_name      string
	hlsl_sem_name  string
	hlsl_sem_index int
}

// UniformType is a GL uniform's type (sokol's `sg_uniform_type`).
pub enum UniformType {
	invalid
	float
	float2
	float3
	float4
	int
	int2
	int3
	int4
	mat4
}

// GlslUniform is one GL uniform of a block (sokol's
// `sg_glsl_shader_uniform`); `glsl_name` is the name GL looks up.
pub struct GlslUniform {
pub:
	typ         UniformType
	array_count int
	offset      int
	glsl_name   string
}

// UniformBlock is a uniform block (sokol's `sg_shader_uniform_block`,
// std140 layout).
pub struct UniformBlock {
pub:
	stage             ShaderStage
	slot              int
	size              int
	struct_name       string
	msl_buffer_n      int
	hlsl_register_b_n int
	glsl_uniforms     []GlslUniform
}

// ViewKind is what a view slot holds.
pub enum ViewKind {
	texture
	storage_buffer
	storage_image
}

// ImageType is a texture's dimension (sokol's `sg_image_type`).
pub enum ImageType {
	dim_2d
	cube
	dim_3d
	array
}

// SampleType is a texture's sample type (sokol's `sg_image_sample_type`).
pub enum SampleType {
	float
	unfilterable_float
	sint
	uint
	depth
}

// ShaderView is a texture, storage buffer or storage image binding
// (sokol's `sg_shader_view`).
pub struct ShaderView {
pub:
	kind              ViewKind
	stage             ShaderStage
	slot              int
	name              string
	image_type        ImageType
	sample_type       SampleType
	multisampled      bool
	readonly          bool
	msl_texture_n     int
	msl_buffer_n      int
	hlsl_register_t_n int
	hlsl_register_u_n int
	glsl_binding_n    int
}

// SamplerType is a sampler's kind (sokol's `sg_sampler_type`).
pub enum SamplerType {
	filtering
	nonfiltering
	comparison
}

// ShaderSampler is a sampler binding (sokol's `sg_shader_sampler`).
pub struct ShaderSampler {
pub:
	stage             ShaderStage
	slot              int
	name              string
	sampler_type      SamplerType
	msl_sampler_n     int
	hlsl_register_s_n int
}

// TextureSamplerPair is a combined texture and sampler, as GL needs them
// (sokol's `sg_shader_texture_sampler_pair`).
pub struct TextureSamplerPair {
pub:
	stage        ShaderStage
	view_slot    int
	sampler_slot int
	glsl_name    string
}

// ShaderVariant is one compiled (shader, def set, dialect): the generated
// table's entry, everything `sg_shader_desc` needs.
pub struct ShaderVariant {
pub:
	// module is the shader's module path (`core_pipeline::blit`).
	module         string
	program        string
	dialect        Dialect
	key            u64
	defs           string // canonical def list, for messages
	vertex         StageFunc
	fragment       StageFunc
	compute        StageFunc
	attrs          []VertexAttr
	uniform_blocks []UniformBlock
	views          []ShaderView
	samplers       []ShaderSampler
	pairs          []TextureSamplerPair
}

// canonical_defs sorts defs by name, a later def of the same name
// replacing an earlier one: the order-independent form variant keys use.
pub fn canonical_defs(defs []ShaderDefVal) []ShaderDefVal {
	mut by_name := map[string]ShaderDefVal{}
	for d in defs {
		by_name[d.name] = d
	}
	mut names := by_name.keys()
	names.sort()
	return names.map(by_name[it])
}

// defs_string is the canonical def list as text (`A,N=3,X=7u`).
pub fn defs_string(defs []ShaderDefVal) string {
	return canonical_defs(defs).map(it.str()).join(',')
}

// variant_key identifies a variant of shader `module` (its module path)
// built with `defs` (canonical, so order does not matter).
pub fn variant_key(module string, defs []ShaderDefVal) u64 {
	return fnv1a.sum64_string(module + '|' + defs_string(defs))
}

// VariantTable finds compiled variants by shader, dialect and defs.
pub struct VariantTable {
mut:
	index    map[string]int
	variants []ShaderVariant
}

// VariantTable.new indexes a generated variant list.
pub fn VariantTable.new(variants []ShaderVariant) VariantTable {
	mut t := VariantTable{
		variants: variants
	}
	for i, v in variants {
		t.index['${v.dialect}:${v.key}'] = i
	}
	return t
}

// len is the number of variants.
pub fn (t &VariantTable) len() int {
	return t.variants.len
}

// get returns the variant of `module` for `dialect` and `defs`, or an
// error naming the shader and defs when the build did not enumerate that
// def set (spec §3.5; the module's manifest entry must list it).
pub fn (t &VariantTable) get(module string, dialect Dialect, defs []ShaderDefVal) !&ShaderVariant {
	key := variant_key(module, defs)
	if i := t.index['${dialect}:${key}'] {
		return &t.variants[i]
	}
	return error('shader `${module}`: no ${dialect} variant compiled for defs [${defs_string(defs)}]; add the def set to its variant manifest (tools/shaders.vsh)')
}
