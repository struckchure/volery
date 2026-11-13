// Volery port of Bevy's assets/shaders/instancing.wesl, used by
// examples/shader_advanced/custom_shader_instancing.v: a cube drawn once
// per instance, each instance offset, scaled and coloured by the instance
// vertex buffer (locations 3 and 4, after the mesh's position, normal and
// uv).

@vs vs
import pbr::render::mesh_functions::{get_world_from_local, mesh_position_local_to_clip};

layout(location = 0) in vec3 vertex_position;
layout(location = 1) in vec3 vertex_normal;
layout(location = 2) in vec2 vertex_uv;

layout(location = 3) in vec4 i_pos_scale;
layout(location = 4) in vec4 i_color;

layout(location = 0) out vec4 color;

void main() {
    vec3 position = vertex_position * i_pos_scale.w + i_pos_scale.xyz;
    // NOTE: Passing 0 as the instance_index to get_world_from_local() is a
    // hack for this example as the instance_index builtin would map to the
    // wrong index in the Mesh array. This index could be passed in via
    // another uniform instead but it's unnecessary for the example.
    gl_Position = mesh_position_local_to_clip(
        get_world_from_local(0u),
        vec4(position, 1.0));
    color = i_color;
}
@end

@fs fs
layout(location = 0) in vec4 color;

layout(location = 0) out vec4 frag_color;

void main() {
    frag_color = color;
}
@end

@program instancing vs fs
