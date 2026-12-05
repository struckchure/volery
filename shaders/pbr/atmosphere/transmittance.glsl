// The transmittance LUT (view 4, linear sampler 2) and its lookups (Bevy's
// `sample_transmittance_lut`, `sample_transmittance_lut_segment`).
import pbr::atmosphere::bruneton_functions::{transmittance_lut_r_mu_to_uv, ray_intersects_ground};
import pbr::atmosphere::params::{AtmosphereParams, atmosphere_inner_radius, atmosphere_outer_radius, get_local_r};

layout(binding = 4) uniform texture2D transmittance_lut;
layout(binding = 2) uniform sampler atmosphere_lut_sampler;

vec3 sample_transmittance_lut(float r, float mu) {
    vec2 uv = transmittance_lut_r_mu_to_uv(atmosphere_inner_radius(), atmosphere_outer_radius(), r, mu);
    return textureLod(sampler2D(transmittance_lut, atmosphere_lut_sampler), uv, 0.0).rgb;
}

vec3 sample_transmittance_lut_segment(float r, float mu, float t) {
    float r_t = get_local_r(r, mu, t);
    float mu_t = clamp((r * mu + t) / r_t, -1.0, 1.0);
    if (ray_intersects_ground(atmosphere_inner_radius(), r, mu))
        return min(sample_transmittance_lut(r_t, -mu_t) / sample_transmittance_lut(r, -mu), vec3(1.0));
    return min(sample_transmittance_lut(r, mu) / sample_transmittance_lut(r_t, mu_t), vec3(1.0));
}
