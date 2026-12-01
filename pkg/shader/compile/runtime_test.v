module compile

import os
import volery.pkg.shader

const demo = '@vs vs
layout(binding = 0) uniform Params {
    vec4 offset;
} params;
layout(location = 0) in vec3 position;
void main() {
    gl_Position = vec4(position, 1.0) + params.offset;
}
@end

@fs fs
layout(location = 0) out vec4 frag_color;
void main() {
    frag_color = vec4(1.0);
}
@end

@program prog vs fs
'

// S5: a source table compiles a variant on its first lookup and keeps it
// in its store; a new table (another run) reads it back without compiling.
fn test_source_table_compiles_once_then_reads_the_store() {
	dir := os.join_path(os.vtmp_dir(), 'volery_runtime_table_${os.getpid()}')
	defer {
		os.rmdir_all(dir) or {}
	}
	os.mkdir_all(os.join_path(dir, 'sub'))!
	os.write_file(os.join_path(dir, 'sub', 'demo.glsl'), demo)!
	cache := os.join_path(dir, 'gen', 'cache')
	srcs := [shader.SourceDir{dir, 'embedded://'}]
	t := shader.VariantTable.from_sources(srcs, cache, variant_compiler())
	v := t.get('sub::demo', .metal_macos, [])!
	assert v.module == 'sub::demo'
	assert v.key == shader.variant_key('sub::demo', [])
	assert v.vertex.source.contains('#include <metal_stdlib>')
	again := t.get('sub::demo', .metal_macos, [])!
	assert again == v // the same variant, not compiled twice
	assert os.ls(cache)!.len == 1

	// No compiler: only the store can answer.
	stored := shader.VariantTable.from_sources(srcs, cache, shader.VariantCompiler{
		version: version
	})
	w := stored.get('sub::demo', .metal_macos, [])!
	assert *w == *v
	if _ := stored.get('sub::demo', .hlsl5, []) {
		assert false, 'no HLSL variant was stored'
	}
	if _ := t.get('sub::missing', .metal_macos, []) {
		assert false, 'a missing module must fail'
	}
}
