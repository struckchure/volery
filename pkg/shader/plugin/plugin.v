// Module plugin holds the asset side of `volery.shader`: `ShaderLoader`
// and `ShaderPlugin` (the `init_asset::<Shader>()` and
// `init_asset_loader::<ShaderLoader>()` Bevy's render plugin does). It is a
// submodule so that `volery.shader`, which `tools/shaders.vsh` imports,
// does not pull in `volery.asset` and the ECS.
module plugin

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.shader

// ShaderLoader loads `.glsl` shader assets (Bevy's `ShaderLoader`). The
// asset-path shaders a shader imports are loaded as its dependencies.
pub struct ShaderLoader {}

// extensions lists the file extensions the loader handles.
pub fn (l &ShaderLoader) extensions() []string {
	return ['glsl']
}

// load reads a shader and requests the asset-path shaders it imports.
pub fn (l &ShaderLoader) load(bytes []u8, settings &shader.ShaderSettings, mut ctx asset.LoadContext) !shader.Shader {
	path := ctx.path.str().replace('\\', '/')
	mut s := shader.Shader.from_glsl(bytes.bytestr(), path)
	s.shader_defs = settings.shader_defs.clone()
	mut deps := []string{}
	for dep in s.file_dependencies {
		// Item imports are scanned as both module and item candidates;
		// only the files that exist are dependencies.
		ctx.read_asset_bytes(dep) or { continue }
		ctx.load_owned[shader.Shader](dep)
		deps << dep
	}
	s.file_dependencies = deps
	return s
}

// ShaderPlugin registers the `Shader` asset and its loader.
pub struct ShaderPlugin {}

// build registers the asset type and loader.
pub fn (p ShaderPlugin) build(mut a app.App) {
	asset.init_asset[shader.Shader](mut a)
	asset.register_loader[ShaderLoader, shader.Shader, shader.ShaderSettings](mut a, ShaderLoader{})
}
