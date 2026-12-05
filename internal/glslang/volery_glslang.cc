// volery_glslang.cc: see volery_glslang.h. Each step mirrors
// sokol-tools 8ddcfe3 src/shdc/spirv.cc (`compile` and `spirv_optimize`),
// so the SPIR-V and the binding list match what sokol-shdc produces.
#include "volery_glslang.h"

#include <cstdlib>
#include <cstring>
#include <mutex>
#include <string>
#include <vector>

#include "glslang/Public/ShaderLang.h"
#include "glslang/Public/ResourceLimits.h"
#include "glslang/Include/Types.h"
#include "glslang/SPIRV/GlslangToSpv.h"
#include "spirv-tools/libspirv.hpp"
#include "spirv-tools/optimizer.hpp"

namespace {

std::once_flag init_once;

char *dup_str(const std::string &s) {
	char *p = static_cast<char *>(std::malloc(s.size() + 1));
	std::memcpy(p, s.c_str(), s.size() + 1);
	return p;
}

void append_log(std::string &log, const char *text) {
	if (text != nullptr && text[0] != 0) {
		log += text;
	}
}

// spirv_optimize is sokol-shdc's pass list, in its order.
void spirv_optimize(std::vector<uint32_t> &spirv, bool native) {
	spvtools::Optimizer optimizer(native ? SPV_ENV_UNIVERSAL_1_4 : SPV_ENV_UNIVERSAL_1_2);
	optimizer.SetMessageConsumer(
		[](spv_message_level_t, const char *, const spv_position_t &, const char *) {});
	optimizer.RegisterPass(spvtools::CreateDeadBranchElimPass());
	optimizer.RegisterPass(spvtools::CreateEliminateDeadFunctionsPass());
	optimizer.RegisterPass(spvtools::CreateScalarReplacementPass());
	optimizer.RegisterPass(spvtools::CreateLocalAccessChainConvertPass());
	optimizer.RegisterPass(spvtools::CreateLocalSingleBlockLoadStoreElimPass());
	optimizer.RegisterPass(spvtools::CreateLocalSingleStoreElimPass());
	optimizer.RegisterPass(spvtools::CreateSimplificationPass());
	optimizer.RegisterPass(spvtools::CreateAggressiveDCEPass(true));
	optimizer.RegisterPass(spvtools::CreateVectorDCEPass());
	optimizer.RegisterPass(spvtools::CreateDeadInsertElimPass());
	optimizer.RegisterPass(spvtools::CreateAggressiveDCEPass(true));
	optimizer.RegisterPass(spvtools::CreateDeadBranchElimPass());
	optimizer.RegisterPass(spvtools::CreateIfConversionPass());
	optimizer.RegisterPass(spvtools::CreateSimplificationPass());
	optimizer.RegisterPass(spvtools::CreateAggressiveDCEPass(true));
	optimizer.RegisterPass(spvtools::CreateVectorDCEPass());
	optimizer.RegisterPass(spvtools::CreateDeadInsertElimPass());
	optimizer.RegisterPass(spvtools::CreateRedundancyEliminationPass());
	optimizer.RegisterPass(spvtools::CreateAggressiveDCEPass(true));
	optimizer.RegisterPass(spvtools::CreateCFGCleanupPass());
	spvtools::OptimizerOptions options;
	options.set_run_validator(false);
	optimizer.Run(spirv.data(), spirv.size(), &spirv, options);
}

struct Binding {
	int binding;
	int kind;
	int qualifiers;
	std::string name;
};

} // namespace

extern "C" volery_glslang_result volery_glslang_compile(int stage, const char *source, size_t len, const char *name) {
	std::call_once(init_once, [] { glslang::InitializeProcess(); });
	volery_glslang_result res;
	std::memset(&res, 0, sizeof(res));
	const bool native = (stage & VOLERY_GLSLANG_NATIVE) != 0;
	EShLanguage lang = EShLangVertex;
	switch (stage & 0xff) {
	case VOLERY_GLSLANG_FRAGMENT: lang = EShLangFragment; break;
	case VOLERY_GLSLANG_COMPUTE: lang = EShLangCompute; break;
	case VOLERY_GLSLANG_TASK: lang = EShLangTask; break;
	case VOLERY_GLSLANG_MESH: lang = EShLangMesh; break;
	default: break;
	}
	std::string log;
	std::vector<Binding> bindings;
	std::vector<uint32_t> spirv;
	int max_fs_output_location = 0;
	bool ok = false;
	{
		const char *sources[1] = {source};
		const int lengths[1] = {static_cast<int>(len)};
		const char *names[1] = {name};
		glslang::TShader shader(lang);
		shader.setStringsWithLengthsAndNames(sources, lengths, names, 1);
		shader.setEnvInput(glslang::EShSourceGlsl, lang, glslang::EShClientVulkan, 100);
		shader.setEnvClient(glslang::EShClientVulkan,
			native ? glslang::EShTargetVulkan_1_3 : glslang::EShTargetVulkan_1_0);
		shader.setEnvTarget(glslang::EshTargetSpv,
			native ? glslang::EShTargetSpv_1_4 : glslang::EShTargetSpv_1_0);
		shader.setAutoMapLocations(true);
		bool parsed = shader.parse(GetDefaultResources(), 100, false, EShMsgDefault);
		append_log(log, shader.getInfoLog());
		append_log(log, shader.getInfoDebugLog());
		if (parsed) {
			glslang::TProgram program;
			program.addShader(&shader);
			bool linked = program.link(EShMsgDefault);
			append_log(log, program.getInfoLog());
			append_log(log, program.getInfoDebugLog());
			bool mapped = linked && program.mapIO();
			if (linked) {
				append_log(log, program.getInfoLog());
				append_log(log, program.getInfoDebugLog());
			}
			if (mapped) {
				if (!program.buildReflection(EShReflectionSeparateBuffers)) {
					log += "program.buildReflection() failed!\n";
				}
				for (int i = 0; i < program.getNumUniformBlocks(); i++) {
					const auto &ub = program.getUniformBlock(i);
					bindings.push_back({ub.getBinding(), VOLERY_GLSLANG_UNIFORM_BLOCK, 0, ub.name});
				}
				for (int i = 0; i < program.getNumBufferBlocks(); i++) {
					const auto &sbuf = program.getBufferBlock(i);
					const int qual = sbuf.getType()->getQualifier().readonly ? VOLERY_GLSLANG_READONLY : 0;
					bindings.push_back({sbuf.getBinding(), VOLERY_GLSLANG_STORAGE_BUFFER, qual, sbuf.name});
				}
				for (int i = 0; i < program.getNumUniformVariables(); i++) {
					const auto &uniform = program.getUniform(i);
					int kind = 0;
					if (uniform.getType()->getSampler().sampler) {
						kind = VOLERY_GLSLANG_SAMPLER;
					} else if (uniform.getType()->isTexture()) {
						kind = VOLERY_GLSLANG_TEXTURE;
					} else if (uniform.getType()->isImage()) {
						kind = VOLERY_GLSLANG_STORAGE_IMAGE;
					}
					if (kind != 0) {
						const int qual = uniform.getType()->getQualifier().writeonly ? VOLERY_GLSLANG_WRITEONLY : 0;
						bindings.push_back({uniform.getBinding(), kind, qual, uniform.name});
					}
				}
				for (int i = 0; i < program.getNumPipeOutputs(); i++) {
					const auto &output = program.getPipeOutput(i);
					if (output.getType()->isBuiltIn() || !output.getType()->getQualifier().hasLocation()) {
						continue;
					}
					const int loc = static_cast<int>(output.layoutLocation());
					if (loc > max_fs_output_location) {
						max_fs_output_location = loc;
					}
				}
				const glslang::TIntermediate *im = program.getIntermediate(lang);
				spv::SpvBuildLogger spv_logger;
				glslang::SpvOptions spv_options;
				spv_options.generateDebugInfo = false;
				spv_options.stripDebugInfo = false;
				spv_options.disableOptimizer = true;
				spv_options.optimizeSize = true;
				spv_options.disassemble = false;
				spv_options.validate = false;
				spv_options.emitNonSemanticShaderDebugInfo = false;
				spv_options.emitNonSemanticShaderDebugSource = false;
				glslang::GlslangToSpv(*im, spirv, &spv_logger, &spv_options);
				log += spv_logger.getAllMessages();
				spirv_optimize(spirv, native);
				ok = true;
			}
		}
	}
	res.ok = ok ? 1 : 0;
	res.max_fs_output_location = max_fs_output_location;
	res.log = dup_str(log);
	if (ok) {
		res.word_count = spirv.size();
		res.words = static_cast<uint32_t *>(std::malloc(spirv.size() * sizeof(uint32_t)));
		std::memcpy(res.words, spirv.data(), spirv.size() * sizeof(uint32_t));
		res.binding_count = static_cast<int>(bindings.size());
		res.bindings = static_cast<volery_glslang_binding *>(
			std::calloc(bindings.size() + 1, sizeof(volery_glslang_binding)));
		for (size_t i = 0; i < bindings.size(); i++) {
			res.bindings[i].binding = bindings[i].binding;
			res.bindings[i].kind = bindings[i].kind;
			res.bindings[i].qualifiers = bindings[i].qualifiers;
			res.bindings[i].name = dup_str(bindings[i].name);
		}
	}
	return res;
}

extern "C" void volery_glslang_free(volery_glslang_result *res) {
	if (res == nullptr) {
		return;
	}
	for (int i = 0; i < res->binding_count; i++) {
		std::free(res->bindings[i].name);
	}
	std::free(res->bindings);
	std::free(res->words);
	std::free(res->log);
	std::memset(res, 0, sizeof(*res));
}
