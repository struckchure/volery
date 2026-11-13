// Volery port of Bevy's assets/shaders/specialized_mesh_pipeline.wesl,
// used by examples/shader_advanced/specialized_mesh_pipeline.v. Very
// simple shader used to demonstrate how to get the world position and pass
// data between the vertex and fragment shader. Also shows the custom
// vertex layout.
//
// Not in Bevy: compressed positions (VERTEX_POSITIONS_COMPRESSED) are not
// ported; Volery meshes are not compressed yet.

@vs vs
// First we import everything we need from the pbr shaders.
import pbr::render::{
    mesh_functions,
    mesh_bindings::mesh_instance_index,
    view_transformations::position_world_to_clip,
};

// Like we defined for the vertex layout: position is at location 0 and
// colour at location 1.
layout(location = 0) in vec3 vertex_position;
@if(VERTEX_COLORS)
layout(location = 1) in vec4 vertex_color;

// This is the output of the vertex shader and we also use it as the input
// for the fragment shader.
layout(location = 0) out vec4 world_position;
@if(VERTEX_COLORS)
layout(location = 1) out vec3 color;

void main() {
    // The instance index is very important, especially with batching: it
    // selects the mesh's uniform (Bevy's `@builtin(instance_index)`).
    uint instance_index = mesh_instance_index();
    // This is how the mesh pipeline computes the world position.
    mat4 world_from_local = mesh_functions::get_world_from_local(instance_index);
    world_position = mesh_functions::mesh_position_local_to_world(world_from_local, vec4(vertex_position, 1.0));
    gl_Position = position_world_to_clip(world_position.xyz);

@if(VERTEX_COLORS)
    color = vertex_color.rgb;
}
@end

@fs fs
layout(location = 0) in vec4 world_position;
@if(VERTEX_COLORS)
layout(location = 1) in vec3 color;

layout(location = 0) out vec4 frag_color;

void main() {
    // We just use the raw vertex color if the mesh provides one, otherwise
    // we fall back to a hardcoded color (e.g. for the rectangle mesh,
    // which has no vertex color attribute).
@if(VERTEX_COLORS)
    vec3 c = color;
@else
    vec3 c = vec3(1.0, 1.0, 1.0);

    // output the color directly
    frag_color = vec4(c, 1.0);
}
@end

@program specialized_mesh_pipeline vs fs
