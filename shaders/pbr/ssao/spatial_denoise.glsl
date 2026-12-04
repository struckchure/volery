// Port of bevy_pbr/src/ssao/spatial_denoise.wesl (Bevy 0.20.1): a 3x3
// bilateral filter (edge-preserving blur).
// https://people.csail.mit.edu/sparis/bf_course/course_notes.pdf
//
// Note: Does not use the Gaussian kernel part of a typical bilateral blur.
// From the paper: "use the information gathered on a neighborhood of 4 × 4
// using a bilateral filter for reconstruction, using _uniform_ convolution
// weights".
//
// Note: The paper does a 4x4 (not quite centered) filter, offset by +/- 1
// pixel every other frame. XeGTAO does a 3x3 filter, on two pixels at a
// time per compute thread, applied twice. We do a 3x3 filter, on 1 pixel per
// compute thread, applied once.
//
// Volery: texel fetches where Bevy gathers (the same 3x3 neighbourhood,
// clamped to the edge).
@cs spatial_denoise_cs
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

@image_sample_type ambient_occlusion_noisy unfilterable_float
@image_sample_type depth_differences uint
@sampler_type point_clamp_sampler nonfiltering
layout(binding = 0) uniform texture2D ambient_occlusion_noisy;
layout(binding = 1) uniform utexture2D depth_differences;
@if(USE_R16FLOAT)
layout(binding = 2, r16f) uniform writeonly image2D ambient_occlusion;
@else
layout(binding = 2, r32f) uniform writeonly image2D ambient_occlusion;
layout(binding = 0) uniform sampler point_clamp_sampler;

float visibility_at(ivec2 p) {
    ivec2 size = textureSize(sampler2D(ambient_occlusion_noisy, point_clamp_sampler), 0);
    return texelFetch(sampler2D(ambient_occlusion_noisy, point_clamp_sampler), clamp(p, ivec2(0), size - ivec2(1)), 0).r;
}

vec4 edges_at(ivec2 p) {
    ivec2 size = textureSize(usampler2D(depth_differences, point_clamp_sampler), 0);
    return unpackUnorm4x8(texelFetch(usampler2D(depth_differences, point_clamp_sampler), clamp(p, ivec2(0), size - ivec2(1)), 0).r);
}

void main() {
    ivec2 p = ivec2(gl_GlobalInvocationID.xy);

    vec4 left_edges = edges_at(p + ivec2(-1, 0));
    vec4 right_edges = edges_at(p + ivec2(1, 0));
    vec4 top_edges = edges_at(p + ivec2(0, -1));
    vec4 bottom_edges = edges_at(p + ivec2(0, 1));
    vec4 center_edges = edges_at(p);
    center_edges *= vec4(left_edges.y, right_edges.x, top_edges.w, bottom_edges.z);

    float center_weight = 1.2;
    float left_weight = center_edges.x;
    float right_weight = center_edges.y;
    float top_weight = center_edges.z;
    float bottom_weight = center_edges.w;
    float top_left_weight = 0.425 * (top_weight * top_edges.x + left_weight * left_edges.z);
    float top_right_weight = 0.425 * (top_weight * top_edges.y + right_weight * right_edges.z);
    float bottom_left_weight = 0.425 * (bottom_weight * bottom_edges.x + left_weight * left_edges.w);
    float bottom_right_weight = 0.425 * (bottom_weight * bottom_edges.y + right_weight * right_edges.w);

    float center_visibility = visibility_at(p);
    float left_visibility = visibility_at(p + ivec2(-1, 0));
    float right_visibility = visibility_at(p + ivec2(1, 0));
    float top_visibility = visibility_at(p + ivec2(0, -1));
    float bottom_visibility = visibility_at(p + ivec2(0, 1));
    float top_left_visibility = visibility_at(p + ivec2(-1, -1));
    float top_right_visibility = visibility_at(p + ivec2(1, -1));
    float bottom_left_visibility = visibility_at(p + ivec2(-1, 1));
    float bottom_right_visibility = visibility_at(p + ivec2(1, 1));

    float sum = center_visibility * center_weight;
    sum += left_visibility * left_weight;
    sum += right_visibility * right_weight;
    sum += top_visibility * top_weight;
    sum += bottom_visibility * bottom_weight;
    sum += top_left_visibility * top_left_weight;
    sum += top_right_visibility * top_right_weight;
    sum += bottom_left_visibility * bottom_left_weight;
    sum += bottom_right_visibility * bottom_right_weight;

    float sum_weight = center_weight;
    sum_weight += left_weight;
    sum_weight += right_weight;
    sum_weight += top_weight;
    sum_weight += bottom_weight;
    sum_weight += top_left_weight;
    sum_weight += top_right_weight;
    sum_weight += bottom_left_weight;
    sum_weight += bottom_right_weight;

    float denoised_visibility = sum / sum_weight;

    imageStore(ambient_occlusion, p, vec4(denoised_visibility, 0.0, 0.0, 0.0));
}
@end
@program spatial_denoise spatial_denoise_cs
