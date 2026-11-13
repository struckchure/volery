// Bevy 0.20.1 `bevy_shader/src/shader_cache.rs` tests, rewritten for GLSL
// and Volery's preprocessor. The shaders are the same modules and paths
// with `.glsl` sources; `double` is renamed `doubled` (a GLSL type name).
module shader

fn sample_shaders() (Shader, Shader, Shader) {
	maths := Shader.from_glsl('float doubled(float x) { return x * 2.0; }', 'embedded://render/maths.glsl')
	lighting := Shader.from_glsl('float brighten(float x) { return x + 0.1; }', 'embedded://pbr/render/lighting.glsl')
	root := Shader.from_glsl('
import pbr::render::lighting::brighten;

out vec4 frag_color;
void main() {
    float value = render::maths::doubled(1.0);
    @if(BRIGHT) { value = brighten(value); }
    frag_color = vec4(value);
}
',
		'shaders/root.glsl')
	return maths, lighting, root
}

fn sample_ids() (ShaderId, ShaderId, ShaderId) {
	return ShaderId(1), ShaderId(2), ShaderId(3)
}

fn set_test_shaders(mut cache ShaderCache) (ShaderId, ShaderId, ShaderId) {
	maths, lighting, root := sample_shaders()
	maths_id, lighting_id, root_id := sample_ids()
	cache.set_shader(maths_id, maths)
	cache.set_shader(lighting_id, lighting)
	cache.set_shader(root_id, root)
	return maths_id, lighting_id, root_id
}

fn test_import_resolution() {
	mut cache := ShaderCache{}
	maths_id, lighting_id, root_id := set_test_shaders(mut cache)
	compiled := cache.get(0, root_id, [def_bool('BRIGHT', true)])!
	assert compiled.contains('void main')
	assert compiled.contains('* 2.0')
	assert compiled.contains('+ 0.1')

	maths, lighting, _ := sample_shaders()
	assert CachedPipelineId(0) in cache.set_shader(lighting_id, lighting)
	cache.get(0, root_id, [def_bool('BRIGHT', true)]) or {}
	assert CachedPipelineId(0) in cache.set_shader(maths_id, maths)
}

fn test_constants_module() {
	mut cache := ShaderCache{}
	mut s := Shader.from_glsl('
layout(binding = constants::MATERIAL_BIND_GROUP) uniform material { float scale; };
layout(binding = 0) uniform batch_block { vec4 batch[constants::BATCH_SIZE]; };

out vec4 frag_color;
void main() {
    frag_color = vec4(scale) + batch[0];
}
',
		'shaders/constants_user.glsl')
	s.shader_defs = [def_uint('BATCH_SIZE', 4)]
	id := ShaderId(7)
	cache.set_shader(id, s)
	compiled := cache.get(0, id, [def_uint('MATERIAL_BIND_GROUP', 2)])!
	assert compiled.contains('= 2;')
	assert compiled.contains('= 4;')
}

fn test_compile_error_display_names() {
	mut cache := ShaderCache{}
	maths, _, root := sample_shaders()
	maths_id, lighting_id, root_id := sample_ids()
	// GLSL itself is only parsed by sokol-shdc; the preprocessor reports
	// the errors it can see, such as an unclosed block.
	broken_lighting := Shader.from_glsl('float brighten(float x) { return x + ; ',
		'embedded://pbr/render/lighting.glsl')
	cache.set_shader(maths_id, maths)
	cache.set_shader(lighting_id, broken_lighting)
	cache.set_shader(root_id, root)
	cache.get(0, root_id, [def_bool('BRIGHT', true)]) or {
		assert err is ShaderCacheError
		e := err as ShaderCacheError
		assert e.kind == .process_shader_error
		assert err.msg().contains('embedded://pbr/render/lighting.glsl')
		return
	}
	assert false, 'syntax error'
}

fn test_import_retry() {
	mut cache := ShaderCache{}
	maths, lighting, root := sample_shaders()
	maths_id, lighting_id, root_id := sample_ids()
	cache.set_shader(root_id, root)
	mut failed := false
	cache.get(0, root_id, []) or {
		e := err as ShaderCacheError
		assert e.kind == .shader_import_not_yet_available
		failed = true
	}
	assert failed
	cache.set_shader(lighting_id, lighting)
	cache.set_shader(maths_id, maths)
	cache.get(0, root_id, [])!
}

fn test_library_def_scoping() {
	mut cache := ShaderCache{}
	mut lib_a := Shader.from_glsl('layout(binding = 0) uniform batch_a_block { vec4 batch_a[constants::BATCH_SIZE]; };',
		'embedded://lib_a/bindings.glsl')
	lib_a.shader_defs = [def_uint('BATCH_SIZE', 3)]
	mut lib_b := Shader.from_glsl('layout(binding = 0) uniform batch_b_block { vec4 batch_b[constants::BATCH_SIZE]; };',
		'embedded://lib_b/bindings.glsl')
	lib_b.shader_defs = [def_uint('BATCH_SIZE', 7)]
	root_a := Shader.from_glsl('
import lib_a::bindings::batch_a;
out vec4 frag_color;
void main() { frag_color = batch_a[0]; }
',
		'shaders/root_a.glsl')
	root_b := Shader.from_glsl('
import lib_b::bindings::batch_b;
out vec4 frag_color;
void main() { frag_color = batch_b[0]; }
',
		'shaders/root_b.glsl')
	cache.set_shader(1, lib_a)
	cache.set_shader(2, lib_b)
	cache.set_shader(3, root_a)
	cache.set_shader(4, root_b)
	compiled_a := cache.get(0, 3, [])!
	compiled_b := cache.get(1, 4, [])!
	assert compiled_a.contains('= 3;') && !compiled_a.contains('= 7;')
	assert compiled_b.contains('= 7;') && !compiled_b.contains('= 3;')
}

fn test_cyclic_import_invalidation() {
	mut cache := ShaderCache{}
	module_a := Shader.from_glsl('import cycle::b::from_b;\nfloat from_a() { return 1.0; }',
		'embedded://cycle/a.glsl')
	module_b := Shader.from_glsl('import cycle::a::from_a;\nfloat from_b() { return 2.0; }',
		'embedded://cycle/b.glsl')
	cache.set_shader(1, module_a)
	cache.set_shader(2, module_b)
	module_a2 := Shader.from_glsl('import cycle::b::from_b;\nfloat from_a() { return 3.0; }',
		'embedded://cycle/a.glsl')
	cache.set_shader(1, module_a2)
}
