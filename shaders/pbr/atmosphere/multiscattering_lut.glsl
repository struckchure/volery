// Port of bevy_pbr/src/atmosphere/multiscattering_lut.wesl (Bevy 0.20.1):
// Hillaire's multiple-scattering transfer, 64 directions per texel summed
// in workgroup memory (one workgroup a texel). Output in storage view 9.
@cs atmosphere_multiscattering_lut_cs
import render::maths::{PI, PI_2};
import pbr::atmosphere::bruneton_functions::ray_intersects_ground;
import pbr::atmosphere::params::{AtmosphereParams, atmosphere_inner_radius, multiscattering_lut_uv_to_r_mu, max_atmosphere_distance, get_local_r, get_local_up, FRAC_4_PI, MIN_EXTINCTION};
import pbr::atmosphere::medium::{sample_density_lut, ABSORPTION_DENSITY, SCATTERING_DENSITY};
import pbr::atmosphere::transmittance::sample_transmittance_lut;

layout(local_size_x = 1, local_size_y = 1, local_size_z = 64) in;
layout(binding = 9, rgba16f) uniform writeonly image2D multiscattering_lut_out;

const vec2 PHI_2 = vec2(1.3247179572447460259609088, 1.7548776662466927600495087);

shared vec3 multi_scat_shared_mem[64];
shared vec3 l_shared_mem[64];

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

void main() {
    uvec3 global_id = gl_GlobalInvocationID;
    vec2 uv = (vec2(global_id.xy) + 0.5) / atmosphere.lut_sizes.zw;
    vec2 r_mu = multiscattering_lut_uv_to_r_mu(uv);
    vec3 light_dir = normalize(vec3(0.0, r_mu.y, -1.0));
    vec3 ray_dir = uv_to_sphere(s2_sequence(global_id.z));
    vec3 l_2, f_ms;
    sample_multiscattering_dir(r_mu.x, ray_dir, light_dir, l_2, f_ms);
    float sample_weight = 4.0 * PI / 64.0;
    multi_scat_shared_mem[global_id.z] = f_ms * sample_weight;
    l_shared_mem[global_id.z] = l_2 * sample_weight;
    barrier();
    for (uint step_size = 32u; step_size > 0u; step_size >>= 1u) {
        if (global_id.z < step_size) {
            multi_scat_shared_mem[global_id.z] += multi_scat_shared_mem[global_id.z + step_size];
            l_shared_mem[global_id.z] += l_shared_mem[global_id.z + step_size];
        }
        barrier();
    }
    if (global_id.z > 0u) return;
    vec3 sum_f_ms = multi_scat_shared_mem[0] * FRAC_4_PI;
    vec3 sum_l_2 = l_shared_mem[0] * FRAC_4_PI;
    vec3 psi_ms = sum_l_2 / (1.0 - sum_f_ms);
    imageStore(multiscattering_lut_out, ivec2(global_id.xy), vec4(psi_ms, 1.0));
}
@end
@program atmosphere_multiscattering_lut atmosphere_multiscattering_lut_cs
