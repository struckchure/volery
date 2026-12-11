// Volery port of Bevy's assets/shaders/screen_space_texture_material.wesl,
// used by examples/3d/mirror.v: a StandardMaterial extension that samples
// its emissive texture at each fragment's screen position rather than at
// the UVs. The extension's unused uniform is uniform block 5 (Bevy's
// binding 100, `material.Uniform: 100`).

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

// This is unused, but it's here to satisfy the extended material's
// requirements (see `ScreenSpaceTextureExtension` in examples/3d/mirror.v).
layout(binding = 5) uniform ScreenSpaceTextureMaterial {
    float dummy;
} screen_space_texture_material;

layout(location = 0) out vec4 frag_color;

void main() {
    PbrInput pbr_input = pbr_input_from_standard_material(gl_FrontFacing);

    // Use zero alpha to avoid multiplying the emissive by the view exposure.
    pbr_input.material.emissive = vec4(
        texelFetch(sampler2D(emissive_tex, emissive_smp), ivec2(floor(gl_FragCoord.xy)), 0).rgb,
        0.0
    );

    vec4 color = apply_pbr_lighting(pbr_input);
    frag_color = main_pass_post_lighting_processing(pbr_input, color);
}
@end

@program screen_space_texture_material vs fs
