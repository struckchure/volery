// Port of bevy_pbr/src/ssao/ssao.wesl (Bevy 0.20.1): Visibility Bitmask
// Ambient Occlusion (VBAO).
// Paper: https://ar5iv.labs.arxiv.org/html/2301.11376
//
// Source code heavily based on XeGTAO v1.30 from Intel
// https://github.com/GameTechDev/XeGTAO/blob/0d177ce06bfa642f64d8af4de1197ad1bcb862d4/Source/Rendering/Shaders/XeGTAO.hlsli
//
// Source code based on the existing XeGTAO implementation and
// https://cdrinmatane.github.io/posts/ssaovb-code/
//
// Source code base on SSRT3 implementation
// https://github.com/cdrinmatane/SSRT3
//
// Volery: texel fetches where Bevy gathers (same footprints, clamped to the
// edge as Bevy's clamp sampler does); the Hilbert index is computed here
// rather than read from Bevy's 64x64 R16Uint LUT (same values, including
// the LUT's transposed upload); the normal prepass holds signed world
// normals (Bevy decodes its rgb10a2 `n * 0.5 + 0.5`).
@cs ssao_cs
import render::view::View;
import render::globals::Globals;
import render::maths::{fast_acos, PI, HALF_PI};

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

@image_sample_type normals unfilterable_float
@sampler_type point_clamp_sampler nonfiltering
@sampler_type linear_clamp_sampler filtering
layout(binding = 0) uniform texture2D preprocessed_depth;
layout(binding = 1) uniform texture2D normals;
@if(USE_R16FLOAT)
layout(binding = 3, r16f) uniform writeonly image2D ambient_occlusion;
@else
layout(binding = 3, r32f) uniform writeonly image2D ambient_occlusion;
layout(binding = 4, r32ui) uniform writeonly uimage2D depth_differences;
layout(binding = 2) uniform SsaoSettings {
    float radius;
    float thickness;
} settings;
layout(binding = 0) uniform sampler point_clamp_sampler;
layout(binding = 1) uniform sampler linear_clamp_sampler;

// hilbert_index is Bevy's `hilbert_index` (https://www.shadertoy.com/view/3tB3z3)
// over a 64x64 grid.
uint hilbert_index(uint x_in, uint y_in) {
    uint x = x_in;
    uint y = y_in;
    uint index = 0u;
    for (uint level = 32u; level > 0u; level /= 2u) {
        uint region_x = (x & level) > 0u ? 1u : 0u;
        uint region_y = (y & level) > 0u ? 1u : 0u;
        index += level * level * ((3u * region_x) ^ region_y);
        if (region_y == 0u) {
            if (region_x == 1u) {
                x = 63u - x;
                y = 63u - y;
            }
            uint t = x;
            x = y;
            y = t;
        }
    }
    return index;
}

vec2 load_noise(ivec2 pixel_coordinates) {
    // Bevy's LUT is built [x][y] and uploaded row-major, so the texel at
    // (px, py) holds hilbert_index(py, px).
    uvec2 p = uvec2(pixel_coordinates % 64);
    uint index = hilbert_index(p.y, p.x);

@if(TEMPORAL_JITTER)
    index += 288u * (uint(globals.frame_count) % 64u);

    // R2 sequence - http://extremelearning.com.au/unreasonable-effectiveness-of-quasirandom-sequences
    return fract(0.5 + float(index) * vec2(0.75487766624669276005, 0.5698402909980532659114));
}

float load_depth0(ivec2 p) {
    ivec2 size = textureSize(sampler2D(preprocessed_depth, point_clamp_sampler), 0);
    return texelFetch(sampler2D(preprocessed_depth, point_clamp_sampler), clamp(p, ivec2(0), size - ivec2(1)), 0).r;
}

// Calculate differences in depth between neighbor pixels (later used by
// the spatial denoiser pass to preserve object edges).
float calculate_neighboring_depth_differences(ivec2 pixel_coordinates) {
    // Sample the pixel's depth and 4 depths around it
    float depth_center = load_depth0(pixel_coordinates);
    float depth_left = load_depth0(pixel_coordinates + ivec2(-1, 0));
    float depth_top = load_depth0(pixel_coordinates + ivec2(0, -1));
    float depth_bottom = load_depth0(pixel_coordinates + ivec2(0, 1));
    float depth_right = load_depth0(pixel_coordinates + ivec2(1, 0));

    // Calculate the depth differences (large differences represent object edges)
    vec4 edge_info = vec4(depth_left, depth_right, depth_top, depth_bottom) - depth_center;
    float slope_left_right = (edge_info.y - edge_info.x) * 0.5;
    float slope_top_bottom = (edge_info.w - edge_info.z) * 0.5;
    vec4 edge_info_slope_adjusted = edge_info + vec4(slope_left_right, -slope_left_right, slope_top_bottom, -slope_top_bottom);
    edge_info = min(abs(edge_info), abs(edge_info_slope_adjusted));
    float bias = 0.25; // Using the bias and then saturating nudges the values a bit
    float scale = depth_center * 0.011; // Weight the edges by their distance from the camera
    edge_info = clamp((1.0 + bias) - edge_info / scale, 0.0, 1.0); // Apply the bias and scale, and invert edge_info so that small values become large, and vice versa

    // Pack the edge info into the texture
    imageStore(depth_differences, pixel_coordinates, uvec4(packUnorm4x8(edge_info), 0u, 0u, 0u));

    return depth_center;
}

vec3 load_normal_view_space(vec2 uv_normals) {
    vec3 world_normal = textureLod(sampler2D(normals, point_clamp_sampler), uv_normals, 0.0).xyz;
    mat3 view_from_world = mat3(view.view_from_world[0].xyz, view.view_from_world[1].xyz, view.view_from_world[2].xyz);
    return view_from_world * world_normal;
}

vec3 reconstruct_view_space_position(float depth, vec2 uv) {
    vec2 clip_xy = vec2(uv.x * 2.0 - 1.0, 1.0 - 2.0 * uv.y);
    vec4 t = view.view_from_clip * vec4(clip_xy, depth, 1.0);
    return t.xyz / t.w;
}

vec3 load_and_reconstruct_view_space_position(vec2 uv, float sample_mip_level) {
    float depth = textureLod(sampler2D(preprocessed_depth, linear_clamp_sampler), uv, sample_mip_level).r;
    return reconstruct_view_space_position(depth, uv);
}

uint update_sectors(float min_horizon, float max_horizon, float samples_per_slice, uint bitmask) {
    uint start_horizon = uint(min_horizon * samples_per_slice);
    uint angle_horizon = uint(ceil((max_horizon - min_horizon) * samples_per_slice));
    // WGSL's insertBits clamps the range to the word; GLSL's is undefined
    // past it.
    int offset = int(min(start_horizon, 32u));
    int bits = int(min(angle_horizon, 32u - uint(offset)));
    return bitfieldInsert(bitmask, 0xFFFFFFFFu, offset, bits);
}

void process_sample(vec3 delta_position, vec3 view_vec, float sampling_direction, vec2 n, float samples_per_slice, inout uint bitmask) {
    vec3 delta_position_back_face = delta_position - view_vec * settings.thickness;

    vec2 front_back_horizon = vec2(
        fast_acos(dot(normalize(delta_position), view_vec)),
        fast_acos(dot(normalize(delta_position_back_face), view_vec)));

    front_back_horizon = clamp(fma(vec2(sampling_direction), -front_back_horizon * (1.0 / PI), n), 0.0, 1.0);
    front_back_horizon = sampling_direction >= 0.0 ? front_back_horizon.yx : front_back_horizon.xy;

    bitmask = update_sectors(front_back_horizon.x, front_back_horizon.y, samples_per_slice, bitmask);
}

void main() {
    float slice_count = float(constants::SLICE_COUNT);
    float samples_per_slice_side = float(constants::SAMPLES_PER_SLICE_SIDE);

    ivec2 pixel_coordinates = ivec2(gl_GlobalInvocationID.xy);
    vec2 uv = (vec2(pixel_coordinates) + 0.5) / view.viewport.zw;

    float pixel_depth = calculate_neighboring_depth_differences(pixel_coordinates);
    pixel_depth += 0.00001; // Avoid depth precision issues

    vec3 pixel_position = reconstruct_view_space_position(pixel_depth, uv);
    vec2 normals_size = vec2(textureSize(sampler2D(normals, point_clamp_sampler), 0));
    vec2 uv_normals = (vec2(pixel_coordinates) + 0.5 + view.viewport.xy) / normals_size;
    vec3 pixel_normal = load_normal_view_space(uv_normals);
    vec3 view_vec = normalize(-pixel_position);

    vec2 noise = load_noise(pixel_coordinates);
    float safe_radius = max(settings.radius, 0.0001);
    float sample_scale = (-0.5 * safe_radius * view.clip_from_view[0][0]) / pixel_position.z;

    float visibility = 0.0;
    uint occluded_sample_count = 0u;
    for (float slice_t = 0.0; slice_t < slice_count; slice_t += 1.0) {
        float slice = slice_t + noise.x;
        float phi = (PI / slice_count) * slice;
        vec2 omega = vec2(cos(phi), sin(phi));

        vec3 direction = vec3(omega.xy, 0.0);
        vec3 orthographic_direction = direction - (dot(direction, view_vec) * view_vec);
        vec3 axis = cross(direction, view_vec);
        vec3 projected_normal = pixel_normal - axis * dot(pixel_normal, axis);
        float projected_normal_length = length(projected_normal);

        float sign_norm = sign(dot(orthographic_direction, projected_normal));
        float cos_norm = clamp(dot(projected_normal, view_vec) / projected_normal_length, 0.0, 1.0);
        vec2 n = vec2((HALF_PI - sign_norm * fast_acos(cos_norm)) * (1.0 / PI));

        uint bitmask = 0u;

        vec2 sample_mul = vec2(omega.x, -omega.y) * sample_scale;
        for (float sample_t = 0.0; sample_t < samples_per_slice_side; sample_t += 1.0) {
            float sample_noise = (slice_t + sample_t * samples_per_slice_side) * 0.6180339887498948482;
            sample_noise = fract(noise.y + sample_noise);

            float s = (sample_t + sample_noise) / samples_per_slice_side;
            s *= s; // https://github.com/GameTechDev/XeGTAO#sample-distribution
            vec2 sample_offset = s * sample_mul;

            // * view.viewport.zw gets us from [0, 1] to [0, viewport_size],
            // which is needed for this to get the correct mip levels
            float sample_mip_level = clamp(log2(length(sample_offset * view.viewport.zw)) - 3.3, 0.0, 5.0); // https://github.com/GameTechDev/XeGTAO#memory-bandwidth-bottleneck
            vec3 sample_position_1 = load_and_reconstruct_view_space_position(uv + sample_offset, sample_mip_level);
            vec3 sample_position_2 = load_and_reconstruct_view_space_position(uv - sample_offset, sample_mip_level);

            vec3 sample_difference_1 = sample_position_1 - pixel_position;
            vec3 sample_difference_2 = sample_position_2 - pixel_position;

            process_sample(sample_difference_1, view_vec, -1.0, n, samples_per_slice_side * 2.0, bitmask);
            process_sample(sample_difference_2, view_vec, 1.0, n, samples_per_slice_side * 2.0, bitmask);
        }

        occluded_sample_count += uint(bitCount(bitmask));
    }

    visibility = 1.0 - float(occluded_sample_count) / (slice_count * 2.0 * samples_per_slice_side);

    visibility = clamp(visibility, 0.03, 1.0);

    imageStore(ambient_occlusion, pixel_coordinates, vec4(visibility, 0.0, 0.0, 0.0));
}
@end
@program ssao ssao_cs
