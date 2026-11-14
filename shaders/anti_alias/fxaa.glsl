// Reference directional FXAA with diagonal luma range rejection. The encode
// variant writes display codes into an explicitly linear UNORM scratch.
// Filtering interpolates those codes; output decodes back to canonical linear.
@vs fxaa_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;
void main() { fullscreen_vertex_shader(); }
@end

@fs fxaa_fs
import core_pipeline::fullscreen_vertex_shader::FullscreenVertexOutput;
import render::color_operations::{linear_to_srgb, srgb_to_linear};
layout(binding = 0) uniform fxaa_params { vec4 texel; };
layout(binding = 0) uniform texture2D source_tex;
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
    @if(FXAA_ENCODE) {
        c.rgb = linear_to_srgb(c.rgb);
    }
    @if(!FXAA_ENCODE) {
        vec3 nw = source(uv + texel.xy * vec2(-1, -1)).rgb;
        vec3 ne = source(uv + texel.xy * vec2(1, -1)).rgb;
        vec3 sw = source(uv + texel.xy * vec2(-1, 1)).rgb;
        vec3 se = source(uv + texel.xy).rgb;
        float m = luma(c.rgb), a = luma(nw), b = luma(ne), d = luma(sw), e = luma(se);
        float lo = min(m, min(min(a, b), min(d, e)));
        float hi = max(m, max(max(a, b), max(d, e)));
        if (hi - lo >= max(0.0312, hi * 0.125)) {
            vec2 dir = vec2(-((a + b) - (d + e)), (a + d) - (b + e));
            float reduce = max((a + b + d + e) * 0.03125, 0.0078125);
            dir = clamp(dir / (min(abs(dir.x), abs(dir.y)) + reduce),
                        vec2(-8), vec2(8)) * texel.xy;
            vec3 aa = 0.5 * (source(uv + dir * (-1.0 / 6.0)).rgb
                           + source(uv + dir * (1.0 / 6.0)).rgb);
            vec3 bb = aa * 0.5 + 0.25 * (source(uv - dir * 0.5).rgb
                                      + source(uv + dir * 0.5).rgb);
            c.rgb = (luma(bb) < lo || luma(bb) > hi) ? aa : bb;
        }
        c.rgb = srgb_to_linear(c.rgb);
    }
    frag_color = c;
}
@end
@program fxaa fxaa_vs fxaa_fs
