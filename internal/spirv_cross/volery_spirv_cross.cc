// volery_spirv_cross.cc: see volery_spirv_cross.h.
#include "volery_spirv_cross.h"

#include <cstdio>
#include <exception>
#include <string>
#include <vector>

#include "spirv_cross/spirv_glsl.hpp"

namespace {

// Probe exposes the compiler's `comparison_ids`, which sokol-shdc reads
// through a cast (its UnprotectedCompiler); a subclass may read it.
class Probe : public spirv_cross::CompilerGLSL {
public:
	Probe(const uint32_t *words, size_t count) : spirv_cross::CompilerGLSL(words, count) {}
	const std::unordered_set<uint32_t> &comparisons() const { return comparison_ids; }
};

// can_flatten is sokol-shdc's Spirvcross::can_flatten_uniform_block.
bool can_flatten(const spirv_cross::Compiler &compiler, const spirv_cross::Resource &ub) {
	const spirv_cross::SPIRType &ub_type = compiler.get_type(ub.base_type_id);
	spirv_cross::SPIRType::BaseType basic = spirv_cross::SPIRType::Unknown;
	for (size_t i = 0; i < ub_type.member_types.size(); i++) {
		const spirv_cross::SPIRType &m = compiler.get_type(ub_type.member_types[i]);
		if (basic == spirv_cross::SPIRType::Unknown) {
			basic = m.basetype;
			if (basic != spirv_cross::SPIRType::Float && basic != spirv_cross::SPIRType::Int) {
				return false;
			}
		} else if (basic != m.basetype) {
			return false;
		}
	}
	return true;
}

} // namespace

extern "C" int volery_spvc_comparison_ids(const uint32_t *words, size_t word_count, uint32_t *out, int max, char *err, size_t err_len) {
	try {
		Probe compiler(words, word_count);
		spirv_cross::CompilerGLSL::Options options;
		options.emit_line_directives = false;
		options.version = 430;
		options.es = false;
		options.vulkan_semantics = false;
		options.enable_420pack_extension = false;
		options.emit_uniform_buffer_as_plain_uniforms = true;
		compiler.set_common_options(options);
		spirv_cross::ShaderResources res = compiler.get_shader_resources();
		for (const spirv_cross::Resource &ub : res.uniform_buffers) {
			if (can_flatten(compiler, ub)) {
				compiler.flatten_buffer_block(ub.id);
			}
		}
		compiler.build_combined_image_samplers();
		uint32_t binding = 0;
		for (auto &remap : compiler.get_combined_image_samplers()) {
			compiler.set_name(remap.combined_id,
				compiler.get_name(remap.image_id) + "_" + compiler.get_name(remap.sampler_id));
			compiler.set_decoration(remap.combined_id, spv::DecorationBinding, binding++);
		}
		compiler.compile();
		std::vector<uint32_t> ids(compiler.comparisons().begin(), compiler.comparisons().end());
		for (size_t i = 0; i < ids.size() && static_cast<int>(i) < max; i++) {
			out[i] = ids[i];
		}
		return static_cast<int>(ids.size());
	} catch (const std::exception &e) {
		if (err != nullptr && err_len > 0) {
			std::snprintf(err, err_len, "%s", e.what());
		}
		return -1;
	}
}
