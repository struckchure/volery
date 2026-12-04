// Port of bevy_post_process/src/effect_stack/post_process.wesl (Bevy
// 0.20.1) with the fullscreen vertex stage: lens distortion, chromatic
// aberration and vignette in one pass (`post_process.EffectStackPlugin`).

@vs post_process_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;
void main() { fullscreen_vertex_shader(); }
@end

@fs post_process_fs
import core_pipeline::fullscreen_vertex_shader::FullscreenVertexOutput;
import post_process::effect_stack::chromatic_aberration::chromatic_aberration;
import post_process::effect_stack::lens_distortion::lens_distortion;
import post_process::effect_stack::vignette::vignette;

layout(location = 0) out vec4 frag_color;

void main() {
    vec2 distorted_uv = lens_distortion(fullscreen.uv);
    vec3 color = chromatic_aberration(distorted_uv);
    frag_color = vec4(vignette(fullscreen.uv, color), 1.0);
}
@end
@program post_process post_process_vs post_process_fs
