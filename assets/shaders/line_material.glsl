// Volery port of Bevy's assets/shaders/line_material.wesl, used by
// examples/3d/lines.v: a flat colour from the material's uniform. A sokol
// program holds both stages, so the vertex stage is the default mesh
// vertex function. `Uniform(0)` sits in uniform block 3 (shader/slots.v).

@vs vs
import pbr::render::mesh_vertex::mesh_vertex;

void main() {
    mesh_vertex();
}
@end

@fs fs
import pbr::render::forward_io::VertexOutput;

layout(binding = 3) uniform LineMaterial {
    vec4 color;
} material;

layout(location = 0) out vec4 frag_color;

void main() {
    frag_color = material.color;
}
@end

@program line_material vs fs
