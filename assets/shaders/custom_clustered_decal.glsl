// Volery port of Bevy's assets/shaders/custom_clustered_decal.wesl, used by
// examples/3d/clustered_decals.v: StandardMaterial with its clustered
// decals, then each decal at the fragment again, tinted by its tag (1 red,
// 2 blue) through the decal iterator.

@vs vs
import pbr::render::standard_vertex::standard_material_vertex;

void main() {
    standard_material_vertex();
}
@end

@fs fs
import pbr::render::pbr_types::PbrInput;
import pbr::render::forward_io::VertexOutput;
import pbr::render::pbr_fragment::pbr_input_from_standard_material;
import pbr::render::pbr_functions::{alpha_discard, apply_pbr_lighting, main_pass_post_lighting_processing};
import pbr::decal::clustered::{ClusteredDecalIterator, apply_decals, clustered_decal_iterator_new, clustered_decal_iterator_next, clustered_decal_sample};

layout(location = 0) out vec4 frag_color;

void main() {
    // Generate a `PbrInput` struct from the `StandardMaterial` bindings.
    PbrInput pbr_input = pbr_input_from_standard_material(gl_FrontFacing);

    // Alpha discard.
    pbr_input.material.base_color = alpha_discard(pbr_input.material, pbr_input.material.base_color);

    // Apply the normal decals.
    apply_decals(pbr_input);

    // Here we tint the color based on the tag of the decal.
    // We could optionally do other things, such as adjust the normal based on a normal map.
    ClusteredDecalIterator decal_iterator = clustered_decal_iterator_new(mesh.world_position.xyz);
    while (clustered_decal_iterator_next(decal_iterator)) {
        vec4 decal_base_color = clustered_decal_sample(decal_iterator.base_color_texture_index,
            decal_iterator.base_color_srgb, decal_iterator.uv);

        if (decal_iterator.tag == 1u) {
            // Tint with red.
            decal_base_color = vec4(
                mix(pbr_input.material.base_color.rgb, vec3(1.0, 0.0, 0.0), 0.5),
                decal_base_color.a);
        } else if (decal_iterator.tag == 2u) {
            // Tint with blue.
            decal_base_color = vec4(
                mix(pbr_input.material.base_color.rgb, vec3(0.0, 0.0, 1.0), 0.5),
                decal_base_color.a);
        }

        pbr_input.material.base_color = vec4(
            mix(pbr_input.material.base_color.rgb, decal_base_color.rgb, decal_base_color.a),
            pbr_input.material.base_color.a + decal_base_color.a);
    }

    // Apply lighting.
    vec4 color = apply_pbr_lighting(pbr_input);

    // Apply in-shader post processing (fog, alpha-premultiply, and also
    // tonemapping, debanding if the camera is non-HDR). Note this does not
    // include fullscreen postprocessing effects like bloom.
    frag_color = main_pass_post_lighting_processing(pbr_input, color);
}
@end
@program custom_clustered_decal vs fs
