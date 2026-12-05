// The default mesh vertex stage of bevy_pbr/src/render/mesh.wesl (Bevy
// 0.20.1) as a function, so material programs reuse it: Bevy pairs a
// material's fragment shader with mesh.wesl's `vertex` entry point, while
// a sokol program holds both stages, so a Volery material shader's `@vs`
// section is `void main() { mesh_vertex(); }`.

import pbr::render::{
    mesh_functions,
    skinning,
    morph::{layer_count, weight_at, morph_position, morph_normal, morph_tangent},
    mesh_bindings::{mesh_instance_index, get_mesh},
    forward_io::{UncompressedVertex, decompress_vertex},
    view_transformations::position_world_to_clip,
};

// Bevy's `morph_vertex`: adds each non-zero weighted displacement.
// Without weights this frame (descriptor index u32::MAX) it does nothing.
@if(VOLERY_VERTEX && MORPH_TARGETS)
UncompressedVertex morph_vertex(UncompressedVertex vertex_in, uint instance_index) {
    UncompressedVertex vertex = vertex_in;
    uint first_vertex = get_mesh(instance_index).first_vertex_index;
    uint vertex_index = vertex.index - first_vertex;
    uint morph_descriptor_index = get_mesh(instance_index).morph_descriptor_index;
    if (morph_descriptor_index == 0xffffffffu) {
        return vertex;
    }
    uint weight_count = layer_count(morph_descriptor_index);
    for (uint i = 0u; i < weight_count; i++) {
        float weight = weight_at(i, morph_descriptor_index);
        if (weight == 0.0) {
            continue;
        }
        vertex.position += weight * morph_position(vertex_index, i, morph_descriptor_index);
@if(VERTEX_NORMALS)
        vertex.normal += weight * morph_normal(vertex_index, i, morph_descriptor_index);
@if(VERTEX_TANGENTS)
        vertex.tangent += vec4(weight * morph_tangent(vertex_index, i, morph_descriptor_index), 0.0);
    }
    return vertex;
}

@if(VOLERY_VERTEX)
void mesh_vertex() {
    uint instance_index = mesh_instance_index();
@if(MORPH_TARGETS)
    UncompressedVertex vertex = morph_vertex(decompress_vertex(instance_index), instance_index);
@else
    UncompressedVertex vertex = decompress_vertex(instance_index);
    mat4 world_from_local = mesh_functions::get_world_from_local(instance_index);
@if(SKINNED) {
    // A mesh with joints but no skin this frame (skin index u32::MAX)
    // keeps its own transform.
    if (get_mesh(instance_index).current_skin_index != 0xffffffffu) {
        world_from_local = skinning::skin_model(vertex.joint_indices, vertex.joint_weights, instance_index);
    }
}

@if(VERTEX_NORMALS && SKINNED)
    vertex_output.world_normal = skinning::skin_normals(world_from_local, vertex.normal);
@if(VERTEX_NORMALS && !SKINNED)
    vertex_output.world_normal = mesh_functions::mesh_normal_local_to_world(vertex.normal, instance_index);

@if(VERTEX_POSITIONS) {
    vertex_output.world_position = mesh_functions::mesh_position_local_to_world(world_from_local, vec4(vertex.position, 1.0));
    gl_Position = position_world_to_clip(vertex_output.world_position.xyz);
}

@if(VERTEX_UVS_A)
    vertex_output.uv = vertex.uv;
@if(VERTEX_UVS_B)
    vertex_output.uv_b = vertex.uv_b;

@if(VERTEX_TANGENTS)
    vertex_output.world_tangent = mesh_functions::mesh_tangent_local_to_world(
        world_from_local,
        vertex.tangent,
        instance_index);

@if(VERTEX_COLORS)
    vertex_output.color = vertex.color;

@if(VERTEX_OUTPUT_INSTANCE_INDEX)
    vertex_output.instance_index = instance_index;

    // The mesh's own origin, not the skinned transform's (Bevy's
    // `mesh_world_from_local[3]`).
@if(VISIBILITY_RANGE_DITHER)
    vertex_output.visibility_range_dither = mesh_functions::get_visibility_range_dither_level(
        instance_index, mesh_functions::get_world_from_local(instance_index)[3]);
}
