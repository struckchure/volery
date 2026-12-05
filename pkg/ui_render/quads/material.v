module quads

import volery.pkg.app
import volery.pkg.asset
import volery.pkg.ecs
import volery.pkg.image
import volery.pkg.ui

// UI materials, ported from Bevy 0.20 `bevy_ui_render/src/ui_material.rs`
// (`UiMaterial`, `MaterialNode<M>`) and `ui_material_pipeline.rs`
// (`UiMaterialPlugin<M>`, `extract_ui_material_nodes`).
//
// Volery replaces Bevy's generic, trait-driven `UiMaterial` (an asset type
// with an `AsBindGroup` uniform and a `specialize` hook) with data:
// - a material is registered by key (`UiMaterialPlugin`), naming its
//   shader program and its shader defs (Bevy's `fragment_shader()` and
//   `specialize`); a material with several specializations (Feathers'
//   colour planes) is registered once per def set, under its own key;
// - `MaterialNode{material: key, params: [..]!}` replaces
//   `MaterialNode(Handle<M>)`: the material's uniform values are up to four
//   floats carried per node in the vertex `params` attribute
//   (`UiVertexOutput.params` in `shaders/ui_render/ui_vertex_output.glsl`)
//   instead of a per-material bind group, so nodes of one material with
//   different values still share a draw;
// - one optional image per node (`MaterialNode.image`, Bevy's `#[texture]`
//   and `#[sampler]` fields) is bound where the UI pass binds its texture,
//   view 0 and sampler 0, with the image's own sampler; nodes with different
//   images draw separately. Larger data goes into such an image (the frame
//   time graph's values, Bevy's storage buffer).
// This module only holds the CPU half (registration, extraction, batching);
// `ui_render.UiRenderPlugin` builds one pipeline per registered material.

// z_material is the draw order offset of material nodes within one stack
// index (Bevy's `stack_z_offsets::MATERIAL`).
pub const z_material = f32(0.05)

// MaterialNode draws its UI node with a registered UI material (Bevy's
// `MaterialNode<M>`): a quad of the node's size, transform, clip, border
// widths and border radius, shaded by the material's fragment shader.
pub struct MaterialNode {
pub mut:
	// material is the key of a material registered with `UiMaterialPlugin`;
	// nodes of an unregistered key are not drawn.
	material string
	// params are the material's values (Bevy's material uniform), read by its
	// shader as `UiVertexOutput.params`.
	params [4]f32
	// image is bound to the material's program at view 0 and sampler 0 when
	// set; the program must then declare it (as `ui.glsl` declares
	// `ui_texture` and `ui_sampler`), and must not when unset.
	image ?asset.Handle[image.Image]
}

// required returns the components a material node requires: a UI node
// (Bevy's `#[require(Node)]`).
pub fn (m MaterialNode) required() []ecs.Required {
	return [ecs.require(ui.Node{})]
}

// UiMaterial describes a registered UI material: its shader program, whose
// vertex stage calls `ui_render::ui_vertex_output::ui_material_vertex` and
// whose fragment stage shades `UiVertexOutput`, and the program's shader defs.
pub struct UiMaterial {
pub:
	key string
	// shader_module names the program, e.g. `feathers::alpha_pattern` for
	// `shaders/feathers/alpha_pattern.glsl` (Bevy's `fragment_shader()`).
	shader_module string
	// defs are boolean shader defs set on the program (Bevy's `specialize`).
	defs []string
}

// UiMaterials are the registered UI materials, by key (resource).
pub struct UiMaterials {
pub mut:
	materials map[string]UiMaterial
}

// get returns the material registered under `key`.
pub fn (m &UiMaterials) get(key string) ?UiMaterial {
	return m.materials[key] or { return none }
}

// UiMaterialPlugin registers a UI material (Bevy's `UiMaterialPlugin<M>`).
// It can be added once per material, and before or after the UI render
// plugin; a key registered twice keeps the last description.
pub struct UiMaterialPlugin {
pub:
	key           string
	shader_module string
	defs          []string
}

// is_unique returns false: the plugin is added once per material.
pub fn (p UiMaterialPlugin) is_unique() bool {
	return false
}

// build adds the material to `UiMaterials`.
pub fn (p UiMaterialPlugin) build(mut a app.App) {
	mut w := a.world_mut()
	register_ui_material(mut w, UiMaterial{
		key:           p.key
		shader_module: p.shader_module
		defs:          p.defs
	})
}

// register_ui_material adds `m` to the world's `UiMaterials`.
pub fn register_ui_material(mut w ecs.World, m UiMaterial) {
	w.init_resource[UiMaterials]()
	mut r := w.resource_ptr[UiMaterials]()
	r.materials[m.key] = m
}
