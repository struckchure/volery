module compile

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
