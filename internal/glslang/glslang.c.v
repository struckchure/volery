// volery.internal.glslang: GLSL to optimized SPIR-V with glslang and
// SPIRV-Tools (vendor/glslang, vendor/SPIRV-Tools, KhronosGroup; BSD-3,
// Apache-2.0 and others, see their LICENSE files), through
// volery_glslang.cc, which does what sokol-shdc does (volery_glslang.h).
// Only `shader` may import this module (docs/modules.md allowlist).
//
// The static libraries and the glue object are built by
// `v run tools/deps.vsh --spirv` into vendor/bin/spirv/<id>/
// (vendor/README.md); keep the directory below in step with `spirv_libs`
// in tools/deps.vsh. They are C++: programs that import this module link
// the C++ runtime.
//
// Ownership: `compile` copies the result into V memory and frees the C
// side before returning. Calls may run on any thread.
module glslang

#flag -I @DIR
#flag @DIR/../../vendor/bin/spirv/144a88fb/volery_glslang.o
#flag @DIR/../../vendor/bin/spirv/144a88fb/lib/libglslang.a
#flag @DIR/../../vendor/bin/spirv/144a88fb/lib/libMachineIndependent.a
#flag @DIR/../../vendor/bin/spirv/144a88fb/lib/libGenericCodeGen.a
#flag @DIR/../../vendor/bin/spirv/144a88fb/lib/libOSDependent.a
#flag @DIR/../../vendor/bin/spirv/144a88fb/lib/libSPIRV.a
#flag @DIR/../../vendor/bin/spirv/144a88fb/lib/libglslang-default-resource-limits.a
#flag @DIR/../../vendor/bin/spirv/144a88fb/lib/libSPIRV-Tools-opt.a
#flag @DIR/../../vendor/bin/spirv/144a88fb/lib/libSPIRV-Tools.a
#flag darwin -lc++
#flag ios -lc++
#flag linux -lstdc++ -lpthread -lm
#flag windows -lstdc++

#include "volery_glslang.h"

@[typedef]
struct C.volery_glslang_binding {
	binding    int
	kind       int
	qualifiers int
	name       &char
}

@[typedef]
struct C.volery_glslang_result {
	ok                     int
	words                  &u32
	word_count             uint
	bindings               &C.volery_glslang_binding
	binding_count          int
	max_fs_output_location int
	log                    &char
}

fn C.volery_glslang_compile(stage int, source &char, len uint, name &char) C.volery_glslang_result
fn C.volery_glslang_free(res &C.volery_glslang_result)

// Stage is a shader stage.
pub enum Stage {
	vertex   = 0
	fragment = 1
	compute  = 2
	task     = 3
	mesh     = 4
}

// native_flag is or-ed into the stage for `compile_native`.
const native_flag = 0x100

// BindingKind is what a binding holds (sokol-shdc's BindSlot::Type).
pub enum BindingKind {
	uniform_block  = 1
	texture        = 2
	storage_buffer = 3
	storage_image  = 4
	sampler        = 5
}

// Binding is one live resource from glslang's program reflection.
pub struct Binding {
pub:
	binding   int
	kind      BindingKind
	readonly  bool
	writeonly bool
	name      string
}

// Result is a compiled stage: SPIR-V after sokol-shdc's optimizer passes,
// its live bindings in glslang's reflection order, and the highest
// fragment output location.
pub struct Result {
pub:
	words                  []u32
	bindings               []Binding
	max_fs_output_location int
	log                    string
}

// compile compiles one GLSL stage (`#version 450`, Vulkan rules) to SPIR-V.
// `name` names the source in glslang's messages. On failure the error is
// glslang's info log.
pub fn compile(stage Stage, source string, name string) !Result {
	return compile_stage(int(stage), source, name)
}

// compile_native compiles one GLSL stage for the native-API escape hatch:
// Vulkan 1.3 rules and SPIR-V 1.4, which ray queries and mesh shaders need.
// Glue objects built before Phase 14 ignore the flag, so these extensions
// then fail with glslang's message; `tools/deps.vsh` rebuilds the glue.
pub fn compile_native(stage Stage, source string, name string) !Result {
	return compile_stage(int(stage) | native_flag, source, name) or {
		if err.msg().contains('for this stage') {
			return error('${err.msg()}\n(if this stage is right, the glslang glue object predates Phase 14 T14a and ignores the native target: run `v run tools/deps.vsh`)')
		}
		return err
	}
}

fn compile_stage(stage int, source string, name string) !Result {
	mut r := C.volery_glslang_compile(stage, &char(source.str), uint(source.len), &char(name.str))
	defer {
		C.volery_glslang_free(&r)
	}
	log := unsafe { cstring_to_vstring(r.log) }
	if r.ok == 0 {
		return error(if log.len > 0 { log } else { 'glslang: compile failed' })
	}
	mut words := []u32{len: int(r.word_count)}
	unsafe { vmemcpy(words.data, r.words, int(r.word_count) * 4) }
	mut bindings := []Binding{cap: r.binding_count}
	for i in 0 .. r.binding_count {
		b := unsafe { r.bindings[i] }
		bindings << Binding{
			binding:   b.binding
			kind:      unsafe { BindingKind(b.kind) }
			readonly:  b.qualifiers & 1 != 0
			writeonly: b.qualifiers & 2 != 0
			name:      unsafe { cstring_to_vstring(b.name) }
		}
	}
	return Result{
		words:                  words
		bindings:               bindings
		max_fs_output_location: r.max_fs_output_location
		log:                    log
	}
}
