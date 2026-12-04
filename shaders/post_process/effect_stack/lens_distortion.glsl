// Port of bevy_post_process/src/effect_stack/lens_distortion.wesl (Bevy
// 0.20.1): the lens distortion postprocessing effect. Settings in uniform
// block 2.

// See `post_process.LensDistortion` for these fields.
layout(binding = 2) uniform LensDistortionSettings {
    float intensity;
    float scale;
    vec2 multiplier;
    vec2 center;
    float edge_curvature;
    int unused;
} lens_distortion_settings;

const float LENS_VISUAL_THRESHOLD = 1e-4;
const float LENS_MATH_EPSILON = 1e-6;

vec2 lens_distortion(vec2 uv) {
    float intensity = lens_distortion_settings.intensity;
    if (abs(intensity) < LENS_VISUAL_THRESHOLD) {
        return uv;
    }
    vec2 multiplier = lens_distortion_settings.multiplier;
    vec2 center = lens_distortion_settings.center;

    vec2 uv_centered = uv - center;
    // Prevent division by zero.
    float radius = max(length(uv_centered), LENS_MATH_EPSILON);

    vec2 direction = uv_centered / radius;
    float adjust = dot(abs(direction), multiplier);

    // Maintains the correlation between k2 and k1, while ensuring the sign of k2
    // is determined solely by `edge_curvature` rather than being influenced by intensity.
    float k1 = intensity * adjust;
    float k2 = k1 * intensity * lens_distortion_settings.edge_curvature;

    float r2 = radius * radius;
    float r_distorted = radius * (1.0 + (k1 + k2 * r2) * r2);

    vec2 uv_distorted = direction * r_distorted + center;

    // Compensates for the distortion pushing pixels outside the [0,1] UV bounds.
    vec2 uv_scaled = (uv_distorted - center) / lens_distortion_settings.scale + center;

    // Discard out-of-bounds pixels to prevent edge bleeding artifacts.
    return clamp(uv_scaled, vec2(0.0), vec2(1.0));
}
