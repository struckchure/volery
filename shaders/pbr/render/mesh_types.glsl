// Port of bevy_pbr/src/render/mesh_types.wesl (Bevy 0.20.1): the mesh
// uniform and its flags. Skinning and morph targets come with Phase 10.
//
// `Mesh` is Bevy's `MeshUniform`: 176 bytes, the same layout in a std430
// storage buffer and in the uniform-batch words (11 ivec4 per mesh, see
// mesh_bindings).
struct Mesh {
    // Affine 4x3 matrices transposed to 3x4; unpack with
    // render::maths::affine3_to_square.
    mat3x4 world_from_local;
    mat3x4 previous_world_from_local;
    // 3x3 matrix packed in mat2x4 and f32 as [0].xyz, [1].x / [1].yz,
    // [2].xy / [2].z; unpack with mat2x4_f32_to_mat3x3_unpack.
    mat2x4 local_from_world_transpose_a;
    float local_from_world_transpose_b;
    // Bit field of the MESH_FLAGS_* options.
    uint flags;
    uvec2 lightmap_uv_rect;
    // The index of the mesh's first vertex in the vertex buffer.
    uint first_vertex_index;
    uint current_skin_index;
    // Low 16 bits: index of the material inside the bind group data.
    // High 16 bits: index of the lightmap in the binding array.
    uint material_and_lightmap_bind_group_slot;
    // User supplied index to identify the mesh instance.
    uint tag;
    uint morph_descriptor_index;
    uint metadata_index;
    // The `VisibilityRange` margins as halves: (start.start, start.end),
    // (end.start, end.end). Bevy indexes a table of ranges with the low 16
    // bits of `flags`; the forward shader has no slot left for the table, so
    // the range fills the struct's padding (pkg/pbr/mesh_uniform.v).
    uvec2 visibility_range;
};

// [2^0, 2^16)
const uint MESH_FLAGS_VISIBILITY_RANGE_INDEX_BITS = (1u << 16u) - 1u;
const uint MESH_FLAGS_AABB_BASED_VISIBILITY_RANGE_BIT = 1u << 27u;
const uint MESH_FLAGS_NO_FRUSTUM_CULLING_BIT = 1u << 28u;
const uint MESH_FLAGS_SHADOW_RECEIVER_BIT = 1u << 29u;
const uint MESH_FLAGS_TRANSMITTED_SHADOW_RECEIVER_BIT = 1u << 30u;
// if the flag is set, the sign is positive, else it is negative
const uint MESH_FLAGS_SIGN_DETERMINANT_MODEL_3X3_BIT = 1u << 31u;
