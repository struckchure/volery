module shader

import hash.fnv1a
import os
import sync

// Dialect is a backend shader language sokol-shdc compiles to (its
// `--slang` names). Each variant is built for every dialect.
pub enum Dialect {
	metal_macos // Metal on macOS
	hlsl5       // D3D11
	glsl430     // GL 4.3 (Linux, Windows)
	glsl410     // GL 4.1 (macOS)
	glsl300es   // OpenGL ES 3.0 (Android); compiled at run time only
}

// all_dialects lists every dialect the build compiles. glsl300es is not
// among them: only Android runs it, and it compiles its variants there
// (`VariantTable.from_sources`).
pub fn all_dialects() []Dialect {
	return [.metal_macos, .hlsl5, .glsl430, .glsl410]
}

// dialect_from returns the dialect named `slang` (sokol-shdc's name).
pub fn dialect_from(slang string) ?Dialect {
	if slang == Dialect.glsl300es.str() {
		return .glsl300es
	}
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
	return d in [.glsl430, .glsl410, .glsl300es]
}

// has_storage reports whether the dialect has storage buffers and images:
// not GL 4.1 (macOS) or GLSL ES 3.00 (Android), which take the uniform-batch
// and data-texture paths instead.
pub fn (d Dialect) has_storage() bool {
	return d !in [.glsl410, .glsl300es]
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
	kind         ViewKind
	stage        ShaderStage
	slot         int
	name         string
	image_type   ImageType
	sample_type  SampleType
	multisampled bool
	readonly     bool
	// access_format and writeonly describe a storage image: its shader
	// access format (sokol's pixel format name, `r32f`, `r16f`, `r32ui`,
	// `rgba16f`, ...) and whether the shader only writes it.
	access_format     string
	writeonly         bool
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
	// workgroup_size is a compute program's local size (x, y, z), which
	// Metal needs at shader creation; empty for render programs.
	workgroup_size []int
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
	return variant_key_from_canonical_defs(module, defs_string(defs))
}

fn variant_key_from_canonical_defs(module string, canonical string) u64 {
	return fnv1a.sum64_string(module + '|' + canonical)
}

// VariantTable finds compiled variants by shader, dialect and defs. A
// table is a list of variants in memory (`VariantTable.new`), a directory
// of variants compiled ahead of time (`VariantTable.on_disk`, read the
// first time a variant is asked for), or shader sources compiled at run
// time (`VariantTable.from_sources`, what `tools/shaders.vsh` generates;
// tasks/archive/15-11-26-runtime-shader-compilation-plan.md, S5).
pub struct VariantTable {
mut:
	index    map[string]int
	variants []ShaderVariant
	disk     &DiskVariants   = unsafe { nil }
	src      &SourceVariants = unsafe { nil }
}

// DiskVariants is the on-disk side of a table: each dialect's index
// (`<dialect>/index.tsv`), read on first use, and the variants loaded so
// far.
@[heap]
struct DiskVariants {
mut:
	mu      &sync.Mutex = sync.new_mutex()
	dir     string
	indexed map[string]bool // dialects whose index has been read
	entries map[string]DiskEntry
	loaded  map[string]&ShaderVariant
}

// DiskEntry is one line of a dialect's `index.tsv`: the variant's identity
// and its files, relative to the table's directory.
struct DiskEntry {
	key      u64
	module   string
	program  string
	defs     string
	yaml     string
	vertex   string
	fragment string
	compute  string
}

// index_file_name is the index each dialect directory of an on-disk table has.
pub const index_file_name = 'index.tsv'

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

// VariantTable.on_disk is the table in `dir`, a `tools/shaders.vsh` output
// directory. Nothing is read until a variant is asked for.
pub fn VariantTable.on_disk(dir string) VariantTable {
	return VariantTable{
		disk: &DiskVariants{
			dir: dir
		}
	}
}

// len is the number of variants: in memory, or listed in the indexes read
// so far.
pub fn (t &VariantTable) len() int {
	if isnil(t.disk) {
		return t.variants.len
	}
	return t.disk.entries.len
}

// get returns the variant of `module` for `dialect` and `defs`, or an
// error naming the shader and defs when the build did not enumerate that
// def set (spec §3.5; the module's manifest entry must list it).
// reload_changed recompiles the variants of a source table whose `.glsl`
// changed since they were made (nothing for compiled-in or disk tables).
pub fn (t &VariantTable) reload_changed() ReloadResult {
	if isnil(t.src) {
		return ReloadResult{}
	}
	mut s := unsafe { &SourceVariants(t.src) }
	return s.reload_changed()
}

pub fn (t &VariantTable) get(module string, dialect Dialect, defs []ShaderDefVal) !&ShaderVariant {
	if !isnil(t.src) {
		mut s := unsafe { &SourceVariants(t.src) }
		return s.get(module, dialect, defs)
	}
	key := variant_key(module, defs)
	id := '${dialect}:${key}'
	if isnil(t.disk) {
		if i := t.index[id] {
			return &t.variants[i]
		}
	} else {
		// The table is shared read-only by its holders; only the cache behind
		// `disk` changes, under its lock.
		mut d := unsafe { &DiskVariants(t.disk) }
		d.mu.lock()
		defer {
			d.mu.unlock()
		}
		if v := d.loaded[id] {
			return v
		}
		d.read_index(dialect)!
		if e := d.entries[id] {
			v := d.load(e, dialect)!
			d.loaded[id] = v
			return v
		}
	}
	return error('shader `${module}`: no ${dialect} variant compiled for defs [${defs_string(defs)}]; add the def set to its variant manifest (tools/shaders.vsh)')
}

// load_all loads up to `limit` variants of `dialect` (all when `limit` <= 0),
// in index order. For tests; programs use `get`.
pub fn (t &VariantTable) load_all(dialect Dialect, limit int) ![]ShaderVariant {
	if isnil(t.disk) {
		mut out := t.variants.filter(it.dialect == dialect)
		return if limit > 0 && out.len > limit { out[..limit] } else { out }
	}
	mut d := unsafe { &DiskVariants(t.disk) }
	d.mu.lock()
	defer {
		d.mu.unlock()
	}
	d.read_index(dialect)!
	mut out := []ShaderVariant{}
	for id, e in d.entries {
		if !id.starts_with('${dialect}:') {
			continue
		}
		if limit > 0 && out.len >= limit {
			break
		}
		v := d.loaded[id] or { d.load(e, dialect)! }
		out << *v
	}
	return out
}

// load_module loads every variant of shader `module` for `dialect`.
pub fn (t &VariantTable) load_module(module string, dialect Dialect) ![]ShaderVariant {
	if isnil(t.disk) {
		return t.variants.filter(it.module == module && it.dialect == dialect)
	}
	mut d := unsafe { &DiskVariants(t.disk) }
	d.mu.lock()
	defer {
		d.mu.unlock()
	}
	d.read_index(dialect)!
	mut out := []ShaderVariant{}
	for id, e in d.entries {
		if e.module != module || !id.starts_with('${dialect}:') {
			continue
		}
		v := d.loaded[id] or { d.load(e, dialect)! }
		out << *v
	}
	return out
}

// read_index reads `dialect`'s index.tsv once. A dialect the build did
// not compile has no index: its lookups fail as missing variants.
fn (mut d DiskVariants) read_index(dialect Dialect) ! {
	name := dialect.str()
	if d.indexed[name] {
		return
	}
	d.indexed[name] = true
	path := os.join_path(d.dir, name, index_file_name)
	if !os.exists(path) {
		return
	}
	for n, line in os.read_lines(path)! {
		if line.len == 0 || line.starts_with('#') {
			continue
		}
		f := line.split('\t')
		if f.len != 8 {
			return error('${path}:${n + 1}: want 8 tab-separated fields, got ${f.len}')
		}
		key := f[0].parse_uint(16, 64) or { return error('${path}:${n + 1}: bad key `${f[0]}`') }
		d.entries['${name}:${key}'] = DiskEntry{
			key:      key
			module:   f[1]
			program:  f[2]
			defs:     f[3]
			yaml:     f[4]
			vertex:   f[5]
			fragment: f[6]
			compute:  f[7]
		}
	}
}

// load reads one variant: its reflection, then its stage sources.
fn (d &DiskVariants) load(e DiskEntry, dialect Dialect) !&ShaderVariant {
	yaml := os.join_path(d.dir, e.yaml)
	programs := parse_reflection(os.read_file(yaml)!)!
	for p in programs {
		if p.variant.dialect != dialect || p.variant.program != e.program {
			continue
		}
		v := &ShaderVariant{
			...p.variant
			module:   e.module
			key:      e.key
			defs:     e.defs
			vertex:   StageFunc{
				...p.variant.vertex
				source: d.read_stage(e.vertex)!
			}
			fragment: StageFunc{
				...p.variant.fragment
				source: d.read_stage(e.fragment)!
			}
			compute:  StageFunc{
				...p.variant.compute
				source: d.read_stage(e.compute)!
			}
		}
		check_slots(v)!
		return v
	}
	return error('${yaml}: no ${dialect} program `${e.program}`')
}

fn (d &DiskVariants) read_stage(rel string) !string {
	if rel == '' || rel == '-' {
		return ''
	}
	return os.read_file(os.join_path(d.dir, rel))!
}
