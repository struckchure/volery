module compile

import volery.pkg.shader

// version identifies this compiler's output, as the variant store's key:
// the SPIR-V libraries' id (`tools/deps.vsh`, the directory under
// vendor/bin/spirv/ that internal/glslang links) and a revision of this
// module, bumped whenever a change alters the variants it makes.
pub const version = 'volery-shader-compile-2+spirv-144a88fb'

// variant_compiler is this compiler for `shader.VariantTable.from_sources`.
pub fn variant_compiler() shader.VariantCompiler {
	return shader.VariantCompiler{
		version: version
		compile: compile
	}
}
