// Volery port of Bevy's assets/shaders/custom_material.wesl, used by
// examples/shader/shader_material.v. A sokol program holds both stages,
// so the vertex stage is the default mesh vertex function. Material
// bindings sit in Volery's material slot ranges (shader/slots.v):
// `Uniform(n)` in uniform block 3 + n, `Texture(n)` in view 20 + n,
// `Sampler(n)` in sampler 6 + n.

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
layout(binding = 21) uniform texture2D material_color_texture;
layout(binding = 8) uniform sampler material_color_sampler;

layout(location = 0) out vec4 frag_color;

void main() {
    frag_color = material.color * texture(sampler2D(material_color_texture, material_color_sampler), mesh.uv);
}
@end

@program custom_material vs fs
