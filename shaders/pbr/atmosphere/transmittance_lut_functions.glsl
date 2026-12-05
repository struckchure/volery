// The transmittance LUT's per-texel math (Bevy 0.20.1's
// transmittance_lut.wesl), shared by the compute program
// (transmittance_lut) and the fragment program devices without compute run
// (transmittance_lut_raster, Volery D15), so both compute the same values.
import pbr::atmosphere::bruneton_functions::transmittance_lut_uv_to_r_mu;
import pbr::atmosphere::params::{AtmosphereParams, atmosphere_inner_radius, atmosphere_outer_radius, max_atmosphere_distance, get_local_r, MIDPOINT_RATIO};
import pbr::atmosphere::medium::{sample_density_lut, ABSORPTION_DENSITY, SCATTERING_DENSITY};

/// The optical depth from view height r to the top of the atmosphere at
/// zenith cosine mu.
vec3 ray_optical_depth(float r, float mu, uint sample_count) {
    float t_max = max_atmosphere_distance(r, mu);
    vec3 optical_depth = vec3(0.0);
    float prev_t = 0.0;
    for (uint i = 0u; i < sample_count; i++) {
        float t_i = t_max * (float(i) + MIDPOINT_RATIO) / float(sample_count);
        float dt = t_i - prev_t;
        prev_t = t_i;
        float r_i = get_local_r(r, mu, t_i);
        vec3 absorption = sample_density_lut(r_i, ABSORPTION_DENSITY);
        vec3 scattering = sample_density_lut(r_i, SCATTERING_DENSITY);
        optical_depth += (absorption + scattering) * dt;
    }
    return optical_depth;
}

/// The transmittance LUT texel at texel index idx.
vec4 transmittance_lut_texel(ivec2 idx) {
    vec2 uv = (vec2(idx) + 0.5) / atmosphere.lut_sizes.xy;
    vec2 r_mu = transmittance_lut_uv_to_r_mu(atmosphere_inner_radius(), atmosphere_outer_radius(), uv);
    vec3 optical_depth = ray_optical_depth(r_mu.x, r_mu.y, uint(atmosphere.samples_a.y));
    return vec4(exp(-optical_depth), 1.0);
}
