// Port of bevy_pbr/src/render/skinning.wesl (Bevy 0.20.1): the joint
// matrices of every skinned mesh this frame, indexed from the mesh's
// `current_skin_index`, in view slot 17 (Bevy's group 2 binding 1): a
// storage buffer, or on GL 4.1 (SKINS_USE_UNIFORM_BUFFERS) a data texture
// of the same matrices (pbr::render::deform_textures). The previous
// frame's matrices (motion vectors) are in pbr::render::auxiliary_deform.

import pbr::render::mesh_bindings::get_mesh;
import pbr::render::deform_textures;

// sokol needs a storage buffer to be a flexible array of a struct.
@if(SKINNED)
struct JointMatrix {
    mat4 m;
};

@if(SKINNED && !SKINS_USE_UNIFORM_BUFFERS)
layout(binding = 17) readonly buffer JointMatrices {
    JointMatrix joint_matrices[];
};

// joint_matrix is the frame's joint matrix `index`.
@if(SKINNED)
mat4 joint_matrix(uint index) {
@if(SKINS_USE_UNIFORM_BUFFERS)
    return deform_textures::texture_joint_matrix(index);
@else
    return joint_matrices[index].m;
}

@if(SKINNED)
mat4 skin_model(uvec4 indexes, vec4 weights, uint instance_index) {
    uint skin_index = get_mesh(instance_index).current_skin_index;
    return weights.x * joint_matrix(skin_index + indexes.x)
        + weights.y * joint_matrix(skin_index + indexes.y)
        + weights.z * joint_matrix(skin_index + indexes.z)
        + weights.w * joint_matrix(skin_index + indexes.w);
}

@if(SKINNED)
mat3 inverse_transpose_3x3m(mat3 m) {
    vec3 x = cross(m[1], m[2]);
    vec3 y = cross(m[2], m[0]);
    vec3 z = cross(m[0], m[1]);
    float det = dot(m[2], z);
    return mat3(x / det, y / det, z / det);
}

@if(SKINNED)
vec3 skin_normals(mat4 world_from_local, vec3 normal) {
    return normalize(
        inverse_transpose_3x3m(
            mat3(
                world_from_local[0].xyz,
                world_from_local[1].xyz,
                world_from_local[2].xyz)) * normal);
}
