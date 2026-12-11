module shader

import strings

// The text form of a stored variant, written and read by plain functions.
// A generic JSON coder was specialised for every struct, enum and array type
// below, which cost several hundred functions in every program that links
// this module; the cache only needs to read back what it wrote.
//
// A value is a sequence of fields. A number is its decimal digits followed
// by `;`. A string is its byte length as a number, then its bytes. A bool is
// the number 0 or 1, an enum its integer value, an array its length followed
// by its items. Nothing is named, so any change to the field lists below
// needs a new `variant_cache_format`.

struct FieldWriter {
mut:
	out strings.Builder = strings.new_builder(256)
}

fn (mut w FieldWriter) number(v u64) {
	w.out.write_string(v.str())
	w.out.write_u8(`;`)
}

fn (mut w FieldWriter) int(v int) {
	if v < 0 {
		w.out.write_u8(`-`)
		w.number(u64(-i64(v)))
	} else {
		w.number(u64(v))
	}
}

fn (mut w FieldWriter) flag(v bool) {
	w.number(if v { u64(1) } else { u64(0) })
}

fn (mut w FieldWriter) text(s string) {
	w.number(u64(s.len))
	w.out.write_string(s)
}

struct FieldReader {
	src string
mut:
	pos int
}

fn (mut r FieldReader) number() !u64 {
	start := r.pos
	mut v := u64(0)
	for r.pos < r.src.len {
		c := r.src[r.pos]
		r.pos++
		if c == `;` {
			if r.pos - start < 2 {
				break
			}
			return v
		}
		if c < `0` || c > `9` {
			break
		}
		d := u64(c - `0`)
		if v > (max_u64 - d) / 10 {
			break
		}
		v = v * 10 + d
	}
	return error('shader cache: malformed number')
}

fn (mut r FieldReader) int() !int {
	mut negative := false
	if r.pos < r.src.len && r.src[r.pos] == `-` {
		negative = true
		r.pos++
	}
	v := r.number()!
	if v > u64(max_int) {
		return error('shader cache: number out of range')
	}
	return if negative { -int(v) } else { int(v) }
}

// below reads a number that must be at most `max`: an enum value or a bool.
fn (mut r FieldReader) below(max int) !int {
	v := r.number()!
	if v > u64(max) {
		return error('shader cache: value out of range')
	}
	return int(v)
}

fn (mut r FieldReader) flag() !bool {
	return r.below(1)! == 1
}

// count reads an array length. Every item takes at least two bytes, so a
// length that the rest of the text cannot hold is rejected before anything
// is allocated for it.
fn (mut r FieldReader) count() !int {
	v := r.number()!
	if v > u64(r.src.len - r.pos) {
		return error('shader cache: array length out of range')
	}
	return int(v)
}

fn (mut r FieldReader) text() !string {
	n := r.count()!
	s := r.src[r.pos..r.pos + n]
	r.pos += n
	return s
}

fn (mut r FieldReader) end() ! {
	if r.pos != r.src.len {
		return error('shader cache: trailing data')
	}
}

fn (mut w FieldWriter) stage_value(s ShaderStage) {
	w.number(u64(s))
}

fn (mut r FieldReader) stage_value() !ShaderStage {
	return unsafe { ShaderStage(r.below(int(ShaderStage.compute))!) }
}

fn (mut w FieldWriter) dialect(d Dialect) {
	w.number(u64(d))
}

fn (mut r FieldReader) dialect() !Dialect {
	return unsafe { Dialect(r.below(int(Dialect.glsl300es))!) }
}

fn (mut w FieldWriter) stage_func(f StageFunc) {
	w.text(f.source)
	w.text(f.entry)
	w.text(f.d3d11_target)
}

fn (mut r FieldReader) stage_func() !StageFunc {
	return StageFunc{
		source:       r.text()!
		entry:        r.text()!
		d3d11_target: r.text()!
	}
}

fn (mut w FieldWriter) cache_key(k VariantCacheKey) {
	w.text(k.module)
	w.text(k.defs)
	w.dialect(k.dialect)
	w.text(k.source_hash)
	w.text(k.compiler_version)
}

fn (mut r FieldReader) cache_key() !VariantCacheKey {
	return VariantCacheKey{
		module:           r.text()!
		defs:             r.text()!
		dialect:          r.dialect()!
		source_hash:      r.text()!
		compiler_version: r.text()!
	}
}

// encode_variant writes every field of `v` in declaration order.
fn encode_variant(v ShaderVariant) string {
	mut w := FieldWriter{}
	w.text(v.module)
	w.text(v.program)
	w.dialect(v.dialect)
	w.number(v.key)
	w.text(v.defs)
	w.stage_func(v.vertex)
	w.stage_func(v.fragment)
	w.stage_func(v.compute)
	w.number(u64(v.attrs.len))
	for a in v.attrs {
		w.int(a.slot)
		w.number(u64(a.base_type))
		w.text(a.glsl_name)
		w.text(a.hlsl_sem_name)
		w.int(a.hlsl_sem_index)
	}
	w.number(u64(v.uniform_blocks.len))
	for b in v.uniform_blocks {
		w.stage_value(b.stage)
		w.int(b.slot)
		w.int(b.size)
		w.text(b.struct_name)
		w.int(b.msl_buffer_n)
		w.int(b.hlsl_register_b_n)
		w.number(u64(b.glsl_uniforms.len))
		for u in b.glsl_uniforms {
			w.number(u64(u.typ))
			w.int(u.array_count)
			w.int(u.offset)
			w.text(u.glsl_name)
		}
	}
	w.number(u64(v.views.len))
	for s in v.views {
		w.number(u64(s.kind))
		w.stage_value(s.stage)
		w.int(s.slot)
		w.text(s.name)
		w.number(u64(s.image_type))
		w.number(u64(s.sample_type))
		w.flag(s.multisampled)
		w.flag(s.readonly)
		w.text(s.access_format)
		w.flag(s.writeonly)
		w.int(s.msl_texture_n)
		w.int(s.msl_buffer_n)
		w.int(s.hlsl_register_t_n)
		w.int(s.hlsl_register_u_n)
		w.int(s.glsl_binding_n)
	}
	w.number(u64(v.samplers.len))
	for s in v.samplers {
		w.stage_value(s.stage)
		w.int(s.slot)
		w.text(s.name)
		w.number(u64(s.sampler_type))
		w.int(s.msl_sampler_n)
		w.int(s.hlsl_register_s_n)
	}
	w.number(u64(v.pairs.len))
	for p in v.pairs {
		w.stage_value(p.stage)
		w.int(p.view_slot)
		w.int(p.sampler_slot)
		w.text(p.glsl_name)
	}
	w.number(u64(v.workgroup_size.len))
	for n in v.workgroup_size {
		w.int(n)
	}
	return w.out.str()
}

// decode_variant reads what `encode_variant` wrote and fails on anything
// else: a missing or extra byte, a number out of an enum's range.
fn decode_variant(text string) !ShaderVariant {
	mut r := FieldReader{
		src: text
	}
	mod := r.text()!
	program := r.text()!
	dialect := r.dialect()!
	key := r.number()!
	defs := r.text()!
	vertex := r.stage_func()!
	fragment := r.stage_func()!
	compute := r.stage_func()!
	mut attrs := []VertexAttr{}
	for _ in 0 .. r.count()! {
		attrs << VertexAttr{
			slot:           r.int()!
			base_type:      unsafe { AttrBaseType(r.below(int(AttrBaseType.uint))!) }
			glsl_name:      r.text()!
			hlsl_sem_name:  r.text()!
			hlsl_sem_index: r.int()!
		}
	}
	mut blocks := []UniformBlock{}
	for _ in 0 .. r.count()! {
		stage := r.stage_value()!
		slot := r.int()!
		size := r.int()!
		struct_name := r.text()!
		msl_buffer_n := r.int()!
		hlsl_register_b_n := r.int()!
		mut uniforms := []GlslUniform{}
		for _ in 0 .. r.count()! {
			uniforms << GlslUniform{
				typ:         unsafe { UniformType(r.below(int(UniformType.mat4))!) }
				array_count: r.int()!
				offset:      r.int()!
				glsl_name:   r.text()!
			}
		}
		blocks << UniformBlock{
			stage:             stage
			slot:              slot
			size:              size
			struct_name:       struct_name
			msl_buffer_n:      msl_buffer_n
			hlsl_register_b_n: hlsl_register_b_n
			glsl_uniforms:     uniforms
		}
	}
	mut views := []ShaderView{}
	for _ in 0 .. r.count()! {
		views << ShaderView{
			kind:              unsafe { ViewKind(r.below(int(ViewKind.storage_image))!) }
			stage:             r.stage_value()!
			slot:              r.int()!
			name:              r.text()!
			image_type:        unsafe { ImageType(r.below(int(ImageType.array))!) }
			sample_type:       unsafe { SampleType(r.below(int(SampleType.depth))!) }
			multisampled:      r.flag()!
			readonly:          r.flag()!
			access_format:     r.text()!
			writeonly:         r.flag()!
			msl_texture_n:     r.int()!
			msl_buffer_n:      r.int()!
			hlsl_register_t_n: r.int()!
			hlsl_register_u_n: r.int()!
			glsl_binding_n:    r.int()!
		}
	}
	mut samplers := []ShaderSampler{}
	for _ in 0 .. r.count()! {
		samplers << ShaderSampler{
			stage:             r.stage_value()!
			slot:              r.int()!
			name:              r.text()!
			sampler_type:      unsafe { SamplerType(r.below(int(SamplerType.comparison))!) }
			msl_sampler_n:     r.int()!
			hlsl_register_s_n: r.int()!
		}
	}
	mut pairs := []TextureSamplerPair{}
	for _ in 0 .. r.count()! {
		pairs << TextureSamplerPair{
			stage:        r.stage_value()!
			view_slot:    r.int()!
			sampler_slot: r.int()!
			glsl_name:    r.text()!
		}
	}
	mut workgroup_size := []int{}
	for _ in 0 .. r.count()! {
		workgroup_size << r.int()!
	}
	r.end()!
	return ShaderVariant{
		module:         mod
		program:        program
		dialect:        dialect
		key:            key
		defs:           defs
		vertex:         vertex
		fragment:       fragment
		compute:        compute
		attrs:          attrs
		uniform_blocks: blocks
		views:          views
		samplers:       samplers
		pairs:          pairs
		workgroup_size: workgroup_size
	}
}

fn encode_stored(s StoredVariant) string {
	mut w := FieldWriter{}
	w.int(s.format)
	w.cache_key(s.identity)
	w.text(s.checksum)
	w.text(s.payload)
	return w.out.str()
}

fn decode_stored(text string) !StoredVariant {
	mut r := FieldReader{
		src: text
	}
	s := StoredVariant{
		format:   r.int()!
		identity: r.cache_key()!
		checksum: r.text()!
		payload:  r.text()!
	}
	r.end()!
	return s
}
