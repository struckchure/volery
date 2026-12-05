// Skinning and morph targets for the auxiliary passes (shadow maps and the
// depth / normal prepass), Bevy's skinned and morphed shadow and prepass
// vertex shaders: the same joint buffer (view 17) and morph weights and
// targets (views 18, 19) as the forward pass, indexed by per-draw offsets
// instead of the mesh uniform, as these passes draw one entity at a time.
// On GL 4.1 (SKINS_USE_UNIFORM_BUFFERS) the joints and weights are data
// textures (pbr::render::deform_textures), last frame's too (views 16, 15).

@if(MORPH_TARGETS)
import pbr::render::morph::{MorphWeight, layer_count, weight_at, morph_position, morph_normal};
@if(SKINNED || MORPH_TARGETS)
import pbr::render::deform_textures;

@if(SKINNED)
struct AuxiliaryJointMatrix {
    mat4 m;
};

@if(SKINNED && !SKINS_USE_UNIFORM_BUFFERS)
layout(binding = 17) readonly buffer AuxiliaryJointMatrices {
    AuxiliaryJointMatrix auxiliary_joint_matrices[];
};

@if(SKINNED)
mat4 auxiliary_joint_matrix(uint index) {
@if(SKINS_USE_UNIFORM_BUFFERS)
    return deform_textures::texture_joint_matrix(index);
@else
    return auxiliary_joint_matrices[index].m;
}

// auxiliary_skin is Bevy's `skin_model` with the skin's offset given.
@if(SKINNED)
mat4 auxiliary_skin(uvec4 indexes, vec4 weights, uint offset) {
    return weights.x * auxiliary_joint_matrix(offset + indexes.x)
        + weights.y * auxiliary_joint_matrix(offset + indexes.y)
        + weights.z * auxiliary_joint_matrix(offset + indexes.z)
        + weights.w * auxiliary_joint_matrix(offset + indexes.w);
}

// auxiliary_skin_normal is Bevy's `skin_normals`.
@if(SKINNED)
vec3 auxiliary_skin_normal(mat4 world_from_local, vec3 normal) {
    mat3 m = mat3(world_from_local[0].xyz, world_from_local[1].xyz, world_from_local[2].xyz);
    vec3 x = cross(m[1], m[2]);
    vec3 y = cross(m[2], m[0]);
    vec3 z = cross(m[0], m[1]);
    float det = dot(m[2], z);
    return normalize(mat3(x / det, y / det, z / det) * normal);
}

// auxiliary_morph_position adds the weighted position displacements (Bevy's
// `morph_vertex`); no weights this frame (u32::MAX) leaves it unchanged.
@if(MORPH_TARGETS)
vec3 auxiliary_morph_position(vec3 position, uint vertex_index, uint descriptor) {
    if (descriptor == 0xffffffffu) {
        return position;
    }
    vec3 p = position;
    uint count = layer_count(descriptor);
    for (uint i = 0u; i < count; i++) {
        float weight = weight_at(i, descriptor);
        if (weight != 0.0) {
            p += weight * morph_position(vertex_index, i, descriptor);
        }
    }
    return p;
}

@if(MORPH_TARGETS)
vec3 auxiliary_morph_normal(vec3 normal, uint vertex_index, uint descriptor) {
    if (descriptor == 0xffffffffu) {
        return normal;
    }
    vec3 n = normal;
    uint count = layer_count(descriptor);
    for (uint i = 0u; i < count; i++) {
        float weight = weight_at(i, descriptor);
        if (weight != 0.0) {
            n += weight * morph_normal(vertex_index, i, descriptor);
        }
    }
    return n;
}

// Last frame's joints (view 16) and morph weights (view 15), for motion
// vectors (Bevy's previous skin and morph buffers), at the same offsets as
// this frame's.
@if(SKINNED && MOTION_VECTOR_PREPASS && !SKINS_USE_UNIFORM_BUFFERS)
layout(binding = 16) readonly buffer AuxiliaryPreviousJointMatrices {
    AuxiliaryJointMatrix auxiliary_previous_joint_matrices[];
};

@image_sample_type auxiliary_previous_joint_texture unfilterable_float
@image_sample_type auxiliary_previous_weight_texture unfilterable_float

@if(SKINNED && MOTION_VECTOR_PREPASS && SKINS_USE_UNIFORM_BUFFERS)
layout(binding = 16) uniform texture2D auxiliary_previous_joint_texture;

@if(SKINNED && MOTION_VECTOR_PREPASS)
mat4 auxiliary_previous_joint_matrix(uint index) {
@if(SKINS_USE_UNIFORM_BUFFERS) {
    int width = textureSize(sampler2D(auxiliary_previous_joint_texture, deform_sampler), 0).x;
    uint t = index * 4u;
    return mat4(
        texelFetch(sampler2D(auxiliary_previous_joint_texture, deform_sampler), deform_texel_at(t, width), 0),
        texelFetch(sampler2D(auxiliary_previous_joint_texture, deform_sampler), deform_texel_at(t + 1u, width), 0),
        texelFetch(sampler2D(auxiliary_previous_joint_texture, deform_sampler), deform_texel_at(t + 2u, width), 0),
        texelFetch(sampler2D(auxiliary_previous_joint_texture, deform_sampler), deform_texel_at(t + 3u, width), 0));
}
@else
    return auxiliary_previous_joint_matrices[index].m;
}

@if(SKINNED && MOTION_VECTOR_PREPASS)
mat4 auxiliary_previous_skin(uvec4 indexes, vec4 weights, uint offset) {
    return weights.x * auxiliary_previous_joint_matrix(offset + indexes.x)
        + weights.y * auxiliary_previous_joint_matrix(offset + indexes.y)
        + weights.z * auxiliary_previous_joint_matrix(offset + indexes.z)
        + weights.w * auxiliary_previous_joint_matrix(offset + indexes.w);
}

@if(MORPH_TARGETS && MOTION_VECTOR_PREPASS && !SKINS_USE_UNIFORM_BUFFERS)
layout(binding = 15) readonly buffer AuxiliaryPreviousMorphWeights {
    MorphWeight auxiliary_previous_morph_weights[];
};

@if(MORPH_TARGETS && MOTION_VECTOR_PREPASS && SKINS_USE_UNIFORM_BUFFERS)
layout(binding = 15) uniform texture2D auxiliary_previous_weight_texture;

@if(MORPH_TARGETS && MOTION_VECTOR_PREPASS)
float auxiliary_previous_weight_word(uint index) {
@if(SKINS_USE_UNIFORM_BUFFERS) {
    int width = textureSize(sampler2D(auxiliary_previous_weight_texture, deform_sampler), 0).x;
    vec4 t = texelFetch(sampler2D(auxiliary_previous_weight_texture, deform_sampler), deform_texel_at(index / 4u, width), 0);
    return t[int(index % 4u)];
}
@else
    return auxiliary_previous_morph_weights[index].value;
}

@if(MORPH_TARGETS && MOTION_VECTOR_PREPASS)
vec3 auxiliary_previous_morph_position(vec3 position, uint vertex_index, uint descriptor) {
    if (descriptor == 0xffffffffu) {
        return position;
    }
    vec3 p = position;
    uint count = floatBitsToUint(auxiliary_previous_weight_word(descriptor));
    for (uint i = 0u; i < count; i++) {
        float weight = auxiliary_previous_weight_word(descriptor + 4u + i);
        if (weight != 0.0) {
            p += weight * morph_position(vertex_index, i, descriptor);
        }
    }
    return p;
}
