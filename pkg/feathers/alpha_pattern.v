module feathers

import volery.pkg.app
import volery.pkg.ecs
import volery.pkg.ui_render.quads

// The checkerboard drawn behind translucent colours, ported from Bevy 0.20
// `bevy_feathers/src/alpha_pattern.rs`.
//
// Bevy's `AlphaPatternMaterial` asset, its `AlphaPatternResource` handle and
// the `on_add_alpha_pattern` observer that fills the handle into the node's
// `MaterialNode` collapse into one registered UI material key: a node
// requiring `AlphaPattern` gets `quads.MaterialNode{material:
// alpha_pattern_material}` (shader `shaders/feathers/alpha_pattern.glsl`).

// alpha_pattern_material is the key of the alpha pattern UI material.
pub const alpha_pattern_material = 'feathers::alpha_pattern'

// AlphaPattern marks a node that draws the alpha pattern (Bevy's
// `AlphaPattern`).
pub struct AlphaPattern {}

// required adds the alpha pattern's `MaterialNode` (Bevy's scenes insert
// `MaterialNode::<AlphaPatternMaterial>` next to `AlphaPattern`, and its
// observer fills in the material handle).
pub fn (a AlphaPattern) required() []ecs.Required {
	return [ecs.require(alpha_pattern_material_node())]
}

// alpha_pattern_material_node returns a `MaterialNode` drawn with the alpha
// pattern material.
pub fn alpha_pattern_material_node() quads.MaterialNode {
	return quads.MaterialNode{
		material: alpha_pattern_material
	}
}

// AlphaPatternPlugin registers the alpha pattern UI material (Bevy's
// `AlphaPatternPlugin` with `UiMaterialPlugin::<AlphaPatternMaterial>`).
pub struct AlphaPatternPlugin {}

// build registers the material.
pub fn (p AlphaPatternPlugin) build(mut a app.App) {
	a.add_plugins(quads.UiMaterialPlugin{
		key:           alpha_pattern_material
		shader_module: 'feathers::alpha_pattern'
	})
}
