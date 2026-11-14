// Four-tap threshold/downsample and distinct-level bilinear accumulation from
// the previous renderer's tested post.glsl. Exposure is already in scene RGB.
@vs bloom_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;
void main() { fullscreen_vertex_shader(); }
@end

@fs bloom_fs
import core_pipeline::fullscreen_vertex_shader::FullscreenVertexOutput;

layout(binding = 0) uniform bloom_params {
    vec4 texel_mode_threshold;
    vec4 intensity;
};
layout(binding = 0) uniform texture2D source_tex;
layout(binding = 1) uniform texture2D bloom_tex;
layout(binding = 0) uniform sampler linear_sampler;
layout(location = 0) out vec4 frag_color;

vec4 source(vec2 uv) { return texture(sampler2D(source_tex, linear_sampler), uv); }
float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

void main() {
    vec2 uv = fullscreen.uv;
#if SOKOL_GLSL
    uv.y = 1.0 - uv.y;
#endif
    vec4 c = source(uv);
    float mode = texel_mode_threshold.z;
    if (mode == 1.0) {
        vec2 t = texel_mode_threshold.xy * 0.5;
        c = (source(uv + vec2(-t.x, -t.y)) + source(uv + vec2(t.x, -t.y))
           + source(uv + vec2(-t.x, t.y)) + source(uv + t)) * 0.25;
        float y = luma(c.rgb);
        c.rgb *= max(y - texel_mode_threshold.w, 0.0) / max(y, 0.00001);
    } else if (mode == 2.0) {
        c.rgb += texture(sampler2D(bloom_tex, linear_sampler), uv).rgb;
    } else {
        c.rgb += intensity.x * texture(sampler2D(bloom_tex, linear_sampler), uv).rgb;
    }
    // Bloom never alters coverage, exposure or the final output transfer.
    frag_color = c;
}
@end
@program bloom bloom_vs bloom_fs
