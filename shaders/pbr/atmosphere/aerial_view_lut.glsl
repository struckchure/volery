// Port of bevy_pbr/src/atmosphere/aerial_view_lut.wesl (Bevy 0.20.1): the
// inscattering from the view to each distance slice, in log space, for
// aerial perspective. Output in storage view 9, a 2D atlas of the slices
// (see pbr::atmosphere::aerial_view).
@cs atmosphere_aerial_view_lut_cs
import pbr::atmosphere::params::{AtmosphereParams, uv_to_ray_direction, get_view_position, MIDPOINT_RATIO, MIN_EXTINCTION};
import pbr::atmosphere::medium::{sample_density_lut, ABSORPTION_DENSITY, SCATTERING_DENSITY};
import pbr::atmosphere::inscattering::sample_local_inscattering;

layout(local_size_x = 16, local_size_y = 16, local_size_z = 1) in;
layout(binding = 9, rgba16f) uniform writeonly image2D aerial_view_lut_out;

void main() {
    ivec2 idx = ivec2(gl_GlobalInvocationID.xy);
    vec2 size = atmosphere.view_lut_sizes.zw;
    if (idx.x >= int(size.x) || idx.y >= int(size.y)) return;
    vec2 uv = (vec2(idx) + 0.5) / size;
    vec3 ray_dir = uv_to_ray_direction(uv);
    vec3 world_pos = get_view_position();
    float t_max = atmosphere.samples_b.z;
    uint slices = uint(atmosphere.samples_a.x);
    uint samples = uint(atmosphere.samples_b.y);
    float prev_t = 0.0;
    vec3 total_inscattering = vec3(0.0);
    vec3 throughput = vec3(1.0);
    for (uint slice_i = 0u; slice_i < slices; slice_i++) {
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
        // Log space, so slices interpolate exponential values linearly.
        vec3 log_inscattering = log(max(total_inscattering, vec3(1e-6)));
        imageStore(aerial_view_lut_out, ivec2(idx.x, idx.y + int(slice_i) * int(size.y)), vec4(log_inscattering, 0.0));
    }
}
@end
@program atmosphere_aerial_view_lut atmosphere_aerial_view_lut_cs
