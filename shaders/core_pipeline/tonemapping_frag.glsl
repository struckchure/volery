// Port of bevy_core_pipeline/src/tonemapping/tonemapping_frag.wesl (Bevy
// 0.20.1) with the fullscreen vertex stage: tonemaps an HDR main texture
// into an LDR (sRGB) target. Defs: one `TONEMAP_METHOD_*`, HUE_ROTATE,
// WHITE_BALANCE, SECTIONAL_COLOR_GRADING (core_pipeline::tonemapping),
// DEBAND_DITHER and AUTO_EXPOSURE (Volery: Bevy's auto exposure writes the
// view's colour-grading exposure on the GPU; here the pass adds the
// exposure from auto exposure's state buffer in view slot 1).
//
// Bindings (shader/slots.v group 0): the View block in uniform block slot
// 0, the HDR texture in view slot 0 with its sampler in sampler slot 0,
// the LUT in view slot 15 / sampler slot 5 (core_pipeline::lut_bindings;
// only the LUT methods declare it).

@vs tonemapping_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;

void main() {
    fullscreen_vertex_shader();
}
@end

@fs tonemapping_fs
import render::view::View;
import render::maths::powsafe;
import core_pipeline::fullscreen_vertex_shader::FullscreenVertexOutput;
import core_pipeline::tonemapping::{ColorGrading, tone_mapping, screen_space_dither, view_color_grading};

layout(binding = 0) uniform texture2D hdr_texture;
layout(binding = 0) uniform sampler hdr_sampler;

@if(AUTO_EXPOSURE && !AUTO_EXPOSURE_TEXTURE) {
// sokol needs a storage buffer to be a flexible array of a struct.
struct AutoExposureState {
    float exposure;
};
layout(binding = 1) readonly buffer AutoExposureStateBuffer {
    AutoExposureState auto_exposure_state[];
};
}
// Volery (D15): without compute the exposure is a 1x1 R32F texture
// (post_process::auto_exposure::auto_exposure_average).
@if(AUTO_EXPOSURE_TEXTURE) {
@image_sample_type auto_exposure_texture unfilterable_float
@sampler_type auto_exposure_sampler nonfiltering
layout(binding = 1) uniform texture2D auto_exposure_texture;
layout(binding = 1) uniform sampler auto_exposure_sampler;
}

layout(location = 0) out vec4 frag_color;

void main() {
    vec2 uv = fullscreen.uv;
    vec4 hdr_color = texture(sampler2D(hdr_texture, hdr_sampler), uv);

    ColorGrading color_grading = view_color_grading();
@if(AUTO_EXPOSURE && !AUTO_EXPOSURE_TEXTURE) {
    color_grading.exposure += auto_exposure_state[0].exposure;
}
@if(AUTO_EXPOSURE_TEXTURE) {
    color_grading.exposure += texelFetch(sampler2D(auto_exposure_texture, auto_exposure_sampler), ivec2(0, 0), 0).r;
}
    vec3 output_rgb = tone_mapping(hdr_color, color_grading).rgb;

@if(DEBAND_DITHER) {
    output_rgb = powsafe(output_rgb.rgb, 1.0 / 2.2);
    output_rgb = output_rgb + screen_space_dither(gl_FragCoord.xy);
    // This conversion back to linear space is required because our output
    // texture format is SRGB; the GPU will assume our output is linear and
    // will apply an SRGB conversion.
    output_rgb = powsafe(output_rgb.rgb, 2.2);
}

    frag_color = vec4(output_rgb, hdr_color.a);
}
@end

@program tonemapping tonemapping_vs tonemapping_fs
