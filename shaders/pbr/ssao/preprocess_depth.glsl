// Port of bevy_pbr/src/ssao/preprocess_depth.wesl (Bevy 0.20.1): inputs a
// depth texture and outputs a MIP chain of depths. Because SSAO's
// performance is bound by texture reads, this increases performance over
// using the full resolution depth for every sample.
//
// Reference: https://research.nvidia.com/sites/default/files/pubs/2012-06_Scalable-Ambient-Obscurance/McGuire12SAO.pdf, section 2.2
//
// Volery: the input is the camera's copied prepass depth (an unfilterable
// float texture), read with texel fetches where Bevy gathers; the five
// mips are storage-image views of one texture (views 1-5). Uniform block
// 0 is the camera's view.
@cs preprocess_depth_cs
import render::view::View;

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

@image_sample_type input_depth unfilterable_float
@sampler_type point_clamp_sampler nonfiltering
layout(binding = 0) uniform texture2D input_depth;
layout(binding = 0) uniform sampler point_clamp_sampler;
@if(USE_R16FLOAT) {
layout(binding = 1, r16f) uniform writeonly image2D preprocessed_depth_mip0;
layout(binding = 2, r16f) uniform writeonly image2D preprocessed_depth_mip1;
layout(binding = 3, r16f) uniform writeonly image2D preprocessed_depth_mip2;
layout(binding = 4, r16f) uniform writeonly image2D preprocessed_depth_mip3;
layout(binding = 5, r16f) uniform writeonly image2D preprocessed_depth_mip4;
}
@if(!USE_R16FLOAT) {
layout(binding = 1, r32f) uniform writeonly image2D preprocessed_depth_mip0;
layout(binding = 2, r32f) uniform writeonly image2D preprocessed_depth_mip1;
layout(binding = 3, r32f) uniform writeonly image2D preprocessed_depth_mip2;
layout(binding = 4, r32f) uniform writeonly image2D preprocessed_depth_mip3;
layout(binding = 5, r32f) uniform writeonly image2D preprocessed_depth_mip4;
}

// Using 4 depths from the previous MIP, compute a weighted average for the
// depth of the current MIP.
float weighted_average(float depth0, float depth1, float depth2, float depth3) {
    float depth_range_scale_factor = 0.75;
    float effect_radius = depth_range_scale_factor * 0.5 * 1.457;
    float falloff_range = 0.615 * effect_radius;
    float falloff_from = effect_radius * (1.0 - 0.615);
    float falloff_mul = -1.0 / falloff_range;
    float falloff_add = falloff_from / falloff_range + 1.0;

    float min_depth = min(min(depth0, depth1), min(depth2, depth3));
    float weight0 = clamp((depth0 - min_depth) * falloff_mul + falloff_add, 0.0, 1.0);
    float weight1 = clamp((depth1 - min_depth) * falloff_mul + falloff_add, 0.0, 1.0);
    float weight2 = clamp((depth2 - min_depth) * falloff_mul + falloff_add, 0.0, 1.0);
    float weight3 = clamp((depth3 - min_depth) * falloff_mul + falloff_add, 0.0, 1.0);
    float weight_total = weight0 + weight1 + weight2 + weight3;

    return ((weight0 * depth0) + (weight1 * depth1) + (weight2 * depth2) + (weight3 * depth3)) / weight_total;
}

float load_depth(ivec2 p, ivec2 size) {
    return texelFetch(sampler2D(input_depth, point_clamp_sampler), clamp(p, ivec2(0), size - ivec2(1)), 0).r;
}

// Used to share the depths from the previous MIP level between all
// invocations in a workgroup.
shared float previous_mip_depth[8][8];

void main() {
    ivec2 base_coordinates = ivec2(gl_GlobalInvocationID.xy);
    uvec2 local_id = gl_LocalInvocationID.xy;

    // MIP 0 - Copy 4 texels from the input depth (per invocation, 8x8
    // invocations per workgroup).
    ivec2 pixel_coordinates0 = base_coordinates * 2;
    ivec2 pixel_coordinates1 = pixel_coordinates0 + ivec2(1, 0);
    ivec2 pixel_coordinates2 = pixel_coordinates0 + ivec2(0, 1);
    ivec2 pixel_coordinates3 = pixel_coordinates0 + ivec2(1, 1);
    ivec2 input_size = textureSize(sampler2D(input_depth, point_clamp_sampler), 0);
    ivec2 origin = ivec2(view.viewport.xy);
    float d0 = load_depth(origin + pixel_coordinates0, input_size);
    float d1 = load_depth(origin + pixel_coordinates1, input_size);
    float d2 = load_depth(origin + pixel_coordinates2, input_size);
    float d3 = load_depth(origin + pixel_coordinates3, input_size);
    imageStore(preprocessed_depth_mip0, pixel_coordinates0, vec4(d0, 0.0, 0.0, 0.0));
    imageStore(preprocessed_depth_mip0, pixel_coordinates1, vec4(d1, 0.0, 0.0, 0.0));
    imageStore(preprocessed_depth_mip0, pixel_coordinates2, vec4(d2, 0.0, 0.0, 0.0));
    imageStore(preprocessed_depth_mip0, pixel_coordinates3, vec4(d3, 0.0, 0.0, 0.0));

    // MIP 1 - Weighted average of MIP 0's depth values (per invocation, 8x8
    // invocations per workgroup).
    float depth_mip1 = weighted_average(d0, d1, d2, d3);
    imageStore(preprocessed_depth_mip1, base_coordinates, vec4(depth_mip1, 0.0, 0.0, 0.0));
    previous_mip_depth[local_id.x][local_id.y] = depth_mip1;

    memoryBarrierShared();
    barrier();

    // MIP 2 - Weighted average of MIP 1's depth values (per invocation, 4x4
    // invocations per workgroup).
    if (all(equal(local_id % uvec2(2u), uvec2(0u)))) {
        float depth0 = previous_mip_depth[local_id.x + 0u][local_id.y + 0u];
        float depth1 = previous_mip_depth[local_id.x + 1u][local_id.y + 0u];
        float depth2 = previous_mip_depth[local_id.x + 0u][local_id.y + 1u];
        float depth3 = previous_mip_depth[local_id.x + 1u][local_id.y + 1u];
        float depth_mip2 = weighted_average(depth0, depth1, depth2, depth3);
        imageStore(preprocessed_depth_mip2, base_coordinates / 2, vec4(depth_mip2, 0.0, 0.0, 0.0));
        previous_mip_depth[local_id.x][local_id.y] = depth_mip2;
    }

    memoryBarrierShared();
    barrier();

    // MIP 3 - Weighted average of MIP 2's depth values (per invocation, 2x2
    // invocations per workgroup).
    if (all(equal(local_id % uvec2(4u), uvec2(0u)))) {
        float depth0 = previous_mip_depth[local_id.x + 0u][local_id.y + 0u];
        float depth1 = previous_mip_depth[local_id.x + 2u][local_id.y + 0u];
        float depth2 = previous_mip_depth[local_id.x + 0u][local_id.y + 2u];
        float depth3 = previous_mip_depth[local_id.x + 2u][local_id.y + 2u];
        float depth_mip3 = weighted_average(depth0, depth1, depth2, depth3);
        imageStore(preprocessed_depth_mip3, base_coordinates / 4, vec4(depth_mip3, 0.0, 0.0, 0.0));
        previous_mip_depth[local_id.x][local_id.y] = depth_mip3;
    }

    memoryBarrierShared();
    barrier();

    // MIP 4 - Weighted average of MIP 3's depth values (per invocation, 1
    // invocation per workgroup).
    if (all(equal(local_id % uvec2(8u), uvec2(0u)))) {
        float depth0 = previous_mip_depth[local_id.x + 0u][local_id.y + 0u];
        float depth1 = previous_mip_depth[local_id.x + 4u][local_id.y + 0u];
        float depth2 = previous_mip_depth[local_id.x + 0u][local_id.y + 4u];
        float depth3 = previous_mip_depth[local_id.x + 4u][local_id.y + 4u];
        float depth_mip4 = weighted_average(depth0, depth1, depth2, depth3);
        imageStore(preprocessed_depth_mip4, base_coordinates / 8, vec4(depth_mip4, 0.0, 0.0, 0.0));
    }
}
@end
@program preprocess_depth preprocess_depth_cs
