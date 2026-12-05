module compile

import volery.internal.glslang
import volery.internal.spirv_cross as spvc

// NativeStage is a shader stage compiled for the native-API escape hatch
// (`render.native_*`), which sokol's pipelines cannot take: ray queries in
// compute shaders, task and mesh shaders.
pub enum NativeStage {
	vertex
	fragment
	compute
	task
	mesh
}

// NativeShader is one stage as Metal Shading Language.
pub struct NativeShader {
pub:
	msl   string
	entry string // the entry point in `msl` (SPIRV-Cross renames `main`)
}

// native_msl_version is MSL 3.1 (macOS 14, iOS 17): ray queries need 2.3,
// mesh shaders 3.0.
const native_msl_version = u32(30100)

// native_msl compiles one GLSL stage (`#version 460`, Vulkan rules, any
// extension glslang knows such as `GL_EXT_ray_query` or `GL_EXT_mesh_shader`)
// to MSL. Bindings keep their GLSL numbers: `binding = n` becomes buffer,
// texture or sampler index n. No sokol-shdc annotations are read.
pub fn native_msl(source string, stage NativeStage, name string) !NativeShader {
	gstage := match stage {
		.vertex { glslang.Stage.vertex }
		.fragment { glslang.Stage.fragment }
		.compute { glslang.Stage.compute }
		.task { glslang.Stage.task }
		.mesh { glslang.Stage.mesh }
	}
	r := glslang.compile_native(gstage, source, name) or {
		return error('${name} (${stage}): ${err.msg()}')
	}
	mut x := spvc.new_context()!
	defer {
		x.free()
	}
	c := x.compiler(r.words, .msl)!
	c.set_options([
		bool_opt(spvc.option_emit_line_directives, false),
		uint_opt(spvc.option_msl_version, native_msl_version),
		uint_opt(spvc.option_msl_platform, $if ios {
			spvc.msl_platform_ios
		} $else {
			spvc.msl_platform_macos
		}),
		bool_opt(spvc.option_msl_enable_decoration_binding, true),
	])!
	msl := c.compile() or { return error('${name} (${stage}): ${err.msg()}') }
	return NativeShader{
		msl:   msl
		entry: 'main0'
	}
}
