// Port of bevy_anti_alias/src/contrast_adaptive_sharpening/
// robust_contrast_adaptive_sharpening.wesl (Bevy 0.20.1):
//
// Copyright (c) 2022 Advanced Micro Devices, Inc. All rights reserved.
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
// The above copyright notice and this permission notice shall be included in
// all copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
// THE SOFTWARE.
//
// Defs: RCAS_DENOISE. Bindings: the screen texture in view 0, sampler 0,
// `CASUniforms` in uniform block 0.

@vs cas_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;
void main() { fullscreen_vertex_shader(); }
@end

@fs cas_fs
import core_pipeline::fullscreen_vertex_shader::FullscreenVertexOutput;

layout(binding = 0) uniform CASUniforms {
    float sharpness;
    float pad_a;
    float pad_b;
    float pad_c;
} uniforms;
layout(binding = 0) uniform texture2D screenTexture;
layout(binding = 0) uniform sampler samp;

layout(location = 0) out vec4 frag_color;

// This is set at the limit of providing unnatural results for sharpening.
const float FSR_RCAS_LIMIT = 0.1875;
// -4.0 instead of -1.0 to avoid issues with MSAA.
const vec2 peakC = vec2(10.0, -40.0);

// Robust Contrast Adaptive Sharpening (RCAS)
// Based on the following implementation:
// https://github.com/GPUOpen-Effects/FidelityFX-FSR2/blob/ea97a113b0f9cadf519fbcff315cc539915a3acd/src/ffx-fsr2-api/shaders/ffx_fsr1.h#L672
// RCAS is based on the following logic.
// RCAS uses a 5 tap filter in a cross pattern (same as CAS),
//    W                b
//  W 1 W  for taps  d e f
//    W                h
// Where 'W' is the negative lobe weight.
//  output = (W*(b+d+f+h)+e)/(4*W+1)
// RCAS solves for 'W' by seeing where the signal might clip out of the {0 to 1} input range,
//  0 == (W*(b+d+f+h)+e)/(4*W+1) -> W = -e/(b+d+f+h)
//  1 == (W*(b+d+f+h)+e)/(4*W+1) -> W = (1-e)/(b+d+f+h-4)
// Then chooses the 'W' which results in no clipping, limits 'W', and multiplies by the 'sharp' amount.
// This solution above has issues with MSAA input as the steps along the gradient cause edge detection issues.
// So RCAS uses 4x the maximum and 4x the minimum (depending on equation)in place of the individual taps.
// As well as switching from 'e' to either the minimum or maximum (depending on side), to help in energy conservation.
// This stabilizes RCAS.
// RCAS does a simple highpass which is normalized against the local contrast then shaped,
//       0.25
//  0.25  -1  0.25
//       0.25
// This is used as a noise detection filter, to reduce the effect of RCAS on grain, and focus on real edges.
// The CAS node runs after tonemapping, so the input will be in the range of 0 to 1.
void main() {
    vec2 uv = fullscreen.uv;
    // Algorithm uses minimal 3x3 pixel neighborhood.
    //    b
    //  d e f
    //    h
    vec3 b = textureOffset(sampler2D(screenTexture, samp), uv, ivec2(0, -1)).rgb;
    vec3 d = textureOffset(sampler2D(screenTexture, samp), uv, ivec2(-1, 0)).rgb;
    // We need the alpha value of the pixel we're working on for the output
    vec4 e = texture(sampler2D(screenTexture, samp), uv).rgba;
    vec3 f = textureOffset(sampler2D(screenTexture, samp), uv, ivec2(1, 0)).rgb;
    vec3 h = textureOffset(sampler2D(screenTexture, samp), uv, ivec2(0, 1)).rgb;
    // Min and max of ring.
    vec3 mn4 = min(min(b, d), min(f, h));
    vec3 mx4 = max(max(b, d), max(f, h));
    // Limiters
    // 4.0 to avoid issues with MSAA.
    vec3 hitMin = mn4 / (4.0 * mx4);
    vec3 hitMax = (peakC.x - mx4) / (peakC.y + 4.0 * mn4);
    vec3 lobeRGB = max(-hitMin, hitMax);
    float lobe = max(-FSR_RCAS_LIMIT, min(0.0, max(lobeRGB.r, max(lobeRGB.g, lobeRGB.b)))) * uniforms.sharpness;
@if(RCAS_DENOISE) {
    // Luma times 2.
    float bL = b.b * 0.5 + (b.r * 0.5 + b.g);
    float dL = d.b * 0.5 + (d.r * 0.5 + d.g);
    float eL = e.b * 0.5 + (e.r * 0.5 + e.g);
    float fL = f.b * 0.5 + (f.r * 0.5 + f.g);
    float hL = h.b * 0.5 + (h.r * 0.5 + h.g);
    // Noise detection.
    float noise = 0.25 * bL + 0.25 * dL + 0.25 * fL + 0.25 * hL - eL;
    noise = clamp(abs(noise) / (max(max(bL, dL), max(fL, hL)) - min(min(bL, dL), min(fL, hL))), 0.0, 1.0);
    noise = 1.0 - 0.5 * noise;
    // Apply noise removal.
    lobe *= noise;
}
    frag_color = vec4((lobe * b + lobe * d + lobe * f + lobe * h + e.rgb) / (4.0 * lobe + 1.0), e.w);
}
@end
@program cas cas_vs cas_fs
