// Port of bevy_pbr/src/render/morph.wesl (Bevy 0.20.1): the mesh's
// displacements (`MorphAttributes`, target by target, vertex by vertex) at
// view slot 19, and this frame's weights at view slot 18: storage buffers,
// or on GL 4.1 (SKINS_USE_UNIFORM_BUFFERS) data textures of the same bytes
// (pbr::render::deform_textures; Bevy's WebGL2 morph texture). Bevy's
// `MorphDescriptor` array (binding 8) is folded into the weights: at
// `morph_descriptor_index` they hold the weight count and vertex count (as
// uint bits), two unused words, then the weights. The previous frame's
// weights are in pbr::render::auxiliary_deform.

import pbr::render::deform_textures;

@if(MORPH_TARGETS)
struct MorphAttributes {
    vec3 position;
    float pad_a;
    vec3 normal;
    float pad_b;
    vec3 tangent;
    float pad_c;
};

// sokol needs a storage buffer to be a flexible array of a struct.
@if(MORPH_TARGETS)
struct MorphWeight {
    float value;
};

@if(MORPH_TARGETS && !SKINS_USE_UNIFORM_BUFFERS)
layout(binding = 18) readonly buffer MorphWeightData {
    MorphWeight morph_weights[];
};

@if(MORPH_TARGETS && !SKINS_USE_UNIFORM_BUFFERS)
layout(binding = 19) readonly buffer MorphTargets {
    MorphAttributes morph_targets[];
};

// morph_weight_word is 32-bit word `index` of the frame's weights.
@if(MORPH_TARGETS)
float morph_weight_word(uint index) {
@if(SKINS_USE_UNIFORM_BUFFERS)
    return deform_textures::texture_morph_weight_word(index);
@else
    return morph_weights[index].value;
}

@if(MORPH_TARGETS)
uint layer_count(uint descriptor_index) {
    return floatBitsToUint(morph_weight_word(descriptor_index));
}

@if(MORPH_TARGETS)
float weight_at(uint weight_index, uint descriptor_index) {
    return morph_weight_word(descriptor_index + 4u + weight_index);
}

@if(MORPH_TARGETS)
MorphAttributes get_morph_target(uint vertex_index, uint weight_index, uint descriptor_index) {
    uint vertex_count = floatBitsToUint(morph_weight_word(descriptor_index + 1u));
    uint i = weight_index * vertex_count + vertex_index;
@if(SKINS_USE_UNIFORM_BUFFERS) {
    vec4 p = deform_textures::texture_morph_target_texel(i * 3u);
    vec4 n = deform_textures::texture_morph_target_texel(i * 3u + 1u);
    vec4 t = deform_textures::texture_morph_target_texel(i * 3u + 2u);
    return MorphAttributes(p.xyz, p.w, n.xyz, n.w, t.xyz, t.w);
}
@else
    return morph_targets[i];
}

@if(MORPH_TARGETS)
vec3 morph_position(uint vertex_index, uint weight_index, uint descriptor_index) {
    return get_morph_target(vertex_index, weight_index, descriptor_index).position;
}

@if(MORPH_TARGETS)
vec3 morph_normal(uint vertex_index, uint weight_index, uint descriptor_index) {
    return get_morph_target(vertex_index, weight_index, descriptor_index).normal;
}

@if(MORPH_TARGETS)
vec3 morph_tangent(uint vertex_index, uint weight_index, uint descriptor_index) {
    return get_morph_target(vertex_index, weight_index, descriptor_index).tangent;
}
