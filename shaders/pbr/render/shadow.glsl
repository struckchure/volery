// Depth-only reverse-Z. The shader preprocessor owns GL clip-Z remapping.
// Clamp raster depth for directional casters, retaining original depth for FS.
@vs shadow_vs
import pbr::render::auxiliary_deform;
layout(binding = 0) uniform ShadowClip {
    mat4 clip_from_local;
    vec4 options; // x directional depth clamp
    mat4 clip_from_world; // skinned meshes: the joints carry world_from_local
    vec4 deform; // x skin offset, y morph descriptor (uint bits; u32::MAX none)
} shadow;
in vec3 position;
@if(VERTEX_UVS_A)
in vec2 texcoord0;
@if(VERTEX_UVS_B)
in vec2 texcoord1;
@if(VERTEX_COLORS)
in vec4 color0;
@if(SKINNED)
in uvec4 joint_indices;
@if(SKINNED)
in vec4 joint_weights;
out vec2 original_depth;
out vec2 uv0;
out vec2 uv1;
out float vertex_alpha;
void main() {
    vec3 local = position;
@if(MORPH_TARGETS)
    local = auxiliary_morph_position(local, uint(gl_VertexIndex), floatBitsToUint(shadow.deform.y));
    vec4 p = shadow.clip_from_local * vec4(local, 1.0);
@if(SKINNED) {
    uint skin = floatBitsToUint(shadow.deform.x);
    if (skin != 0xffffffffu) p = shadow.clip_from_world * (auxiliary_skin(joint_indices, joint_weights, skin) * vec4(local, 1.0));
}
    original_depth = p.zw;
    if (shadow.options.x > 0.5) p.z = clamp(p.z, 0.0, p.w);
    gl_Position = p;
    uv0 = vec2(0.0);
    uv1 = vec2(0.0);
    vertex_alpha = 1.0;
@if(VERTEX_UVS_A)
    uv0 = texcoord0;
@if(VERTEX_UVS_B)
    uv1 = texcoord1;
@if(VERTEX_COLORS)
    vertex_alpha = color0.a;
}
@end

@fs shadow_fs
layout(binding = 3) uniform ShadowAlpha {
    vec4 options; // cutoff, base alpha, mask enabled, UV channel
    vec4 row0;
    vec4 row1;
} alpha;
layout(binding = 20) uniform texture2D shadow_alpha_texture;
layout(binding = 6) uniform sampler shadow_alpha_sampler;
in vec2 original_depth;
in vec2 uv0;
in vec2 uv1;
in float vertex_alpha;
void main() {
    vec3 uv = vec3(alpha.options.w > 0.5 ? uv1 : uv0, 1.0);
    vec2 mapped = vec2(dot(alpha.row0.xyz, uv), dot(alpha.row1.xyz, uv));
    if (alpha.options.z > 0.5 &&
        texture(sampler2D(shadow_alpha_texture, shadow_alpha_sampler), mapped).a *
        alpha.options.y * vertex_alpha < alpha.options.x) discard;
    gl_FragDepth = clamp(original_depth.x / original_depth.y, 0.0, 1.0);
}
@end
@program shadow shadow_vs shadow_fs
