// Volery port of Bevy's assets/shaders/automatic_instancing.wesl, used by
// examples/shader/automatic_instancing.v: the vertex stage looks up the
// mesh instance's `MeshTag` and reads that texel of the material's image
// as the cube's colour. The material's `specialize` reads only the
// position; `Texture(0)` is view 20 and `Sampler(1)` sampler 7
// (shader/slots.v).

@vs vs
import pbr::render::mesh_functions::{get_tag, get_world_from_local, mesh_position_local_to_world};
import pbr::render::mesh_bindings::mesh_instance_index;
import pbr::render::view_transformations::position_world_to_clip;

layout(binding = 20) uniform texture2D material_texture;
layout(binding = 7) uniform sampler material_texture_sampler;

layout(location = 0) in vec3 position;

layout(location = 0) out vec4 world_position;
layout(location = 1) out vec4 color;

void main() {
    uint instance_index = mesh_instance_index();
    // Lookup the tag for the given mesh
    uint tag = get_tag(instance_index);
    mat4 world_from_local = get_world_from_local(instance_index);
    world_position = mesh_position_local_to_world(world_from_local, vec4(position, 1.0));
    gl_Position = position_world_to_clip(world_position.xyz);

    uvec2 tex_dim = uvec2(textureSize(sampler2D(material_texture, material_texture_sampler), 0));
    // Find the texel coordinate as derived from the tag
    uvec2 texel_coord = uvec2(tag % tex_dim.x, tag / tex_dim.x);

    color = texelFetch(sampler2D(material_texture, material_texture_sampler), ivec2(texel_coord), 0);
}
@end

@fs fs
layout(location = 0) in vec4 world_position;
layout(location = 1) in vec4 color;

layout(location = 0) out vec4 frag_color;

void main() {
    frag_color = color;
}
@end

@program automatic_instancing vs fs
