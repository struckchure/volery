// Port of bevy_core_pipeline/src/blit/blit.wesl (Bevy 0.20.1), with the
// fullscreen vertex stage. Defs: SRGB_TO_LINEAR, OKLAB_TO_LINEAR
// (`CompositingSpace`), and OUTPUT_SRGB (Volery: encodes linear colour to
// sRGB when the target is a non-sRGB swapchain).

@vs blit_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;

void main() {
    fullscreen_vertex_shader();
}
@end

@fs blit_fs
import core_pipeline::fullscreen_vertex_shader::FullscreenVertexOutput;
@if(SRGB_TO_LINEAR) import render::color_operations::srgb_to_linear;
@if(OKLAB_TO_LINEAR) import render::color_operations::oklab_to_linear_rgb;
@if(OUTPUT_SRGB) import render::color_operations::linear_to_srgb;

layout(binding = 0) uniform texture2D in_texture;
layout(binding = 0) uniform sampler in_sampler;

layout(location = 0) out vec4 frag_color;

void main() {
    vec2 uv = fullscreen.uv;
#if SOKOL_GLSL
    // D18: GL stores render targets bottom row first, so main textures are
    // sampled upside down there.
    uv.y = 1.0 - uv.y;
#endif
    vec4 color = texture(sampler2D(in_texture, in_sampler), uv);
    @if(SRGB_TO_LINEAR)
    color = vec4(srgb_to_linear(color.rgb), color.a);
    @if(OKLAB_TO_LINEAR)
    color = vec4(oklab_to_linear_rgb(color.rgb), color.a);
    @if(OUTPUT_SRGB)
    color = vec4(linear_to_srgb(color.rgb), color.a);
    frag_color = color;
}
@end

@program blit blit_vs blit_fs
