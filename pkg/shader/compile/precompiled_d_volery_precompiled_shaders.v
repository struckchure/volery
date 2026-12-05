module compile

import volery.pkg.shader

// A `-d volery_precompiled_shaders` build has no shader compiler: glslang
// and SPIRV-Cross are left out (decision 6 of the Phase 12 spec), and every
// variant comes from the store that the build tool filled in advance
// (`tools/shaders.vsh --warm`). The *_notd_volery_precompiled_shaders.v
// files are the compiler; this file stands in for it.

// compile reports a variant that the build did not precompile.
pub fn compile(source string, dialect shader.Dialect, name string) ![]shader.ShaderVariant {
	return error('not precompiled, and this build has no shader compiler (-d volery_precompiled_shaders); add it to variants.manifest')
}

// native_msl needs the compiler, which this build leaves out.
pub fn native_msl(source string, stage NativeStage, name string) !NativeShader {
	return error('${name}: native shaders need the shader compiler, which -d volery_precompiled_shaders leaves out')
}
