module pbr

import volery.pkg.render

// MaterialRasterState overrides only material-owned raster state. Mesh topology,
// index format, target formats and sample count remain canonical view/mesh data.
pub struct MaterialRasterState {
pub:
	cull_mode  ?render.Face
	depth_bias render.DepthBiasState
	// depth_compare replaces the pass's depth test (Bevy's `specialize`
	// setting `descriptor.depth_stencil.depth_compare`, as forward decals do
	// with `Always`); none keeps the mesh pipeline's reverse-Z test.
	depth_compare ?render.CompareFunction
}

fn material_raster_key(raster ?MaterialRasterState) string {
	state := raster or { return 'default' }
	cull := if mode := state.cull_mode { int(mode) + 1 } else { 0 }
	compare := if c := state.depth_compare { int(c) + 1 } else { 0 }
	return '${cull}:${state.depth_bias.key()}:${compare}'
}
