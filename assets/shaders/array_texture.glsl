// Volery port of Bevy's assets/shaders/array_texture.wesl, used by
// examples/shader/array_texture.v: the mesh's `MeshTag` picks a layer of
// the material's 2D array texture, which is lit as a StandardMaterial's
// base colour. `Texture(0)` is view 20 and `Sampler(1)` sampler 7
// (shader/slots.v). Not as in Bevy: the vertex stage reads the tag and
// passes the layer on, because a sokol binding belongs to one stage and the
// mesh buffer is bound to the vertex stage.

@vs vs
import pbr::render::mesh_vertex::mesh_vertex;
import pbr::render::mesh_functions::get_tag;
import pbr::render::mesh_bindings::mesh_instance_index;

// The layer, read here: sokol binds the mesh buffer to one stage.
layout(location = 15) flat out uint layer;

void main() {
    mesh_vertex();
    // Determine which layer of the array texture to sample from based on the
    // mesh tag which originates from the MeshTag component on the entity.
    layer = get_tag(mesh_instance_index());
}
@end

@fs fs
import pbr::render::forward_io::VertexOutput;
import pbr::render::pbr_types::{PbrInput, pbr_input_new};
import pbr::render::pbr_functions::{apply_pbr_lighting, main_pass_post_lighting_processing};
import render::view::View;

layout(binding = 20) uniform texture2DArray my_array_texture;
layout(binding = 7) uniform sampler my_array_texture_sampler;

layout(location = 15) flat in uint layer;

layout(location = 0) out vec4 frag_color;

void main() {
    // Prepare a 'processed' StandardMaterial by sampling all textures to
    // resolve the material members.
    PbrInput pbr_input = pbr_input_new();
    pbr_input.material.base_color = texture(
        sampler2DArray(my_array_texture, my_array_texture_sampler), vec3(mesh.uv, float(layer)));
@if(VERTEX_COLORS)
    pbr_input.material.base_color = pbr_input.material.base_color * mesh.color;

    pbr_input.frag_coord = gl_FragCoord;
    pbr_input.world_position = mesh.world_position;
    pbr_input.world_normal = normalize(mesh.world_normal);
    pbr_input.is_orthographic = abs(view.clip_from_view[3][3] - 1.0) < 0.0001;
    pbr_input.N = pbr_input.world_normal;
    pbr_input.V = pbr_input.is_orthographic
        ? normalize(view.world_from_view[2].xyz)
        : normalize(view.world_position - mesh.world_position.xyz);

    frag_color = main_pass_post_lighting_processing(pbr_input, apply_pbr_lighting(pbr_input));
}
@end

@program array_texture vs fs
