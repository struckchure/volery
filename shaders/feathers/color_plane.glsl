// This shader draws the color plane in various color spaces. Ported from
// Bevy 0.20 `bevy_feathers/src/assets/shaders/color_plane.wesl`; a UI
// material (`ui_render/ui_vertex_output.glsl`) registered by Feathers'
// ColorPlanePlugin once per plane (`quads.UiMaterialPlugin` keys
// `feathers::color_plane_<plane>` with defs PLANE_RG / PLANE_RB / PLANE_GB /
// PLANE_HS / PLANE_HL / PLANE_OKHS / PLANE_OKHL, Bevy's `specialize`).
//
// Volery: Bevy's `ColorPlaneUniform { fixed_channel }` (group 1) is the
// material value `params.x` (`quads.MaterialNode.params[0]`).

@vs color_plane_vs
import ui_render::ui_vertex_output::ui_material_vertex;

void main() {
    ui_material_vertex();
}
@end

@fs color_plane_fs
import ui_render::ui_vertex_output::{UiVertexOutput, ui_vertex_output};
import render::color_operations::{srgb_to_linear_rgb, hsl_to_linear_rgb, okhsl_to_linear_rgb};

layout(location = 0) out vec4 frag_color;

vec4 fragment(UiVertexOutput in_) {
    vec2 uv = in_.uv;
    float fixed_channel = in_.params.x;
@if(PLANE_RG)
    return vec4(srgb_to_linear_rgb(vec3(uv.x, 1.0 - uv.y, fixed_channel)), 1.0);
@elif(PLANE_RB)
    return vec4(srgb_to_linear_rgb(vec3(uv.x, fixed_channel, 1.0 - uv.y)), 1.0);
@elif(PLANE_GB)
    return vec4(srgb_to_linear_rgb(vec3(fixed_channel, uv.x, 1.0 - uv.y)), 1.0);
@elif(PLANE_HS)
    return vec4(hsl_to_linear_rgb(vec3(uv.x, 1.0 - uv.y, fixed_channel)), 1.0);
@elif(PLANE_HL)
    return vec4(hsl_to_linear_rgb(vec3(uv.x, fixed_channel, 1.0 - uv.y)), 1.0);
@elif(PLANE_OKHS)
    return vec4(okhsl_to_linear_rgb(vec3(uv.x, 1.0 - uv.y, fixed_channel)), 1.0);
@elif(PLANE_OKHL)
    return vec4(okhsl_to_linear_rgb(vec3(uv.x, fixed_channel, 1.0 - uv.y)), 1.0);
@else
    // Error color
    return vec4(1.0, 0.0, 1.0, 1.0);
}

void main() {
    frag_color = fragment(ui_vertex_output());
}
@end

@program color_plane color_plane_vs color_plane_fs
