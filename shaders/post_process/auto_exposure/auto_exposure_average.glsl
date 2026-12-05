// Auto exposure without compute, second pass: see auto_exposure_histogram.glsl.

@vs auto_exposure_average_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;
void main() { fullscreen_vertex_shader(); }
@end

@fs auto_exposure_average_fs
import render::globals::Globals;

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

@image_sample_type tex_histogram unfilterable_float
@image_sample_type tex_compensation unfilterable_float
@image_sample_type tex_previous unfilterable_float
@sampler_type point_sampler nonfiltering
layout(binding = 2) uniform texture2D tex_histogram;
layout(binding = 3) uniform texture2D tex_compensation;
layout(binding = 4) uniform texture2D tex_previous;
layout(binding = 0) uniform sampler point_sampler;

layout(location = 0) out vec4 frag_color;

// Bevy's COMPUTE_AVERAGE, with the bins as floats (exact below 2^24).
void main() {
    float cumulative[64];
    float histogram_sum = 0.0;
    for (int i = 0; i < 64; i++) {
        histogram_sum += texelFetch(sampler2D(tex_histogram, point_sampler), ivec2(i, 0), 0).r;
        cumulative[i] = histogram_sum;
    }
    float first_index = floor(histogram_sum * settings.low_percent);
    float last_index = floor(histogram_sum * settings.high_percent);

    float count = 0.0;
    float sum = 0.0;
    for (int i = 1; i < 64; i++) {
        float bin_count = clamp(cumulative[i], first_index, last_index)
            - clamp(cumulative[i - 1], first_index, last_index);
        sum += bin_count * float(i);
        count += bin_count;
    }

    float avg_lum = settings.min_log_lum;
    if (count > 0.0) {
        avg_lum = sum / (count * 63.0) * settings.log_lum_range + settings.min_log_lum;
    }

    float u = (avg_lum - compensation_curve.min_log_lum) * compensation_curve.inv_log_lum_range;
    int texel = clamp(int(clamp(u, 0.0, 1.0) * 255.0), 0, 255);
    float target_exposure = texelFetch(sampler2D(tex_compensation, point_sampler), ivec2(texel, 0), 0).r
        * compensation_curve.compensation_range
        + compensation_curve.min_compensation
        - avg_lum;

    float exposure = texelFetch(sampler2D(tex_previous, point_sampler), ivec2(0, 0), 0).r;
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
    frag_color = vec4(exposure, 0.0, 0.0, 1.0);
}
@end

@program auto_exposure_average auto_exposure_average_vs auto_exposure_average_fs
