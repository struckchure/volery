// Volery port of Bevy's assets/shaders/shader_defs.wesl, used by
// examples/shader/shader_defs.v: the material's `is_red` key adds the
// `IS_RED` def, so the material has two variants.

@vs vs
import pbr::render::mesh_vertex::mesh_vertex;

void main() {
    mesh_vertex();
}
@end

@fs fs
import pbr::render::forward_io::VertexOutput;

layout(binding = 3) uniform CustomMaterial {
    vec4 color;
} material;

layout(location = 0) out vec4 frag_color;

void main() {
@if(IS_RED)
    frag_color = vec4(1.0, 0.0, 0.0, 1.0);
@else
    frag_color = material.color;
}
@end

@program shader_defs vs fs
