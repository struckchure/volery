// The multiscattering LUT's per-direction math (Bevy 0.20.1's
// multiscattering_lut.wesl), shared by the compute program
// (multiscattering_lut, one invocation a direction) and the fragment
// program devices without compute run (multiscattering_lut_raster, Volery
// D15, every direction in one fragment), so both compute the same values.
import render::maths::{PI, PI_2};
import pbr::atmosphere::bruneton_functions::ray_intersects_ground;
import pbr::atmosphere::params::{AtmosphereParams, atmosphere_inner_radius, multiscattering_lut_uv_to_r_mu, max_atmosphere_distance, get_local_r, get_local_up, FRAC_4_PI, MIN_EXTINCTION};
import pbr::atmosphere::medium::{sample_density_lut, ABSORPTION_DENSITY, SCATTERING_DENSITY};
import pbr::atmosphere::transmittance::sample_transmittance_lut;

const vec2 PHI_2 = vec2(1.3247179572447460259609088, 1.7548776662466927600495087);

vec2 s2_sequence(uint n) {
    return fract(0.5 + float(n) * PHI_2);
}

vec3 uv_to_sphere(vec2 uv) {
    float phi = PI_2 * uv.y;
    float sin_lambda = 2.0 * uv.x - 1.0;
    float cos_lambda = sqrt(1.0 - sin_lambda * sin_lambda);
    return vec3(cos_lambda * cos(phi), cos_lambda * sin(phi), sin_lambda);
}

// sample_multiscattering_dir returns l_2 (second-order light) and f_ms
// (the transfer factor) along one direction.
void sample_multiscattering_dir(float r, vec3 ray_dir, vec3 light_dir, out vec3 l_2, out vec3 f_ms) {
    float inner = atmosphere_inner_radius();
    float mu_view = ray_dir.y;
    float t_max = max_atmosphere_distance(r, mu_view);
    uint samples = uint(atmosphere.samples_a.w);
    float dt = t_max / float(samples);
    vec3 optical_depth = vec3(0.0);
    l_2 = vec3(0.0);
    f_ms = vec3(0.0);
    vec3 throughput = vec3(1.0);
    for (uint i = 0u; i < samples; i++) {
        float t_i = dt * (float(i) + 0.5);
        float local_r = get_local_r(r, mu_view, t_i);
        vec3 local_up = get_local_up(r, t_i, ray_dir);
        vec3 absorption = sample_density_lut(local_r, ABSORPTION_DENSITY);
        vec3 scattering = sample_density_lut(local_r, SCATTERING_DENSITY);
        vec3 extinction = absorption + scattering;
        vec3 sample_optical_depth = extinction * dt;
        vec3 sample_transmittance = exp(-sample_optical_depth);
        optical_depth += sample_optical_depth;
        vec3 ms = scattering;
        vec3 ms_int = (ms - ms * sample_transmittance) / max(extinction, MIN_EXTINCTION);
        f_ms += throughput * ms_int;
        float mu_light = dot(light_dir, local_up);
        vec3 transmittance_to_light = sample_transmittance_lut(local_r, mu_light);
        vec3 shadow_factor = transmittance_to_light * (ray_intersects_ground(inner, local_r, mu_light) ? 0.0 : 1.0);
        vec3 s = scattering * shadow_factor * FRAC_4_PI;
        vec3 s_int = (s - s * sample_transmittance) / max(extinction, MIN_EXTINCTION);
        l_2 += throughput * s_int;
        throughput *= sample_transmittance;
        if (all(lessThan(throughput, vec3(0.001)))) break;
    }
    if (ray_intersects_ground(inner, r, mu_view)) {
        vec3 transmittance_to_ground = exp(-optical_depth);
        vec3 local_up = get_local_up(r, t_max, ray_dir);
        float mu_light = dot(light_dir, local_up);
        vec3 transmittance_to_light = sample_transmittance_lut(0.0, mu_light);
        l_2 += transmittance_to_light * transmittance_to_ground * max(mu_light, 0.0) * atmosphere.planet.rgb;
    }
}

// multiscattering_direction samples direction `dir` (0-63) of texel idx
// and returns its weighted f_ms and l_2.
void multiscattering_direction(ivec2 idx, uint dir, out vec3 f_ms_weighted, out vec3 l_2_weighted) {
    vec2 uv = (vec2(idx) + 0.5) / atmosphere.lut_sizes.zw;
    vec2 r_mu = multiscattering_lut_uv_to_r_mu(uv);
    vec3 light_dir = normalize(vec3(0.0, r_mu.y, -1.0));
    vec3 ray_dir = uv_to_sphere(s2_sequence(dir));
    vec3 l_2, f_ms;
    sample_multiscattering_dir(r_mu.x, ray_dir, light_dir, l_2, f_ms);
    float sample_weight = 4.0 * PI / 64.0;
    f_ms_weighted = f_ms * sample_weight;
    l_2_weighted = l_2 * sample_weight;
}

// multiscattering_psi is Hillaire's psi_ms from the 64 directions' summed
// f_ms and l_2.
vec3 multiscattering_psi(vec3 sum_f_ms_weighted, vec3 sum_l_2_weighted) {
    vec3 sum_f_ms = sum_f_ms_weighted * FRAC_4_PI;
    vec3 sum_l_2 = sum_l_2_weighted * FRAC_4_PI;
    return sum_l_2 / (1.0 - sum_f_ms);
}
