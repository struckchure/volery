module compile

import volery.pkg.shader

// A small program with every resource kind volery uses. The variants of
// the real shaders are checked against sokol-shdc by
// tools/shader_parity.vsh; these cover the API and the slot rules.
const source = '@vs vs
layout(binding = 0) uniform Params {
    mat4 mvp;
    vec4 tint;
} params;
struct Item { vec4 pos; };
layout(binding = 4) readonly buffer Items { Item items[]; };
layout(location = 0) in vec3 position;
layout(location = 2) in ivec2 index;
layout(location = 0) out vec4 color;
void main() {
    gl_Position = params.mvp * (vec4(position, 1.0) + items[index.x].pos);
    color = params.tint;
}
@end

@fs fs
@image_sample_type depth_tex depth
@sampler_type shadow_smp comparison
layout(binding = 1) uniform FsParams {
    vec4 a;
    vec4 b;
} fs_params;
layout(binding = 2) uniform texture2D color_tex;
layout(binding = 6) uniform texture2D depth_tex;
layout(binding = 3) uniform sampler color_smp;
layout(binding = 5) uniform sampler shadow_smp;
layout(location = 0) in vec4 color;
layout(location = 0) out vec4 frag_color;
void main() {
    float lit = texture(sampler2DShadow(depth_tex, shadow_smp), vec3(0.5, 0.5, 0.5));
    frag_color = texture(sampler2D(color_tex, color_smp), vec2(0.5)) * color * fs_params.a * lit + fs_params.b;
}
@end

@program prog vs fs
'

fn test_compile_metal() {
	vs := compile(source, .metal_macos, 'test.glsl')!
	assert vs.len == 1
	v := vs[0]
	assert v.program == 'prog'
	assert v.vertex.entry == 'main0'
	assert v.vertex.source.contains('#include <metal_stdlib>')
	assert v.attrs.map('${it.slot}:${it.base_type}') == ['0:float', '2:sint']
	assert v.uniform_blocks.map('${it.struct_name}@${it.slot}/${it.msl_buffer_n} ${it.size}') == [
		'Params@0/0 80',
		'FsParams@1/1 32',
	]
	// Views by sokol slot; Metal numbers storage buffers after the 8
	// uniform buffer slots and textures from 0.
	assert v.views.map('${it.kind}@${it.slot} msl ${it.msl_texture_n}/${it.msl_buffer_n}') == [
		'texture@2 msl 0/0',
		'storage_buffer@4 msl 0/8',
		'texture@6 msl 1/0',
	]
	assert v.views[2].sample_type == .depth
	assert v.samplers.map('${it.name}@${it.slot} ${it.sampler_type}').sorted() == [
		'color_smp@3 filtering',
		'shadow_smp@5 comparison',
	]
	assert v.pairs.len == 2
}

fn test_compile_gl_names_uniforms_and_pairs() {
	v := compile(source, .glsl410, 'test.glsl')![0]
	assert v.vertex.entry == 'main'
	assert v.vertex.source.starts_with('#version 410')
	// Params mixes mat4 and vec4 (float): flattened into one vec4 array.
	assert v.uniform_blocks[0].glsl_uniforms.map('${it.glsl_name} ${it.typ}[${it.array_count}]') == [
		'Params float4[5]',
	]
	assert v.pairs.map(it.glsl_name).sorted() == ['color_tex_color_smp', 'depth_tex_shadow_smp']
	assert v.views[1].glsl_binding_n == 4
}

fn test_compile_hlsl_registers() {
	v := compile(source, .hlsl5, 'test.glsl')![0]
	assert v.vertex.d3d11_target == 'vs_5_0'
	assert v.fragment.d3d11_target == 'ps_5_0'
	assert v.attrs.map('${it.hlsl_sem_name}${it.hlsl_sem_index}') == ['TEXCOORD0', 'TEXCOORD2']
	// Read-only storage buffers and textures share the t registers.
	assert v.views.map(it.hlsl_register_t_n) == [0, 0, 1]
}

fn test_compile_errors_name_the_source_and_snippet() {
	compile('@vs vs\nvoid main() { nope(); }\n@end\n@fs fs\nvoid main() {}\n@end\n@program p vs fs\n',
		.metal_macos, 'broken.glsl') or {
		assert err.msg().starts_with('broken.glsl (vs, metal_macos):')
		assert err.msg().contains('nope')
		return
	}
	assert false
}

fn test_unknown_tag_is_an_error() {
	compile('@block common\n@end\n', .metal_macos, 'x.glsl') or {
		assert err.msg().contains('unknown meta tag: @block')
		return
	}
	assert false
}

fn test_parse_input_strips_comments_keeping_lines() {
	inp := parse_input('@vs a // trailing\n/* one\ntwo */ x\n@end\n')!
	assert inp.lines.len == 4
	assert inp.snippets[0].lines == [1, 2]
	assert inp.lines[2].trim_space() == 'x'
}

fn test_split_lines_matches_pystring() {
	assert split_lines('a\r\nb\rc\n') == ['a', 'b', 'c']
	assert split_lines('a\n\nb') == ['a', '', 'b']
	assert split_lines('') == []string{}
}

fn test_variant_is_a_shader_variant() {
	v := compile(source, .glsl430, 'test.glsl')![0]
	assert v.dialect == shader.Dialect.glsl430
	assert v.vertex.source.starts_with('#version 430')
}

// Android's GLES3 runs GLSL ES 3.00, highp by default in fragment shaders
// (sokol-shdc's glsl300es).
// It has no storage buffers: a variant with one is refused by name.
fn test_glsl300es_variant() {
	if _ := compile(source, .glsl300es, 'test.glsl') {
		assert false, 'GLSL ES 3.00 has no storage buffers'
	} else {
		assert err.msg().contains('OpenGL ES 3.0 has no storage buffers or images: Items')
	}
	es_source := source.replace('layout(binding = 4) readonly buffer Items { Item items[]; };',
		'').replace(' + items[index.x].pos', '')
	v := compile(es_source, .glsl300es, 'test.glsl')![0]
	assert v.dialect == shader.Dialect.glsl300es
	assert v.vertex.source.starts_with('#version 300 es')
	assert v.fragment.source.starts_with('#version 300 es')
	assert v.fragment.source.contains('precision highp float;')
	assert shader.dialect_from('glsl300es')? == .glsl300es
	assert shader.Dialect.glsl300es.is_gl()
	assert !shader.Dialect.glsl300es.has_storage()
}

// A module imported by both stages repeats its sample-type annotations; an
// identical repeat is accepted, a conflicting one is not.
fn test_sample_type_annotations_may_repeat_identically() ! {
	inp := parse_input('@sampler_type s nonfiltering\n@image_sample_type t unfilterable_float\n@sampler_type s nonfiltering\n@image_sample_type t unfilterable_float\n')!
	assert inp.smp_types['s'] == 'nonfiltering'
	assert inp.sample_types['t'] == 'unfilterable_float'
	if _ := parse_input('@sampler_type s nonfiltering\n@sampler_type s filtering\n') {
		assert false
	}
	if _ := parse_input('@image_sample_type t float\n@image_sample_type t depth\n') {
		assert false
	}
}

const compute_source = '@cs cs
@image_sample_type src_tex unfilterable_float
@sampler_type src_smp nonfiltering
layout(local_size_x = 8, local_size_y = 4, local_size_z = 1) in;
layout(binding = 2) uniform Params {
    vec4 scale;
} params;
layout(binding = 0) uniform texture2D src_tex;
layout(binding = 1) uniform sampler src_smp;
layout(binding = 3, r32f) uniform writeonly image2D dst_img;
layout(binding = 4, r32ui) uniform writeonly uimage2D bits_img;
void main() {
    ivec2 p = ivec2(gl_GlobalInvocationID.xy);
    float v = texelFetch(sampler2D(src_tex, src_smp), p, 0).r * params.scale.x;
    imageStore(dst_img, p, vec4(v));
    imageStore(bits_img, p, uvec4(floatBitsToUint(v)));
}
@end

@program prog cs
'

// A compute program (`@cs` and `@program name cs`): one stage, storage
// images with their access formats, the workgroup size Metal needs.
fn test_compile_compute_programs() ! {
	for d in [shader.Dialect.metal_macos, .glsl430, .hlsl5] {
		vs := compile(compute_source, d, 'compute.glsl')!
		assert vs.len == 1
		v := vs[0]
		assert v.vertex.is_empty() && v.fragment.is_empty()
		assert !v.compute.is_empty()
		assert v.workgroup_size == [8, 4, 1]
		assert v.uniform_blocks.len == 1 && v.uniform_blocks[0].stage == .compute
		images := v.views.filter(it.kind == .storage_image)
		assert images.map('${it.slot}:${it.access_format}:${it.writeonly}') == [
			'3:r32f:true',
			'4:r32ui:true',
		]
		assert v.views.any(it.kind == .texture && it.slot == 0 && it.stage == .compute)
		if d == .hlsl5 {
			assert v.compute.d3d11_target == 'cs_5_0'
		}
		if d == .metal_macos {
			assert v.compute.entry == 'main0'
		}
	}
}
