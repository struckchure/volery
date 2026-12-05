// volery_glslang: GLSL to optimized SPIR-V with glslang and SPIRV-Tools,
// done the way sokol-shdc does it (sokol-tools 8ddcfe3, src/shdc/spirv.cc),
// behind a C interface for internal/glslang. Our code, compiled by
// `v run tools/deps.vsh --spirv`; glslang and SPIRV-Tools are unmodified.
#ifndef VOLERY_GLSLANG_H
#define VOLERY_GLSLANG_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

// Shader stages, as sokol-shdc's snippet types.
enum {
	VOLERY_GLSLANG_VERTEX = 0,
	VOLERY_GLSLANG_FRAGMENT = 1,
	VOLERY_GLSLANG_COMPUTE = 2,
	VOLERY_GLSLANG_TASK = 3,
	VOLERY_GLSLANG_MESH = 4,
};

// Or-ed into the stage: compile for the native-API escape hatch (Vulkan 1.3
// rules, SPIR-V 1.4) instead of sokol-shdc's Vulkan 1.0 / SPIR-V 1.0.
// Ray queries and mesh shaders need it.
enum {
	VOLERY_GLSLANG_NATIVE = 0x100,
};

// Binding kinds, as sokol-shdc's BindSlot::Type.
enum {
	VOLERY_GLSLANG_UNIFORM_BLOCK = 1,
	VOLERY_GLSLANG_TEXTURE = 2,
	VOLERY_GLSLANG_STORAGE_BUFFER = 3,
	VOLERY_GLSLANG_STORAGE_IMAGE = 4,
	VOLERY_GLSLANG_SAMPLER = 5,
};

// Binding qualifiers, as sokol-shdc's BindSlot::Qualifier.
enum {
	VOLERY_GLSLANG_READONLY = 1,
	VOLERY_GLSLANG_WRITEONLY = 2,
};

// One live resource from glslang's program reflection, in reflection order.
typedef struct volery_glslang_binding {
	int binding;
	int kind;
	int qualifiers;
	char *name;
} volery_glslang_binding;

// The result of one compile. `ok` is 0 when parsing, linking or IO mapping
// failed; `log` then holds glslang's info logs (it may hold warnings when
// `ok` is 1). Free with volery_glslang_free.
typedef struct volery_glslang_result {
	int ok;
	uint32_t *words;
	size_t word_count;
	volery_glslang_binding *bindings;
	int binding_count;
	int max_fs_output_location;
	char *log;
} volery_glslang_result;

// volery_glslang_compile compiles one stage. `name` is the source name
// glslang reports in its logs. Safe to call from several threads at once.
volery_glslang_result volery_glslang_compile(int stage, const char *source, size_t len, const char *name);

void volery_glslang_free(volery_glslang_result *res);

#ifdef __cplusplus
}
#endif

#endif
