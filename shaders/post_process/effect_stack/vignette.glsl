// Port of bevy_post_process/src/effect_stack/vignette.wesl (Bevy 0.20.1):
// the vignette postprocessing effect. Settings in uniform block 1.

import post_process::effect_stack::chromatic_aberration::{source_texture, common_sampler};

// See `post_process.Vignette` for these fields.
layout(binding = 1) uniform VignetteSettings {
    float intensity;
    float radius;
    float smoothness;
    float roundness;
    vec2 center;
    float edge_compensation;
    int unused;
    vec4 color;
} vignette_settings;

const float VIGNETTE_VISUAL_THRESHOLD = 1e-4;

vec3 vignette(vec2 uv, vec3 color) {
    float intensity = vignette_settings.intensity;
    if (intensity < VIGNETTE_VISUAL_THRESHOLD) {
        return color;
    }
    float radius = vignette_settings.radius;
    float smoothness = vignette_settings.smoothness;
    float roundness = vignette_settings.roundness;
    float edge_comp = vignette_settings.edge_compensation;

    // Get the screen resolution.
    vec2 resolution = vec2(textureSize(sampler2D(source_texture, common_sampler), 0));
    float screen_aspect = resolution.x / resolution.y;

    // Calculate the aspect ratio.
    //
    // We divide by the smallest dimension to normalize the scale.
    // This will be used later to force the vignette to be circular, not oval.
    vec2 aspect_ratio = resolution / min(resolution.x, resolution.y);

    // Center the UV coordinates at (0,0).
    vec2 centered_uv = uv - 0.5;

    // Calculate the normalized offset from the center.
    //
    // (vignette_settings.center - 0.5) maps the 0.0-1.0 input to -0.5-0.5.
    // Multiplying by (1.0, y/x) compensates for the screen's aspect ratio.
    // This ensures that a movement of 0.1 looks the same distance horizontally and vertically.
    vec2 offset = (vignette_settings.center - 0.5) * vec2(1.0, resolution.y / resolution.x);

    vec2 uv_from_center = centered_uv - offset;
    vec2 scale_vec = aspect_ratio * vec2(1.0, 1.0 / roundness);

    // Apply edge compensation to make the vignette fit the screen better.
    if (screen_aspect >= 1.0) {
        float compensation_factor = mix(1.0, 1.0 / screen_aspect, edge_comp);
        scale_vec.x *= compensation_factor;
    } else {
        float compensation_factor = mix(1.0, screen_aspect, edge_comp);
        scale_vec.y *= compensation_factor;
    }

    vec2 final_uv = uv_from_center * scale_vec;

    // Calculate distance from center.
    float dist = length(final_uv) * (1.0 / radius);
    float base_curve = 1.0 - (dist * dist);
    float clamped_factor = clamp(base_curve, 0.0, 1.0);
    float factor = pow(clamped_factor, smoothness);

    // Blend the original color with the vignette color.
    return mix(color, vignette_settings.color.rgb, (1.0 - factor) * intensity);
}
