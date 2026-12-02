// Port of bevy_pbr/src/render/skinning.wesl (Bevy 0.20.1), storage-buffer
// path only: the joint matrices of every skinned mesh this frame in one
// storage buffer at view slot 17 (Bevy's group 2 binding 1), indexed from
// the mesh's `current_skin_index`. The uniform-buffer path
// (SKINS_USE_UNIFORM_BUFFERS, Bevy's WebGL2 fallback; Volery's GL 4.1) and
// the previous frame's matrices (motion vectors) are not ported.

import pbr::render::mesh_bindings::get_mesh;

// sokol needs a storage buffer to be a flexible array of a struct.
@if(SKINNED)
struct JointMatrix {
    mat4 m;
};

@if(SKINNED)
layout(binding = 17) readonly buffer JointMatrices {
    JointMatrix joint_matrices[];
};

@if(SKINNED)
mat4 skin_model(uvec4 indexes, vec4 weights, uint instance_index) {
    uint skin_index = get_mesh(instance_index).current_skin_index;
    return weights.x * joint_matrices[skin_index + indexes.x].m
        + weights.y * joint_matrices[skin_index + indexes.y].m
        + weights.z * joint_matrices[skin_index + indexes.z].m
        + weights.w * joint_matrices[skin_index + indexes.w].m;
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
