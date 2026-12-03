module shader

fn flags(names ...string) map[string]bool {
	mut m := map[string]bool{}
	for n in names {
		m[n] = true
	}
	return m
}

fn squash(s string) string {
	return s.split_any(' \n\t').filter(it.len > 0).join(' ').replace(' )', ')')
}

fn test_conditions() {
	f := flags('A', 'B')
	assert eval_condition('A', f)!
	assert !eval_condition('C', f)!
	assert eval_condition('A && !C', f)!
	assert eval_condition('C || (A && B)', f)!
	assert !eval_condition('!(A || C)', f)!
	assert eval_condition('true', f)!
	eval_condition('A &&', f) or { return }
	assert false
}

fn test_if_on_declarations_members_and_parameters() {
	src := '
@if(A) const float x = 1.0;
struct S {
    float a;
    @if(B) float b;
    @if(!B) int c;
};
float f(float p, @if(A) float q, @if(B) float r) { return p; }
'
	out := squash(apply_conditionals(src, flags('A'))!)
	assert out.contains('const float x = 1.0;')
	assert out.contains('struct S { float a; int c; };')
	assert out.contains('float f(float p, float q) { return p; }')
	out2 := squash(apply_conditionals(src, flags('B'))!)
	assert !out2.contains('const float x')
	assert out2.contains('struct S { float a; float b; };')
	assert out2.contains('float f(float p, float r)')
}

fn test_if_elif_else_on_statements() {
	src := '
float g(float v) {
    @if(A)
    v = 1.0;
    @elif(B) {
        v = 2.0;
        @if(C) v += 1.0;
    }
    @else
    v = 3.0;
    @if(A) if (v > 0.0) { v = 4.0; } else { v = 5.0; }
    return v;
}
'
	a := squash(apply_conditionals(src, flags('A'))!)
	assert a.contains('{ v = 1.0; if (v > 0.0) { v = 4.0; } else { v = 5.0; } return v; }')
	b := squash(apply_conditionals(src, flags('B', 'C'))!)
	assert b.contains('{ { v = 2.0; v += 1.0; } return v; }')
	c := squash(apply_conditionals(src, map[string]bool{})!)
	assert c.contains('{ v = 3.0; return v; }')
}

fn test_if_on_functions_and_blocks_keeps_lines() {
	src := '@if(A)\nvoid f() {\n}\n@if(A) layout(binding=0) uniform U {\n float u;\n} u;\nint k;\n'
	out := apply_conditionals(src, map[string]bool{})!
	assert out.count('\n') == src.count('\n')
	assert squash(out) == 'int k;'
	kept := squash(apply_conditionals(src, flags('A'))!)
	assert kept == 'void f() { } layout(binding=0) uniform U { float u; } u; int k;'
}

fn test_comments_are_not_conditions() {
	src := '// @if(A) is documented here\nfloat x; /* @if(B) */ float y;'
	assert apply_conditionals(src, map[string]bool{})! == src
}

struct MapResolver {
	shaders map[string]&Shader
}

fn (r MapResolver) resolve_module(key string) ?&Shader {
	return r.shaders[key] or { return none }
}

fn library(shaders []Shader) MapResolver {
	mut m := map[string]&Shader{}
	for s in shaders {
		m[s.module_key() or { panic('no key') }] = &Shader{
			...s
		}
	}
	return MapResolver{m}
}

fn test_imports_aliases_package_and_sections() {
	view := Shader.from_glsl('layout(binding=0) uniform View { mat4 clip_from_world; } view;',
		'embedded://render/view.glsl')
	maths := Shader.from_glsl('const float PI = 3.14159;\nfloat twice(float x) { return x * 2.0; }',
		'embedded://render/maths.glsl')
	funcs := Shader.from_glsl('import render::maths;\nfloat area(float r) { return maths::PI * r * r; }',
		'embedded://pbr/render/funcs.glsl')
	root := Shader.from_glsl('@ctype mat4 Mat4
@vs vs
import render::view::{View};
#import package::render::funcs as f
in vec3 position;
void main() {
    gl_Position = view.clip_from_world * vec4(position * f::area(1.0), constants::SCALE);
}
@end
@fs fs
import render::maths::twice;
out vec4 c;
void main() { c = vec4(twice(0.5)); }
@end
@program p vs fs
',
		'embedded://pbr/render/root.glsl')
	r := library([view, maths, funcs])
	out := compose(&root, DefSet.from([def_int('SCALE', 1)]), r)!
	vs := out.source.all_after('@vs vs').all_before('@end')
	fs := out.source.all_after('@fs fs').all_before('@end')
	assert vs.contains('const int SCALE = 1;')
	assert vs.contains('// module render::view')
	assert vs.contains('// module render::maths')
	assert vs.index('// module render::maths') or { -1 } < vs.index('// module pbr::render::funcs') or {
		-1
	}
	assert vs.contains('return PI * r * r;')
	assert vs.contains('position * area(1.0), SCALE)')
	assert !vs.contains('import')
	// Each sokol section gets its own copy of what it imports.
	assert fs.count('float twice(') == 1
	assert !fs.contains('View')
	assert out.source.contains('@ctype mat4 Mat4')
	assert out.source.contains('@program p vs fs')
	assert out.modules.len == 3
	// The imports recorded on the asset: module and item candidates.
	assert import_custom('render::view') in root.imports
	assert import_custom('pbr::render::funcs') in root.imports
}

fn test_conditional_imports_and_errors() {
	maths := Shader.from_glsl('float twice(float x) { return x * 2.0; }', 'embedded://render/maths.glsl')
	root := Shader.from_glsl('@if(USE) import render::missing::thing;\nfloat k() { return 1.0; }',
		'shaders/root.glsl')
	r := library([maths])
	compose(&root, DefSet{}, r)!
	compose(&root, DefSet.from([def('USE')]), r) or {
		assert err is ModuleNotFoundError
		assert err.msg().contains('render::missing')
		bad := Shader.from_glsl('float k() { return constants::NOPE; }', 'shaders/bad.glsl')
		compose(&bad, DefSet{}, r) or {
			assert err.msg().contains('constants::NOPE')
			return
		}
		assert false, 'unknown constant'
	}
	assert false, 'missing module'
}

fn test_def_values_round_trip() {
	for text in ['FLAG', 'OFF=false', 'N=-3', 'M=7u'] {
		assert parse_def(text)!.str() == text
	}
	assert parse_def('N=4')!.value_as_string() == '4'
	assert DefSet.from([def_uint('X', 2)], [def_bool('X', false)]).flags['X'] == false
}

fn test_stage_flags() {
	io := Shader.from_glsl('@if(VOLERY_VERTEX) layout(location = 0) out Io { vec2 uv; } io_out;\n@if(VOLERY_FRAGMENT) layout(location = 0) in Io { vec2 uv; } io_in;',
		'embedded://pbr/io.glsl')
	root := Shader.from_glsl('@vs vs\nimport pbr::io;\nvoid main() { io_out.uv = vec2(0.0); }\n@end\n@fs fs\nimport pbr::io;\nout vec4 c;\nvoid main() { c = vec4(io_in.uv, 0.0, 1.0); }\n@end\n@program p vs fs\n',
		'shaders/stages.glsl')
	out := compose(&root, DefSet{}, library([io]))!
	vs := out.source.all_after('@vs vs').all_before('@end')
	fs := out.source.all_after('@fs fs').all_before('@end')
	assert vs.contains('out Io') && !vs.contains('in Io')
	assert fs.contains('in Io') && !fs.contains('out Io')
}

fn test_module_scope_blocks_and_vertex_wrapper() {
	lib := apply_conditionals('@if(A) {\nlayout(binding = 8) uniform X { float x; } x;\nfloat y;\n}\nfloat z;',
		flags('A'))!
	assert squash(lib) == 'layout(binding = 8) uniform X { float x; } x; float y; float z;'
	root := Shader.from_glsl('@vs vs\nin vec3 p;\nvoid main() { gl_Position = vec4(p, 1.0); }\n@end\n@fs fs\nout vec4 c;\nvoid main() { c = vec4(1.0); }\n@end\n@program x vs fs\n',
		'shaders/x.glsl')
	out := compose(&root, DefSet{}, library([]))!
	vs := out.source.all_after('@vs vs').all_before('@end')
	assert vs.contains('void volery_vertex_main() {')
	assert vs.count('gl_Position.z = gl_Position.z * 2.0 - gl_Position.w;') == 1
	assert vs.count('gl_Position.y = -gl_Position.y;') == 1
	assert !out.source.all_after('@fs fs').contains('volery_vertex_main')
	off := compose(&root, DefSet.from([def('VOLERY_GL_CLIP_CONTROL')]), library([]))!
	assert !off.source.contains('gl_Position.z =')
	assert !off.source.contains('gl_Position.y =')
	window := compose(&root, DefSet.from([def('VOLERY_GL_WINDOW')]), library([]))!
	assert window.source.count('gl_Position.z = gl_Position.z * 2.0 - gl_Position.w;') == 1
	assert !window.source.contains('gl_Position.y =')
}
