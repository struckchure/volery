// Port of bevy_pbr/src/render/morph.wesl (Bevy 0.20.1), storage-buffer
// path: the mesh's displacements (`MorphAttributes`, target by target,
// vertex by vertex) at view slot 19, and this frame's weights at view
// slot 18. Bevy's `MorphDescriptor` array (binding 8) is folded into the
// weights buffer: at `morph_descriptor_index` it holds the weight count
// and vertex count (as uint bits), two unused words, then the weights.
// The texture path (SKINS_USE_UNIFORM_BUFFERS) and the previous frame's
// weights are not ported.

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

@if(MORPH_TARGETS)
layout(binding = 18) readonly buffer MorphWeightData {
    MorphWeight morph_weights[];
};

@if(MORPH_TARGETS)
layout(binding = 19) readonly buffer MorphTargets {
    MorphAttributes morph_targets[];
};

@if(MORPH_TARGETS)
uint layer_count(uint descriptor_index) {
    return floatBitsToUint(morph_weights[descriptor_index].value);
}

@if(MORPH_TARGETS)
float weight_at(uint weight_index, uint descriptor_index) {
    return morph_weights[descriptor_index + 4u + weight_index].value;
}

@if(MORPH_TARGETS)
MorphAttributes get_morph_target(uint vertex_index, uint weight_index, uint descriptor_index) {
    uint vertex_count = floatBitsToUint(morph_weights[descriptor_index + 1u].value);
    return morph_targets[weight_index * vertex_count + vertex_index];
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
