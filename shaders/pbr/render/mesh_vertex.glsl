// The default mesh vertex stage of bevy_pbr/src/render/mesh.wesl (Bevy
// 0.20.1) as a function, so material programs reuse it: Bevy pairs a
// material's fragment shader with mesh.wesl's `vertex` entry point, while
// a sokol program holds both stages, so a Volery material shader's `@vs`
// section is `void main() { mesh_vertex(); }`.

import pbr::render::{
    mesh_functions,
    mesh_bindings::mesh_instance_index,
    forward_io::{UncompressedVertex, decompress_vertex},
    view_transformations::position_world_to_clip,
};

@if(VOLERY_VERTEX)
void mesh_vertex() {
    uint instance_index = mesh_instance_index();
    UncompressedVertex vertex = decompress_vertex(instance_index);
    mat4 world_from_local = mesh_functions::get_world_from_local(instance_index);

@if(VERTEX_NORMALS)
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
}
