// This shader draws a checkerboard pattern. Ported from Bevy 0.20
// `bevy_feathers/src/assets/shaders/alpha_pattern.wesl`; a UI material
// (`ui_render/ui_vertex_output.glsl`), registered by Feathers'
// AlphaPatternPlugin as `quads.UiMaterialPlugin` key `feathers::alpha_pattern`.

@vs alpha_pattern_vs
import ui_render::ui_vertex_output::ui_material_vertex;

void main() {
    ui_material_vertex();
}
@end

@fs alpha_pattern_fs
import ui_render::ui_vertex_output::{UiVertexOutput, ui_vertex_output};
import ui_render::rounded_box::sd_rounded_box;

layout(location = 0) out vec4 frag_color;

vec4 fragment(UiVertexOutput in_) {
    vec2 uv = (in_.uv - vec2(0.5, 0.5)) * in_.size / 16.0;
    float check = ((fract(uv.x) < 0.5) != (fract(uv.y) < 0.5)) ? 1.0 : 0.0;
    vec3 bg = mix(vec3(0.2, 0.2, 0.2), vec3(0.6, 0.6, 0.6), check);

    vec2 size = vec2(in_.size.x, in_.size.y);
    // With rounded non-elliptical border radius, in.border_radius_x == in.border_radius_y.
    float external_distance = sd_rounded_box((in_.uv - 0.5) * size, size, in_.border_radius_x, in_.border_radius_y);
    float alpha = smoothstep(0.5, -0.5, external_distance);

    return vec4(bg, alpha);
}

void main() {
    frag_color = fragment(ui_vertex_output());
}
@end

@program alpha_pattern alpha_pattern_vs alpha_pattern_fs
