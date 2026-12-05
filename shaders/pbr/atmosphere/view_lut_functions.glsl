// The sky-view and aerial-view LUTs' per-texel math (Bevy 0.20.1's
// sky_view_lut.wesl and aerial_view_lut.wesl), shared by the compute
// programs (sky_view_lut, aerial_view_lut) and the fragment programs
// devices without compute run (*_lut_raster, Volery D15), so both compute
// the same values.
import pbr::atmosphere::params::{AtmosphereParams, get_view_position, max_atmosphere_distance, direction_atmosphere_to_world, sky_view_lut_uv_to_zenith_azimuth, zenith_azimuth_to_ray_dir, MIDPOINT_RATIO, MIN_EXTINCTION};
import pbr::atmosphere::medium::{sample_density_lut, ABSORPTION_DENSITY, SCATTERING_DENSITY};
import pbr::atmosphere::inscattering::{RaymarchResult, raymarch_atmosphere, sample_local_inscattering};

/// The sky-view LUT texel at texel index idx: the sky's inscattering by
/// zenith and azimuth in atmosphere space.
vec4 sky_view_lut_texel(ivec2 idx) {
    vec2 uv = vec2(idx) / atmosphere.view_lut_sizes.xy;
    vec3 cam_pos = get_view_position();
    float r = length(cam_pos);
    vec2 zenith_azimuth = sky_view_lut_uv_to_zenith_azimuth(r, uv);
    vec3 ray_dir_as = zenith_azimuth_to_ray_dir(zenith_azimuth.x, zenith_azimuth.y);
    vec3 ray_dir_ws = direction_atmosphere_to_world(ray_dir_as);
    float mu = dot(ray_dir_ws, normalize(cam_pos));
    float t_max = max_atmosphere_distance(r, mu);
    RaymarchResult result = raymarch_atmosphere(cam_pos, ray_dir_ws, t_max, atmosphere.samples_b.x, true);
    return vec4(result.inscattering, 1.0);
}

// aerial_view_march_slice raymarches aerial-view slice slice_i along
// ray_dir from world_pos, carrying the march (prev_t, the inscattering so
// far, the throughput) from the slices before it.
void aerial_view_march_slice(vec3 world_pos, vec3 ray_dir, uint slice_i, inout float prev_t, inout vec3 total_inscattering, inout vec3 throughput) {
    float t_max = atmosphere.samples_b.z;
    uint slices = uint(atmosphere.samples_a.x);
    uint samples = uint(atmosphere.samples_b.y);
    for (uint step_i = 0u; step_i < samples; step_i++) {
        float t_i = t_max * (float(slice_i) + ((float(step_i) + MIDPOINT_RATIO) / float(samples))) / float(slices);
        float dt = t_i - prev_t;
        prev_t = t_i;
        vec3 sample_pos = world_pos + ray_dir * t_i;
        float local_r = length(sample_pos);
        vec3 absorption = sample_density_lut(local_r, ABSORPTION_DENSITY);
        vec3 scattering = sample_density_lut(local_r, SCATTERING_DENSITY);
        vec3 extinction = absorption + scattering;
        vec3 sample_transmittance = exp(-extinction * dt);
        vec3 inscattering = sample_local_inscattering(scattering, ray_dir, sample_pos);
        // Analytical integration of the single-scattering term.
        vec3 s_int = (inscattering - inscattering * sample_transmittance) / max(extinction, MIN_EXTINCTION);
        total_inscattering += throughput * s_int;
        throughput *= sample_transmittance;
        if (all(lessThan(throughput, vec3(0.001)))) break;
    }
}

/// The aerial-view value stored for a slice: the inscattering so far in
/// log space, so slices interpolate exponential values linearly.
vec4 aerial_view_slice_value(vec3 total_inscattering) {
    return vec4(log(max(total_inscattering, vec3(1e-6))), 0.0);
}
