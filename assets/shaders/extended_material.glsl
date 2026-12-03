// Volery port of Bevy's assets/shaders/extended_material.wesl, used by
// examples/shader/extended_material.v: StandardMaterial's input, changed
// before lighting (blue takes red), quantized after lighting, then Bevy's
// post-lighting processing and a final doubling. The extension's uniform is
// uniform block 5 (Bevy's binding 100, `material.Uniform: 100`).

@vs vs
import pbr::render::standard_vertex::standard_material_vertex;

void main() {
    standard_material_vertex();
}
@end

@fs fs
import pbr::render::pbr_types::PbrInput;
import pbr::render::pbr_fragment::pbr_input_from_standard_material;
import pbr::render::pbr_functions::{alpha_discard, apply_pbr_lighting, main_pass_post_lighting_processing};

// sokol uniform blocks hold float and int members only, so Bevy's u32 is an
// int here (the same bytes for the V `u32` field).
layout(binding = 5) uniform MyExtendedMaterial {
    int quantize_steps;
} my_extended_material;

layout(location = 0) out vec4 frag_color;

void main() {
    // generate a PbrInput struct from the StandardMaterial bindings
    PbrInput pbr_input = pbr_input_from_standard_material(gl_FrontFacing);

    // we can optionally modify the input before lighting and alpha_discard is applied
    pbr_input.material.base_color.b = pbr_input.material.base_color.r;

    // alpha discard
    pbr_input.material.base_color = alpha_discard(pbr_input.material, pbr_input.material.base_color);

    // apply lighting
    vec4 color = apply_pbr_lighting(pbr_input);

    // we can optionally modify the lit color before post-processing is applied
    float steps = float(my_extended_material.quantize_steps);
    color = vec4(uvec4(color * steps)) / steps;

    // apply in-shader post processing (fog, alpha-premultiply)
    color = main_pass_post_lighting_processing(pbr_input, color);

    // we can optionally modify the final result here
    frag_color = color * 2.0;
}
@end
@program extended_material vs fs
