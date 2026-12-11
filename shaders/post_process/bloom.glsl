// Bloom, a port of Bevy 0.20's `bevy_post_process/src/bloom/bloom.wesl`: each
// pass halves the image below it (13 taps), then each is upsampled (3x3 tent)
// and blended into the sharper one above it, ending on the scene.
//
// References:
// [COD] Next Generation Post Processing in Call of Duty: Advanced Warfare
// [PBB] Physically Based Bloom, learnopengl.com
//
// One program serves every pass; `params.x` selects it: 1 first downsample
// (firefly reduction, clamp, optional soft threshold), 2 downsample,
// 3 upsample and blend. Bevy blends the upsample with the render pass's blend
// constant; here the pass reads the image it blends over (`dest_tex`) and
// writes a third, so no pass reads its own attachment.
@vs bloom_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;
void main() { fullscreen_vertex_shader(); }
@end

@fs bloom_fs
import core_pipeline::fullscreen_vertex_shader::FullscreenVertexOutput;

layout(binding = 0) uniform bloom_params {
    // threshold, threshold - knee, 2 knee, 0.25 / (knee + 0.00001)
    vec4 threshold_precomputations;
    // xy: bloom scale over the input's size in pixels
    vec4 texel;
    // x: pass, y: blend factor, z: 1 when additive, w: 1 with a threshold
    vec4 params;
};
layout(binding = 0) uniform texture2D input_tex;
layout(binding = 1) uniform texture2D dest_tex;
layout(binding = 0) uniform sampler linear_sampler;
layout(location = 0) out vec4 frag_color;

vec3 tap(vec2 uv) { return texture(sampler2D(input_tex, linear_sampler), uv).rgb; }

// https://catlikecoding.com/unity/tutorials/advanced-rendering/bloom/#3.4
vec3 soft_threshold(vec3 color) {
    float brightness = max(color.r, max(color.g, color.b));
    float softness = brightness - threshold_precomputations.y;
    softness = clamp(softness, 0.0, threshold_precomputations.z);
    softness = softness * softness * threshold_precomputations.w;
    float contribution = max(brightness - threshold_precomputations.x, softness);
    contribution /= max(brightness, 0.00001); // no division by 0
    return color * contribution;
}

// http://graphicrants.blogspot.com/2013/12/tone-mapping.html
// Rec. 709 luminance, in linear colour.
float karis_average(vec3 color) {
    float luma = dot(color, vec3(0.2126, 0.7152, 0.0722)) / 4.0;
    return 1.0 / (1.0 + luma);
}

// [COD] slide 153. Bevy keeps a constant-offset path for a uniform scale;
// the offsets here are always computed, which gives the same taps.
vec3 sample_input_13_tap(vec2 uv, bool first) {
    vec2 ps = texel.xy;
    vec2 pl = 2.0 * ps;
    vec2 ns = -1.0 * ps;
    vec2 nl = -2.0 * ps;
    vec3 a = tap(uv + vec2(nl.x, pl.y));
    vec3 b = tap(uv + vec2(0.0, pl.y));
    vec3 c = tap(uv + vec2(pl.x, pl.y));
    vec3 d = tap(uv + vec2(nl.x, 0.0));
    vec3 e = tap(uv);
    vec3 f = tap(uv + vec2(pl.x, 0.0));
    vec3 g = tap(uv + vec2(nl.x, nl.y));
    vec3 h = tap(uv + vec2(0.0, nl.y));
    vec3 i = tap(uv + vec2(pl.x, nl.y));
    vec3 j = tap(uv + vec2(ns.x, ps.y));
    vec3 k = tap(uv + vec2(ps.x, ps.y));
    vec3 l = tap(uv + vec2(ns.x, ns.y));
    vec3 m = tap(uv + vec2(ps.x, ns.y));
    if (first) {
        // [COD] slide 168: the scene may hold fireflies (single very bright
        // pixels) that should not bloom. Brian Karis's weighted average
        // limits each group's luma range, as in [PBB].
        vec3 group0 = (a + b + d + e) * (0.125 / 4.0);
        vec3 group1 = (b + c + e + f) * (0.125 / 4.0);
        vec3 group2 = (d + e + g + h) * (0.125 / 4.0);
        vec3 group3 = (e + f + h + i) * (0.125 / 4.0);
        vec3 group4 = (j + k + l + m) * (0.5 / 4.0);
        group0 *= karis_average(group0);
        group1 *= karis_average(group1);
        group2 *= karis_average(group2);
        group3 *= karis_average(group3);
        group4 *= karis_average(group4);
        return group0 + group1 + group2 + group3 + group4;
    }
    vec3 s = (a + c + g + i) * 0.03125;
    s += (b + d + f + h) * 0.0625;
    s += (e + j + k + l + m) * 0.125;
    return s;
}

// [COD] slide 162. With a nonuniform scale the stretched tent is not exact
// but smoother.
vec3 sample_input_3x3_tent(vec2 uv) {
    float x = texel.x;
    float y = texel.y;
    vec3 a = tap(vec2(uv.x - x, uv.y + y));
    vec3 b = tap(vec2(uv.x, uv.y + y));
    vec3 c = tap(vec2(uv.x + x, uv.y + y));
    vec3 d = tap(vec2(uv.x - x, uv.y));
    vec3 e = tap(vec2(uv.x, uv.y));
    vec3 f = tap(vec2(uv.x + x, uv.y));
    vec3 g = tap(vec2(uv.x - x, uv.y - y));
    vec3 h = tap(vec2(uv.x, uv.y - y));
    vec3 i = tap(vec2(uv.x + x, uv.y - y));
    vec3 s = e * 0.25;
    s += (b + d + f + h) * 0.125;
    s += (a + c + g + i) * 0.0625;
    return s;
}

void main() {
    vec2 uv = fullscreen.uv;
    float pass = params.x;
    if (pass == 1.0) {
        vec3 s = sample_input_13_tap(uv, true);
        // The lower bound keeps a multiplication by 0 from spreading through
        // the pyramid as black boxes; the upper bound keeps NaNs out.
        s = clamp(s, vec3(0.0001), vec3(3.40282347E+37));
        if (params.w != 0.0) {
            s = soft_threshold(s);
        }
        frag_color = vec4(s, 1.0);
    } else if (pass == 2.0) {
        frag_color = vec4(sample_input_13_tap(uv, false), 1.0);
    } else {
        // Bevy's blend states: colour `src * c + dst * (1 - c)` (energy
        // conserving) or `src * c + dst` (additive); alpha stays the
        // destination's, so bloom never alters coverage.
        vec4 dst = texture(sampler2D(dest_tex, linear_sampler), uv);
        vec3 src = sample_input_3x3_tent(uv);
        float keep = params.z != 0.0 ? 1.0 : 1.0 - params.y;
        frag_color = vec4(src * params.y + dst.rgb * keep, dst.a);
    }
}
@end
@program bloom bloom_vs bloom_fs
