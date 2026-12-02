// UI material vertex stage and its output, ported from Bevy 0.20
// `bevy_ui_render/src/ui_vertex_output.wesl` (`UiVertexOutput`) and
// `ui_material.wesl` (the default vertex shader).
//
// A UI material program (`ui_render.UiMaterial`) draws the UI pipeline's
// vertices (`quads.build_ui_mesh`: CPU-clipped polygons in physical pixels
// of the view, the `ui_render::ui` layout) with its own fragment shader:
//
//   @vs my_material_vs
//   import ui_render::ui_vertex_output::ui_material_vertex;
//   void main() { ui_material_vertex(); }
//   @end
//
//   @fs my_material_fs
//   import ui_render::ui_vertex_output::{UiVertexOutput, ui_vertex_output};
//   layout(location = 0) out vec4 frag_color;
//   vec4 fragment(UiVertexOutput in_) { ... }
//   void main() { frag_color = fragment(ui_vertex_output()); }
//   @end
//
// Volery: Bevy binds a material's uniform struct at group 1; here a
// material's values (`quads.MaterialNode.params`, up to four floats) travel
// in the vertex `params` attribute and reach the fragment as
// `UiVertexOutput.params`, so nodes with different values share a batch.
// `border_widths` are pixels (left, top, right, bottom), as Bevy's vertex
// data; the radii are ordered top left, top right, bottom right, bottom left.

struct UiVertexOutput {
    vec2 uv;
    // Border widths in pixels: left, top, right, bottom.
    vec4 border_widths;
    // Border radius x values in pixels: top left, top right, bottom right, bottom left.
    vec4 border_radius_x;
    // Border radius y values in pixels: top left, top right, bottom right, bottom left.
    vec4 border_radius_y;
    // The size of the node in pixels: width, height.
    vec2 size;
    // The material's values (`quads.MaterialNode.params`).
    vec4 params;
};

@if(VOLERY_VERTEX)
layout(binding = 0) uniform ui_view {
    vec4 viewport; // width, height (physical pixels), unused, unused
};

// The `ui_render::ui` vertex layout; colours, gradient ranges and flags
// (locations 2, 3, 8) are not read by materials.
@if(VOLERY_VERTEX)
layout(location = 0) in vec4 pos_uv; // position.xy, uv.xy
@if(VOLERY_VERTEX)
layout(location = 1) in vec4 point_size; // node-local point.xy, quad size.xy
@if(VOLERY_VERTEX)
layout(location = 4) in vec4 radius_x_in;
@if(VOLERY_VERTEX)
layout(location = 5) in vec4 radius_y_in;
@if(VOLERY_VERTEX)
layout(location = 6) in vec4 border_in;
@if(VOLERY_VERTEX)
layout(location = 7) in vec4 params_in;

@if(VOLERY_VERTEX)
layout(location = 0) out vec2 ui_uv;
@if(VOLERY_VERTEX)
layout(location = 1) flat out vec4 ui_border_widths;
@if(VOLERY_VERTEX)
layout(location = 2) flat out vec4 ui_border_radius_x;
@if(VOLERY_VERTEX)
layout(location = 3) flat out vec4 ui_border_radius_y;
@if(VOLERY_VERTEX)
layout(location = 4) flat out vec2 ui_size;
@if(VOLERY_VERTEX)
layout(location = 5) flat out vec4 ui_params;

@if(VOLERY_FRAGMENT)
layout(location = 0) in vec2 ui_uv;
@if(VOLERY_FRAGMENT)
layout(location = 1) flat in vec4 ui_border_widths;
@if(VOLERY_FRAGMENT)
layout(location = 2) flat in vec4 ui_border_radius_x;
@if(VOLERY_FRAGMENT)
layout(location = 3) flat in vec4 ui_border_radius_y;
@if(VOLERY_FRAGMENT)
layout(location = 4) flat in vec2 ui_size;
@if(VOLERY_FRAGMENT)
layout(location = 5) flat in vec4 ui_params;

// ui_material_vertex is Bevy's `ui_material.wesl` `vertex`: the position
// in physical pixels of the view to clip space, the rest passed through.
@if(VOLERY_VERTEX)
void ui_material_vertex() {
    vec2 ndc = vec2(pos_uv.x / viewport.x * 2.0 - 1.0, 1.0 - pos_uv.y / viewport.y * 2.0);
    gl_Position = vec4(ndc, 0.0, 1.0);
    ui_uv = pos_uv.zw;
    ui_size = point_size.zw;
    ui_border_widths = border_in;
    ui_border_radius_x = radius_x_in;
    ui_border_radius_y = radius_y_in;
    ui_params = params_in;
}

// ui_vertex_output gathers the fragment's inputs (Bevy's `in: UiVertexOutput`).
@if(VOLERY_FRAGMENT)
UiVertexOutput ui_vertex_output() {
    UiVertexOutput o;
    o.uv = ui_uv;
    o.border_widths = ui_border_widths;
    o.border_radius_x = ui_border_radius_x;
    o.border_radius_y = ui_border_radius_y;
    o.size = ui_size;
    o.params = ui_params;
    return o;
}
