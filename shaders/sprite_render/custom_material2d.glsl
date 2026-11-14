// Example attribute-schema Material2d: a uniform tint and a keyed pattern.
@vs custom_material2d_vs
import pbr::render::mesh_vertex::mesh_vertex;
void main() {
    mesh_vertex();
}
@end

@fs custom_material2d_fs
import pbr::render::forward_io::VertexOutput;
@if(TONEMAP_IN_SHADER)
import core_pipeline::tonemapping::{tone_mapping, view_color_grading, screen_space_dither};
@if(TONEMAP_IN_SHADER && DEBAND_DITHER)
import render::maths::powsafe;
layout(binding = 3) uniform CustomMaterial2dParams {
    vec4 tint;
} material2d;
layout(location = 0) out vec4 frag_color;
void main() {
    vec4 color = material2d.tint;
@if(CHECKERED) {
    vec2 uv = vec2(0.0);
@if(VERTEX_UVS_A)
    uv = mesh.uv;
    color.rgb *= mix(0.25, 1.0, mod(floor(uv.x * 8.0) + floor(uv.y * 8.0), 2.0));
}
@if(TONEMAP_IN_SHADER)
    color.rgb = tone_mapping(color, view_color_grading()).rgb;
@if(TONEMAP_IN_SHADER && DEBAND_DITHER) {
    color.rgb = powsafe(color.rgb, 1.0 / 2.2);
    color.rgb += screen_space_dither(gl_FragCoord.xy);
    color.rgb = powsafe(color.rgb, 2.2);
}
    frag_color = color;
}
@end
@program custom_material2d custom_material2d_vs custom_material2d_fs
