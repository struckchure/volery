@vs sprite_material_vs
import pbr::render::mesh_vertex::mesh_vertex;

void main() {
    mesh_vertex();
}
@end

@fs sprite_material_fs
import pbr::render::forward_io::VertexOutput;
@if(TONEMAP_IN_SHADER)
import core_pipeline::tonemapping::{tone_mapping, view_color_grading, screen_space_dither};
@if(TONEMAP_IN_SHADER && DEBAND_DITHER)
import render::maths::powsafe;

layout(binding = 3) uniform SpriteMaterialParams {
    vec4 color;
    vec4 source;
    vec4 destination;
    vec4 source_x;
    vec4 source_y;
    vec4 target_x;
    vec4 target_y;
    vec4 tile;
} sprite_material;
layout(binding = 20) uniform texture2D sprite_texture;
layout(binding = 6) uniform sampler sprite_sampler;
layout(location = 0) out vec4 frag_color;

// At a boundary choose the following region. Degenerate centers never divide
// by zero. Tiling repeats only the center interval, leaving corners unchanged.
float slice_axis(float p, vec4 dst, vec4 src, float stretch) {
    float a = dst.x;
    float b = dst.y;
    float sa = src.x;
    float sb = src.y;
    bool middle = false;
    if (p >= dst.y) {
        a = dst.y; b = dst.z; sa = src.y; sb = src.z;
        middle = true;
    }
    if (p >= dst.z) {
        a = dst.z; b = dst.w; sa = src.z; sb = src.w;
        middle = false;
    }
    float f = clamp((p - a) / max(b - a, 0.000001), 0.0, 1.0);
    if (middle && stretch > 0.0 && b - a > (sb - sa) * stretch && sb > sa) {
        f = fract((p - a) / ((sb - sa) * stretch));
    }
    return mix(sa, sb, f);
}

void main() {
    vec2 uv = vec2(0.0);
@if(VERTEX_UVS_A)
    uv = mesh.uv;
    if (sprite_material.destination.z > 0.5) {
        vec2 p = uv * sprite_material.destination.xy;
        bool center_x = p.x >= sprite_material.target_x.y && p.x < sprite_material.target_x.z;
        bool center_y = p.y >= sprite_material.target_y.y && p.y < sprite_material.target_y.z;
        float stretch_x = center_y ? sprite_material.tile.x : sprite_material.tile.y;
        float stretch_y = center_x ? sprite_material.tile.x : sprite_material.tile.y;
        uv = vec2(slice_axis(p.x, sprite_material.target_x, sprite_material.source_x, stretch_x),
                  slice_axis(p.y, sprite_material.target_y, sprite_material.source_y, stretch_y))
             / max(sprite_material.tile.zw, vec2(0.000001));
    } else {
        // No wrapping on disabled/stretched axes, including the far endpoint.
        if (sprite_material.tile.x > 1.0 && uv.x >= 0.0 && uv.x < 1.0)
            uv.x = fract(uv.x * sprite_material.tile.x);
        if (sprite_material.tile.y > 1.0 && uv.y >= 0.0 && uv.y < 1.0)
            uv.y = fract(uv.y * sprite_material.tile.y);
        uv = clamp(uv, 0.0, 1.0);
    }
    uv = sprite_material.source.xy + uv * sprite_material.source.zw;
    vec4 color = texture(sampler2D(sprite_texture, sprite_sampler), uv) * sprite_material.color;
@if(VERTEX_COLORS)
    color *= mesh.color;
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

@program sprite_material sprite_material_vs sprite_material_fs
