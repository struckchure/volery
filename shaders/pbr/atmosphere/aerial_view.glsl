// The aerial-view LUT (view 7, linear sampler 2): Bevy's
// `sample_aerial_view_lut`. Bevy's LUT is a 3D storage texture; sokol's
// storage views cover one depth slice on D3D11 and GL, so Volery's is a 2D
// atlas of the slices stacked vertically (slice i in rows i*h .. (i+1)*h),
// and the lookup interpolates between two slices itself.
import pbr::atmosphere::params::AtmosphereParams;
import pbr::atmosphere::transmittance::atmosphere_lut_sampler;

layout(binding = 7) uniform texture2D aerial_view_lut;

vec3 aerial_view_atlas(vec2 uv, float slice) {
    float h = atmosphere.view_lut_sizes.w;
    float slices = atmosphere.samples_a.x;
    float y = clamp(uv.y * h, 0.5, h - 0.5);
    return textureLod(sampler2D(aerial_view_lut, atmosphere_lut_sampler),
        vec2(uv.x, (y + slice * h) / (h * slices)), 0.0).rgb;
}

/// The inscattered light along the camera ray to distance t.
vec3 sample_aerial_view_lut(vec2 uv, float t) {
    float t_max = atmosphere.samples_b.z;
    float num_slices = atmosphere.samples_a.x;
    // Each texel holds the integral over its whole slice: offset by half a
    // slice (Bevy's w coordinate).
    float w = clamp(t / t_max - 0.5 / num_slices, 0.0, 1.0);
    // The 3D texture's linear filter between slice centres.
    float s = clamp(w * num_slices - 0.5, 0.0, num_slices - 1.0);
    float s0 = floor(s);
    float s1 = min(s0 + 1.0, num_slices - 1.0);
    vec3 log_inscattering = mix(aerial_view_atlas(uv, s0), aerial_view_atlas(uv, s1), s - s0);
    // Fade over the first slice towards zero at the camera.
    float t_slice = t_max / num_slices;
    float fade = clamp(t / t_slice, 0.0, 1.0);
    // Back from log space.
    return exp(log_inscattering) * fade;
}
