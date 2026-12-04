// Port of bevy_pbr/src/deferred/deferred_lighting.wesl (Bevy 0.20.1): a
// fullscreen pass over the camera's main texture that lights each pixel the
// G-buffer pass wrote, with the forward pass's own functions.
//
// Volery differences, both from sokol: Bevy selects the pixels of its
// lighting pass id with a depth test against an id written as depth; here
// the pass reads the R8Uint id texture and discards other ids. And Bevy's
// main pass shares the prepass depth; Volery's main depth is its own, so the
// pass writes the prepass depth, which later forward draws then test against.
// With screen-space reflections the pass renders off screen
// (`DEFERRED_LIGHTING_OFFSCREEN`, no depth attachment) and the SSR pass
// (`pbr::ssr::ssr`) draws into the main pass in its place.
// The view's lighting variants are the forward pass's: SSAO (view 6),
// contact shadows (reading the depth at view 3), rect lights (view 8), PCSS
// and light textures (view 9).
@vs deferred_lighting_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;

void main() {
    fullscreen_vertex_shader();
}
@end

@fs deferred_lighting_fs
@image_sample_type physical_light_texture unfilterable_float
@image_sample_type deferred_prepass_texture uint
@image_sample_type deferred_lighting_pass_id_texture uint
import core_pipeline::fullscreen_vertex_shader::FullscreenVertexOutput;
import pbr::render::pbr_types::{PbrInput, STANDARD_MATERIAL_FLAGS_UNLIT_BIT};
import pbr::render::pbr_functions::{apply_pbr_lighting, main_pass_post_lighting_processing};
import pbr::deferred::functions::{pbr_input_from_deferred_gbuffer, DEFAULT_PBR_DEFERRED_LIGHTING_PASS_ID};
import pbr::prepass::utils::prepass_depth_texture;
import pbr::render::mesh_view_bindings::view_nearest_sampler;
@if(SCREEN_SPACE_AMBIENT_OCCLUSION) import pbr::ssao::utils::ssao_multibounce;
@if(SCREEN_SPACE_AMBIENT_OCCLUSION) import render::view::View;

// The G-buffer pass's depth is `prepass_depth_texture` (view 3, where
// contact shadows read it); the G-buffer and the lighting pass ids follow,
// read with the nearest sampler (slot 0).
layout(binding = 4) uniform utexture2D deferred_prepass_texture;
layout(binding = 5) uniform utexture2D deferred_lighting_pass_id_texture;

// The camera's SSAO visibility (Bevy's `screen_space_ambient_occlusion_texture`).
@if(SCREEN_SPACE_AMBIENT_OCCLUSION) {
@image_sample_type screen_space_ambient_occlusion_texture unfilterable_float
layout(binding = 6) uniform texture2D screen_space_ambient_occlusion_texture;
}

layout(location = 0) out vec4 frag_color;

void main() {
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    uint pass_id = texelFetch(usampler2D(deferred_lighting_pass_id_texture, view_nearest_sampler), pixel, 0).r;
    if (pass_id != DEFAULT_PBR_DEFERRED_LIGHTING_PASS_ID) discard;
    uvec4 deferred_data = texelFetch(usampler2D(deferred_prepass_texture, view_nearest_sampler), pixel, 0);
    float depth = texelFetch(sampler2D(prepass_depth_texture, view_nearest_sampler), pixel, 0).r;
    vec4 frag_coord = vec4(gl_FragCoord.xy, depth, 0.0);
    PbrInput pbr_input = pbr_input_from_deferred_gbuffer(frag_coord, deferred_data);
@if(SCREEN_SPACE_AMBIENT_OCCLUSION) {
    float ssao = texelFetch(sampler2D(screen_space_ambient_occlusion_texture, view_nearest_sampler), ivec2(gl_FragCoord.xy - view.viewport.xy), 0).r;
    pbr_input.diffuse_occlusion = min(pbr_input.diffuse_occlusion, ssao_multibounce(ssao, pbr_input.material.base_color.rgb));
    // Use SSAO to estimate the specular occlusion.
    // Lagarde and Rousiers 2014, "Moving Frostbite to Physically Based Rendering"
    float pr = clamp(pbr_input.material.perceptual_roughness, 0.089, 1.0);
    float roughness = pr * pr;
    float NdotV = max(dot(pbr_input.N, pbr_input.V), 0.0001);
    pbr_input.specular_occlusion = clamp(pow(NdotV + ssao, exp2(-16.0 * roughness - 1.0)) - 1.0 + ssao, 0.0, 1.0);
}
    vec4 output_color = pbr_input.material.base_color;
    if ((pbr_input.material.flags & STANDARD_MATERIAL_FLAGS_UNLIT_BIT) == 0u) {
        output_color = apply_pbr_lighting(pbr_input);
    }
    frag_color = main_pass_post_lighting_processing(pbr_input, output_color);
    @if(!DEFERRED_LIGHTING_OFFSCREEN)
    gl_FragDepth = depth;
}
@end
@program deferred_lighting deferred_lighting_vs deferred_lighting_fs
