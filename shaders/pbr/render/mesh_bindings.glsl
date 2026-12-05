// Port of bevy_pbr/src/render/mesh_bindings.wesl (Bevy 0.20.1): the mesh
// group (Bevy's group 2). WGSL indexes `mesh[i]`; GLSL code calls
// `get_mesh(i)`, which reads either binding.
//
// - Storage buffers (Metal, D3D11, GL 4.3): `Mesh` array in view slot 16.
// - Uniform batch (PER_OBJECT_BUFFER_BATCH_SIZE, GL 4.1 / GLES3): the
//   meshes as raw 32-bit words, 11 ivec4 each, in uniform block slot 2
//   (an all-int block uploads bit-exact on GL; floats are read back with
//   intBitsToFloat).
//
// Uniform block slot 2 starts with `first_instance` (x): GL's
// gl_InstanceID and D3D11's SV_InstanceID do not include the draw's base
// instance, so the render world passes it here (0 where the backend adds
// it, as on Metal).

import pbr::render::mesh_types::Mesh;

@if(PER_OBJECT_BUFFER_BATCH_SIZE)
layout(binding = 2) uniform MeshBatch {
    ivec4 first_instance;
    ivec4 words[constants::PER_OBJECT_BUFFER_BATCH_SIZE * 11];
} mesh_batch;
@else
layout(binding = 2) uniform MeshBatch {
    ivec4 first_instance;
} mesh_batch;

@if(!PER_OBJECT_BUFFER_BATCH_SIZE)
layout(binding = 16) readonly buffer MeshStorage {
    Mesh mesh_storage[];
};

// The instance index Bevy's `@builtin(instance_index)` gives.
@if(VOLERY_VERTEX)
uint mesh_instance_index() {
    return uint(gl_InstanceIndex) + uint(mesh_batch.first_instance.x);
}

@if(PER_OBJECT_BUFFER_BATCH_SIZE)
mat3x4 mesh_words_mat3x4(int w) {
    return mat3x4(
        intBitsToFloat(mesh_batch.words[w]),
        intBitsToFloat(mesh_batch.words[w + 1]),
        intBitsToFloat(mesh_batch.words[w + 2]));
}

Mesh get_mesh(uint instance_index) {
@if(PER_OBJECT_BUFFER_BATCH_SIZE) {
    int w = int(instance_index) * 11;
    Mesh m;
    m.world_from_local = mesh_words_mat3x4(w);
    m.previous_world_from_local = mesh_words_mat3x4(w + 3);
    m.local_from_world_transpose_a = mat2x4(
        intBitsToFloat(mesh_batch.words[w + 6]),
        intBitsToFloat(mesh_batch.words[w + 7]));
    ivec4 w8 = mesh_batch.words[w + 8];
    ivec4 w9 = mesh_batch.words[w + 9];
    ivec4 w10 = mesh_batch.words[w + 10];
    m.local_from_world_transpose_b = intBitsToFloat(w8.x);
    m.flags = uint(w8.y);
    m.lightmap_uv_rect = uvec2(w8.zw);
    m.first_vertex_index = uint(w9.x);
    m.current_skin_index = uint(w9.y);
    m.material_and_lightmap_bind_group_slot = uint(w9.z);
    m.tag = uint(w9.w);
    m.morph_descriptor_index = uint(w10.x);
    m.metadata_index = uint(w10.y);
    m.visibility_range = uvec2(w10.zw);
    return m;
}
@else
    return mesh_storage[instance_index];
}
