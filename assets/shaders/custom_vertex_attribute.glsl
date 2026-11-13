// Volery port of Bevy's assets/shaders/custom_vertex_attribute.wesl, used
// by examples/shader_advanced/custom_vertex_attribute.v: the vertex stage
// reads the mesh's custom `BlendColor` attribute at location 1 (the
// material's `specialize` picks the attributes), and the fragment stage
// multiplies it by the material colour (uniform block slot 3).

@vs vs
import pbr::render::mesh_functions::{get_world_from_local, mesh_position_local_to_clip};
import pbr::render::mesh_bindings::mesh_instance_index;

layout(location = 0) in vec3 position;
layout(location = 1) in vec4 blend_color;

layout(location = 0) out vec4 v_blend_color;

void main() {
    gl_Position = mesh_position_local_to_clip(
        get_world_from_local(mesh_instance_index()),
        vec4(position, 1.0));
    v_blend_color = blend_color;
}
@end

@fs fs
layout(binding = 3) uniform CustomMaterial {
    vec4 color;
} material;

layout(location = 0) in vec4 v_blend_color;

layout(location = 0) out vec4 frag_color;

void main() {
    frag_color = material.color * v_blend_color;
}
@end

@program custom_vertex_attribute vs fs
