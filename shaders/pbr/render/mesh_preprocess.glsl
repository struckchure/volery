// Port of bevy_pbr/src/render/mesh_preprocess.wesl (Bevy 0.20.1), direct
// mode only (Bevy's `PreprocessingOnly`): expands each `MeshInput` to the
// full `Mesh` of every instance slot the CPU batches point at, computing
// the inverse transpose on the GPU. No frustum or occlusion culling and no
// indirect parameters (D14: sokol has no indirect draws, the CPU culls).
//
// Volery:
// - The work-item count is in uniform block 0: sokol gives Metal shaders no
//   buffer sizes, so `arrayLength` is not available.
// - No previous input: the CPU path writes each instance's current
//   transform as its previous one too (the prepass carries the motion
//   vectors), and so does this shader.
// - The visibility range halves (T11ah) take the input's first two padding
//   words, as they take the mesh uniform's.
// Bindings: the count in uniform block 0; the current input, work items and
// output in views 3, 5 and 6 (Bevy's bindings 3, 5 and 6).
@cs mesh_preprocess_cs
import pbr::render::mesh_types::Mesh;
import render::maths::inverse_affine3;

layout(local_size_x = 64, local_size_y = 1, local_size_z = 1) in;

// Per-frame data that the CPU supplies to the GPU (Bevy's `MeshInput`,
// 112 bytes as `pbr.MeshInputUniform`).
struct MeshInput {
    // The model transform.
    mat3x4 world_from_local;
    // The lightmap UV rect, packed into 64 bits.
    uvec2 lightmap_uv_rect;
    // Various flags.
    uint flags;
    // Unused here (no previous input buffer); `u32::MAX`.
    uint previous_input_index;
    uint first_vertex_index;
    uint first_index_index;
    uint index_count;
    uint current_skin_index;
    // Low 16 bits: index of the material inside the bind group data.
    // High 16 bits: index of the lightmap in the binding array.
    uint material_and_lightmap_bind_group_slot;
    uint timestamp;
    // User supplied index to identify the mesh instance
    uint tag;
    // The index of the morph descriptor for this mesh instance, or
    // `u32::MAX` without morph targets.
    uint morph_descriptor_index;
    uint metadata_index;
    uint visibility_range_a;
    uint visibility_range_b;
    uint pad;
};

// One invocation of this compute shader: i.e. one mesh instance in a view
// (Bevy's `PreprocessWorkItem`, direct mode).
struct PreprocessWorkItem {
    // The index of the `MeshInput` in the `current_input` buffer that we
    // read from.
    uint input_index;
    // The index of the `Mesh` in `mesh_output` that we write to.
    uint output_index;
};

layout(binding = 0) uniform MeshPreprocessParams {
    ivec4 work_item_count;
} params;

// The current frame's `MeshInput`.
layout(binding = 3) readonly buffer CurrentInput {
    MeshInput current_input[];
};
// Indices into the `MeshInput` buffer. There may be many indices that map
// to the same `MeshInput`.
layout(binding = 5) readonly buffer WorkItems {
    PreprocessWorkItem work_items[];
};
// The output array of `Mesh`es.
layout(binding = 6) buffer MeshOutput {
    Mesh mesh_output[];
};

void main() {
    // Figure out our instance index. If this thread doesn't correspond to
    // any index, bail.
    uint instance_index = gl_GlobalInvocationID.x;
    if (instance_index >= uint(params.work_item_count.x)) {
        return;
    }

    // Unpack the work item.
    uint input_index = work_items[instance_index].input_index;
    uint mesh_output_index = work_items[instance_index].output_index;

    // Unpack the input matrix.
    mat3x4 world_from_local_affine_transpose = current_input[input_index].world_from_local;

    // Calculate inverse transpose.
    mat3x4 local_from_world_transpose = transpose(inverse_affine3(transpose(
        world_from_local_affine_transpose)));

    // Pack inverse transpose.
    mat2x4 local_from_world_transpose_a = mat2x4(
        vec4(local_from_world_transpose[0].xyz, local_from_world_transpose[1].x),
        vec4(local_from_world_transpose[1].yz, local_from_world_transpose[2].xy));
    float local_from_world_transpose_b = local_from_world_transpose[2].z;

    // Write the output.
    mesh_output[mesh_output_index].world_from_local = world_from_local_affine_transpose;
    mesh_output[mesh_output_index].previous_world_from_local = world_from_local_affine_transpose;
    mesh_output[mesh_output_index].local_from_world_transpose_a = local_from_world_transpose_a;
    mesh_output[mesh_output_index].local_from_world_transpose_b = local_from_world_transpose_b;
    mesh_output[mesh_output_index].flags = current_input[input_index].flags;
    mesh_output[mesh_output_index].lightmap_uv_rect = current_input[input_index].lightmap_uv_rect;
    mesh_output[mesh_output_index].first_vertex_index = current_input[input_index].first_vertex_index;
    mesh_output[mesh_output_index].current_skin_index = current_input[input_index].current_skin_index;
    mesh_output[mesh_output_index].material_and_lightmap_bind_group_slot =
        current_input[input_index].material_and_lightmap_bind_group_slot;
    mesh_output[mesh_output_index].tag = current_input[input_index].tag;
    mesh_output[mesh_output_index].morph_descriptor_index = current_input[input_index].morph_descriptor_index;
    mesh_output[mesh_output_index].metadata_index = current_input[input_index].metadata_index;
    mesh_output[mesh_output_index].visibility_range = uvec2(
        current_input[input_index].visibility_range_a,
        current_input[input_index].visibility_range_b);
}
@end

@program mesh_preprocess mesh_preprocess_cs
