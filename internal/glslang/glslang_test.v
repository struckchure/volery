module glslang

const fragment = '#version 450
layout(location = 0) out vec4 frag_color;
layout(binding = 3) uniform Params {
    vec4 tint;
} params;
layout(binding = 2) uniform texture2D tex;
layout(binding = 1) uniform sampler smp;
layout(binding = 4) uniform texture2D unused_tex;
void main() {
    frag_color = texture(sampler2D(tex, smp), vec2(0.5)) * params.tint;
}
'

fn test_compile_lists_live_bindings_in_reflection_order() {
	r := compile(.fragment, fragment, 'test.glsl')!
	assert r.words.len > 5
	assert r.words[0] == 0x07230203 // SPIR-V magic
	assert r.bindings.map('${it.kind}:${it.binding}:${it.name}') == [
		'uniform_block:3:Params',
		'texture:2:tex',
		'sampler:1:smp',
	]
	assert r.max_fs_output_location == 0
}

fn test_compile_error_returns_the_info_log() {
	compile(.fragment, '#version 450\nvoid main() { undefined_fn(); }\n', 'bad.glsl') or {
		assert err.msg().contains('undefined_fn')
		assert err.msg().contains('bad.glsl')
		return
	}
	assert false
}
