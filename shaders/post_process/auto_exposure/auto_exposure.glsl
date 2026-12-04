// Port of bevy_post_process/src/auto_exposure/auto_exposure.wesl (Bevy
// 0.20.1). This shader computes an auto exposure value for the current
// frame, which is then used as an exposure correction in the tonemapping
// shader. The auto exposure value is computed in two passes:
// * COMPUTE_HISTOGRAM calculates a histogram of the luminance values in
//   the scene, taking into account the metering mask texture: a grayscale
//   texture that defines the areas of the screen that should be given more
//   weight when calculating the average luminance value.
// * COMPUTE_AVERAGE calculates the average luminance value of the scene,
//   taking into account the low_percent and high_percent settings: the
//   percentage of the histogram excluded when calculating the average.
// The target exposure is finally used to smoothly adjust the exposure
// value over time.
//
// Volery: Bevy's two entry points are the defs COMPUTE_HISTOGRAM and
// COMPUTE_AVERAGE of one program. Bevy adds the exposure to the view's
// colour grading in its view storage buffer; Volery's view is a uniform
// block filled on the CPU, so the exposure stays in the state buffer and
// the tonemapping pass adds it (AUTO_EXPOSURE in
// core_pipeline::tonemapping_frag). The compensation curve is a 256x1 2D
// texture (sokol has no 1D textures). Storage buffers hold one flexible
// array of a struct (sokol's rule). Bindings: settings in uniform block 0,
// the globals in block 1, the curve's extents in block 2; the colour,
// mask and curve textures in views 0-2 with sampler 0, the histogram and
// the state in views 3 and 4.
@cs auto_exposure_cs
import render::globals::Globals;

@if(COMPUTE_HISTOGRAM) {
layout(local_size_x = 16, local_size_y = 16, local_size_z = 1) in;
}
// Bevy's compute_average runs one invocation; sokol's Metal backend needs
// a multiple of 32 threads per group, so 32 run and the first does the work.
@if(!COMPUTE_HISTOGRAM) {
layout(local_size_x = 32, local_size_y = 1, local_size_z = 1) in;
}

// Constant to convert RGB to luminance, taken from Real Time Rendering,
// Vol 4 pg. 278, 4th edition.
const vec3 RGB_TO_LUM = vec3(0.2125, 0.7154, 0.0721);

layout(binding = 0) uniform AutoExposure {
    float min_log_lum;
    float inv_log_lum_range;
    float log_lum_range;
    float low_percent;
    float high_percent;
    float speed_up;
    float speed_down;
    float exponential_transition_distance;
} settings;

layout(binding = 2) uniform CompensationCurve {
    float min_log_lum;
    float inv_log_lum_range;
    float min_compensation;
    float compensation_range;
} compensation_curve;

@image_sample_type tex_color unfilterable_float
@image_sample_type tex_mask unfilterable_float
@image_sample_type tex_compensation unfilterable_float
@sampler_type point_sampler nonfiltering
layout(binding = 0) uniform texture2D tex_color;
layout(binding = 1) uniform texture2D tex_mask;
layout(binding = 2) uniform texture2D tex_compensation;
layout(binding = 0) uniform sampler point_sampler;

struct HistogramBin {
    uint count;
};
layout(binding = 3) buffer Histogram {
    HistogramBin histogram[];
};

struct AutoExposureState {
    float exposure;
};
layout(binding = 4) buffer AutoExposureStateBuffer {
    AutoExposureState state[];
};

shared uint histogram_shared[64];

// For a given color, return the histogram bin index.
uint color_to_bin(vec3 hdr) {
    // Convert color to luminance
    float lum = dot(hdr, RGB_TO_LUM);

    if (lum < exp2(settings.min_log_lum)) {
        return 0u;
    }

    // Calculate the log_2 luminance and express it as a value in [0.0, 1.0]
    // where 0.0 represents the minimum luminance, and 1.0 represents the max.
    float log_lum = clamp((log2(lum) - settings.min_log_lum) * settings.inv_log_lum_range, 0.0, 1.0);

    // Map [0, 1] to [1, 63]. The zeroth bin is handled by the epsilon check above.
    return uint(log_lum * 62.0 + 1.0);
}

// Read the metering mask at the given UV coordinates, returning a weight
// for the histogram.
//
// Since the histogram is summed in the compute_average step, there is a
// limit to the amount of distinct values that can be represented. When
// using the chosen value of 16, the maximum amount of pixels that can be
// weighted and summed is 2^32 / 16 = 16384^2.
uint metering_weight(vec2 coords) {
    ivec2 pos = ivec2(coords * vec2(textureSize(sampler2D(tex_mask, point_sampler), 0)));
    float mask = texelFetch(sampler2D(tex_mask, point_sampler), pos, 0).r;
    return uint(mask * 16.0);
}

void main() {
@if(COMPUTE_HISTOGRAM) {
    uint local_invocation_index = gl_LocalInvocationIndex;
    uvec3 global_invocation_id = gl_GlobalInvocationID;

    // Clear the workgroup shared histogram
    if (local_invocation_index < 64u) {
        histogram_shared[local_invocation_index] = 0u;
    }

    // Wait for all workgroup threads to clear the shared histogram
    memoryBarrierShared();
    barrier();

    uvec2 dim = uvec2(textureSize(sampler2D(tex_color, point_sampler), 0));
    vec2 uv = vec2(global_invocation_id.xy) / vec2(dim);

    if (global_invocation_id.x < dim.x && global_invocation_id.y < dim.y) {
        vec3 col = texelFetch(sampler2D(tex_color, point_sampler), ivec2(global_invocation_id.xy), 0).rgb;
        uint index = color_to_bin(col);
        uint weight = metering_weight(uv);

        // Increment the shared histogram bin by the weight obtained from the metering mask
        atomicAdd(histogram_shared[index], weight);
    }

    // Wait for all workgroup threads to finish updating the workgroup histogram
    memoryBarrierShared();
    barrier();

    // Accumulate the workgroup histogram into the global histogram.
    // Note that the global histogram was not cleared at the beginning,
    // as it will be cleared in compute_average. Volery: only the first 64
    // invocations have a bin (Bevy indexes past the array and relies on
    // WGSL's bounds clamping).
    if (local_invocation_index < 64u) {
        uint histogram_value = histogram_shared[local_invocation_index];
        atomicAdd(histogram[local_invocation_index].count, histogram_value);
    }
}
@if(COMPUTE_AVERAGE) {
    if (gl_LocalInvocationIndex != 0u) {
        return;
    }
    uint histogram_sum = 0u;

    // Calculate the cumulative histogram and clear the histogram bins.
    // Each bin in the cumulative histogram contains the sum of all bins up
    // to that point. This way we can quickly exclude the portion of lowest
    // and highest samples as required by the low_percent and high_percent
    // settings.
    for (uint i = 0u; i < 64u; i += 1u) {
        histogram_sum += histogram[i].count;
        histogram_shared[i] = histogram_sum;

        // Clear the histogram bin for the next frame
        histogram[i].count = 0u;
    }

    uint first_index = uint(float(histogram_sum) * settings.low_percent);
    uint last_index = uint(float(histogram_sum) * settings.high_percent);

    uint count = 0u;
    float sum = 0.0;
    for (uint i = 1u; i < 64u; i += 1u) {
        // The number of pixels in the bin. The histogram values are clamped
        // to first_index and last_index to exclude the lowest and highest
        // samples.
        uint bin_count = clamp(histogram_shared[i], first_index, last_index)
            - clamp(histogram_shared[i - 1u], first_index, last_index);

        sum += float(bin_count) * float(i);
        count += bin_count;
    }

    float avg_lum = settings.min_log_lum;

    if (count > 0u) {
        // The average luminance of the included histogram samples.
        avg_lum = sum / (float(count) * 63.0) * settings.log_lum_range + settings.min_log_lum;
    }

    // The position in the compensation curve texture to sample for avg_lum.
    float u = (avg_lum - compensation_curve.min_log_lum) * compensation_curve.inv_log_lum_range;

    // The target exposure is the negative of the average log luminance.
    // The compensation value is added to the target exposure to adjust the
    // exposure for artistic purposes. Volery: the texel index is clamped,
    // as the default flat curve has an infinite inverse range.
    int texel = clamp(int(clamp(u, 0.0, 1.0) * 255.0), 0, 255);
    float target_exposure = texelFetch(sampler2D(tex_compensation, point_sampler), ivec2(texel, 0), 0).r
        * compensation_curve.compensation_range
        + compensation_curve.min_compensation
        - avg_lum;

    // Smoothly adjust the `exposure` towards the `target_exposure`
    float exposure = state[0].exposure;
    float delta = target_exposure - exposure;
    if (target_exposure > exposure) {
        float speed_down = settings.speed_down * globals.delta_time;
        float exp_down = speed_down / settings.exponential_transition_distance;
        exposure = exposure + min(speed_down, delta * exp_down);
    } else {
        float speed_up = settings.speed_up * globals.delta_time;
        float exp_up = speed_up / settings.exponential_transition_distance;
        exposure = exposure + max(-speed_up, delta * exp_up);
    }
    state[0].exposure = exposure;
}
}
@end

@program auto_exposure auto_exposure_cs
