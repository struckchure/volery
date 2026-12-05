// Volery: the joint, morph-weight and morph-target data on GL 4.1, which
// has no storage buffers (Bevy sets SKINS_USE_UNIFORM_BUFFERS for such
// devices; Volery sets it for glsl410). The same bytes as the storage
// buffers go into Rgba32Float data textures (`render.StorageData`,
// `render.GpuMorphTargets`) in the same view slots, 17-19, read with
// texelFetch in the vertex stage. Bevy's WebGL2 path keeps joints in a
// uniform buffer and morph targets in a 3D texture; sokol's GL uniform
// blocks are plain uniforms and the 64-mesh batch already fills most of
// GL 4.1's vertex uniform space, so joints and weights are textures too.
//
// Sampler slot 3 is the mesh group's vertex-stage sampler: sokol gives
// every sampler one stage, and the forward shader's other eleven are taken
// by the fragment stage (spec §3.3; the lightmap, which slot 3 used to
// serve, reads through the group-0 nearest sampler).

@sampler_type deform_sampler nonfiltering
@image_sample_type joint_matrix_texture unfilterable_float
@image_sample_type morph_weight_texture unfilterable_float
@image_sample_type morph_target_texture unfilterable_float

@if(SKINS_USE_UNIFORM_BUFFERS && (SKINNED || MORPH_TARGETS))
layout(binding = 3) uniform sampler deform_sampler;

@if(SKINS_USE_UNIFORM_BUFFERS && SKINNED)
layout(binding = 17) uniform texture2D joint_matrix_texture;

@if(SKINS_USE_UNIFORM_BUFFERS && MORPH_TARGETS)
layout(binding = 18) uniform texture2D morph_weight_texture;

@if(SKINS_USE_UNIFORM_BUFFERS && MORPH_TARGETS)
layout(binding = 19) uniform texture2D morph_target_texture;

// deform_texel_at is the texel holding element `index` of a data texture
// `width` texels wide, filled row by row.
@if(SKINS_USE_UNIFORM_BUFFERS && (SKINNED || MORPH_TARGETS))
ivec2 deform_texel_at(uint index, int width) {
    return ivec2(int(index % uint(width)), int(index / uint(width)));
}

// texture_joint_matrix is the frame's joint matrix `index` (four texels).
@if(SKINS_USE_UNIFORM_BUFFERS && SKINNED)
mat4 texture_joint_matrix(uint index) {
    int width = textureSize(sampler2D(joint_matrix_texture, deform_sampler), 0).x;
    uint t = index * 4u;
    return mat4(
        texelFetch(sampler2D(joint_matrix_texture, deform_sampler), deform_texel_at(t, width), 0),
        texelFetch(sampler2D(joint_matrix_texture, deform_sampler), deform_texel_at(t + 1u, width), 0),
        texelFetch(sampler2D(joint_matrix_texture, deform_sampler), deform_texel_at(t + 2u, width), 0),
        texelFetch(sampler2D(joint_matrix_texture, deform_sampler), deform_texel_at(t + 3u, width), 0));
}

// texture_morph_weight_word is 32-bit word `index` of the frame's morph weights
// (descriptor headers and weights, four words a texel).
@if(SKINS_USE_UNIFORM_BUFFERS && MORPH_TARGETS)
float texture_morph_weight_word(uint index) {
    int width = textureSize(sampler2D(morph_weight_texture, deform_sampler), 0).x;
    vec4 t = texelFetch(sampler2D(morph_weight_texture, deform_sampler), deform_texel_at(index / 4u, width), 0);
    return t[int(index % 4u)];
}

// texture_morph_target_texel is texel `index` of the mesh's displacements (three
// a displacement: position, normal, tangent, each with a pad).
@if(SKINS_USE_UNIFORM_BUFFERS && MORPH_TARGETS)
vec4 texture_morph_target_texel(uint index) {
    int width = textureSize(sampler2D(morph_target_texture, deform_sampler), 0).x;
    return texelFetch(sampler2D(morph_target_texture, deform_sampler), deform_texel_at(index, width), 0);
}
