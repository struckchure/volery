// ColorMaterial. Share the canonical mesh vertex, instance, view,
// tone and binding ABI; only the fragment material uniform is concrete.
@vs color_material_vs
import pbr::render::mesh_vertex::mesh_vertex;

void main() {
    mesh_vertex();
}
@end

@fs color_material_fs
import pbr::render::forward_io::VertexOutput;
@if(TONEMAP_IN_SHADER)
import core_pipeline::tonemapping::{tone_mapping, view_color_grading, screen_space_dither};
@if(TONEMAP_IN_SHADER && DEBAND_DITHER)
import render::maths::powsafe;

layout(binding = 3) uniform ColorMaterialParams {
    vec4 color;
    vec4 uv_x;
    vec4 uv_y;
    vec4 alpha;
} color_material;

@if(COLOR_TEXTURE) {
layout(binding = 20) uniform texture2D color_texture;
layout(binding = 6) uniform sampler color_sampler;
}

layout(location = 0) out vec4 frag_color;

void main() {
    vec4 color = color_material.color;
@if(VERTEX_COLORS)
    color *= mesh.color;
@if(COLOR_TEXTURE) {
    vec2 uv = vec2(0.0);
@if(VERTEX_UVS_A)
    uv = mesh.uv;
    uv = vec2(dot(color_material.uv_x.xyz, vec3(uv, 1.0)),
              dot(color_material.uv_y.xyz, vec3(uv, 1.0)));
    color *= texture(sampler2D(color_texture, color_sampler), uv);
}
    if (color_material.alpha.y == 1.0 && color.a < color_material.alpha.x) discard;
    if (color_material.alpha.y < 2.0) color.a = 1.0;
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

@program color_material color_material_vs color_material_fs
