// ColorMaterial's bindings and fragment steps as callable functions, so a
// 2D material extension (`ExtendedMaterial2d`) can reuse them:
//
//     vec4 color = color_material_color();      // tint * vertex colour * texture
//     color = color_material_alpha(color);      // mask discard, opaque alpha
//     frag_color = color_material_output(color); // in-shader tonemap and dither
//
// Bevy's color_material.wesl has these steps inline in one fragment function.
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

// color_material_color is the tint times the vertex colour and the texture.
vec4 color_material_color() {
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
    return color;
}

// color_material_alpha applies the alpha mode: mask discards below the
// cutoff, opaque and mask write alpha 1.
vec4 color_material_alpha(vec4 input_color) {
    vec4 color = input_color;
    if (color_material.alpha.y == 1.0 && color.a < color_material.alpha.x) discard;
    if (color_material.alpha.y < 2.0) color.a = 1.0;
    return color;
}

// color_material_output tonemaps and dithers in the shader for LDR views.
vec4 color_material_output(vec4 input_color) {
    vec4 color = input_color;
@if(TONEMAP_IN_SHADER)
    color.rgb = tone_mapping(color, view_color_grading()).rgb;
@if(TONEMAP_IN_SHADER && DEBAND_DITHER) {
    color.rgb = powsafe(color.rgb, 1.0 / 2.2);
    color.rgb += screen_space_dither(gl_FragCoord.xy);
    color.rgb = powsafe(color.rgb, 2.2);
}
    return color;
}
