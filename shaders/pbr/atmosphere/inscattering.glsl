// Single and multiple scattering along a ray (Bevy's
// `sample_local_inscattering`, `get_raymarch_segment` and
// `raymarch_atmosphere`, atmosphere/functions.wesl, Bevy 0.20.1), with the
// multiscattering LUT (view 5, linear sampler 2).
import render::maths::{PI, ray_sphere_intersect};
import pbr::atmosphere::bruneton_functions::ray_intersects_ground;
import pbr::atmosphere::params::{AtmosphereParams, atmosphere_inner_radius, atmosphere_outer_radius, multiscattering_lut_r_mu_to_uv, MIDPOINT_RATIO, MIN_EXTINCTION};
import pbr::atmosphere::medium::{sample_density_lut, sample_scattering_lut, ABSORPTION_DENSITY, SCATTERING_DENSITY};
import pbr::atmosphere::transmittance::{sample_transmittance_lut, atmosphere_lut_sampler};
import pbr::atmosphere::lights::{AtmosphereLight, atmosphere_light_count, atmosphere_directional_light};

layout(binding = 5) uniform texture2D multiscattering_lut;

vec3 sample_multiscattering_lut(float r, float mu) {
    vec2 uv = multiscattering_lut_r_mu_to_uv(r, mu);
    return textureLod(sampler2D(multiscattering_lut, atmosphere_lut_sampler), uv, 0.0).rgb;
}

/// L_scat (equation 3 of Hillaire's paper): the single-order scattering
/// towards the view at one point, plus the multiscattering term.
vec3 sample_local_inscattering(vec3 local_scattering, vec3 ray_dir, vec3 world_pos) {
    float local_r = length(world_pos);
    vec3 local_up = normalize(world_pos);
    vec3 inscattering = vec3(0.0);
    int count = atmosphere_light_count();
    for (int i = 0; i < count; i++) {
        AtmosphereLight light;
        if (!atmosphere_directional_light(i, light)) continue;
        float mu_light = dot(light.direction_to_light, local_up);
        // -(L . V) == (L . -V); -V is the ray direction.
        float neg_LdotV = dot(light.direction_to_light, ray_dir);
        vec3 transmittance_to_light = sample_transmittance_lut(local_r, mu_light);
        vec3 shadow_factor = transmittance_to_light * (ray_intersects_ground(atmosphere_inner_radius(), local_r, mu_light) ? 0.0 : 1.0);
        vec3 scattering_coeff = sample_scattering_lut(local_r, neg_LdotV);
        vec3 scattering_factor = shadow_factor * scattering_coeff;
        vec3 psi_ms = sample_multiscattering_lut(local_r, mu_light);
        vec3 multiscattering_factor = psi_ms * local_scattering;
        inscattering += light.color * (scattering_factor + multiscattering_factor);
    }
    return inscattering;
}

// get_raymarch_segment returns the start and end distances of the part of
// a ray inside the atmosphere (0, 0 when it misses).
vec2 get_raymarch_segment(float r, float mu) {
    float inner = atmosphere_inner_radius();
    vec2 atmosphere_intersections = ray_sphere_intersect(r, mu, atmosphere_outer_radius());
    vec2 ground_intersections = ray_sphere_intersect(r, mu, inner);
    bool ground = ray_intersects_ground(inner, r, mu);
    if (r < inner) {
        // Inside the planet: from the bottom of the atmosphere.
        return vec2(ground_intersections.y, atmosphere_intersections.y);
    } else if (r < atmosphere_outer_radius()) {
        return vec2(0.0, ground ? ground_intersections.x : atmosphere_intersections.y);
    }
    // Outside the atmosphere.
    if (atmosphere_intersections.x < 0.0) return vec2(0.0);
    return vec2(atmosphere_intersections.x, ground ? ground_intersections.x : atmosphere_intersections.y);
}

struct RaymarchResult {
    vec3 inscattering;
    vec3 transmittance;
};

RaymarchResult raymarch_atmosphere(vec3 pos, vec3 ray_dir, float t_max, float max_samples, bool ground) {
    float r = length(pos);
    vec3 up = normalize(pos);
    float mu = dot(ray_dir, up);
    // Fewer samples close to the scene.
    float sample_count = mix(1.0, max_samples, clamp(t_max * 0.01, 0.0, 1.0));
    vec2 segment = get_raymarch_segment(r, mu);
    float t_start = segment.x;
    float t_end = min(segment.y, t_max);
    float t_total = t_end - t_start;
    RaymarchResult result;
    result.inscattering = vec3(0.0);
    result.transmittance = vec3(1.0);
    if (t_total <= 0.0) return result;
    float prev_t = t_start;
    vec3 optical_depth = vec3(0.0);
    for (float s = 0.0; s < sample_count; s += 1.0) {
        float t_i = t_start + t_total * (s + MIDPOINT_RATIO) / sample_count;
        float dt_i = t_i - prev_t;
        prev_t = t_i;
        vec3 sample_pos = pos + ray_dir * t_i;
        float local_r = length(sample_pos);
        vec3 absorption = sample_density_lut(local_r, ABSORPTION_DENSITY);
        vec3 scattering = sample_density_lut(local_r, SCATTERING_DENSITY);
        vec3 extinction = absorption + scattering;
        vec3 sample_optical_depth = extinction * dt_i;
        optical_depth += sample_optical_depth;
        vec3 sample_transmittance = exp(-sample_optical_depth);
        vec3 inscattering = sample_local_inscattering(scattering, ray_dir, sample_pos);
        vec3 s_int = (inscattering - inscattering * sample_transmittance) / max(extinction, MIN_EXTINCTION);
        result.inscattering += result.transmittance * s_int;
        result.transmittance *= sample_transmittance;
        if (all(lessThan(result.transmittance, vec3(0.001)))) break;
    }
    // The light the planet's ground reflects.
    if (ground && ray_intersects_ground(atmosphere_inner_radius(), r, mu)) {
        int count = atmosphere_light_count();
        for (int i = 0; i < count; i++) {
            AtmosphereLight light;
            if (!atmosphere_directional_light(i, light)) continue;
            vec3 transmittance_to_ground = exp(-optical_depth);
            vec3 sphere_normal = normalize(pos + ray_dir * t_end);
            float mu_light = dot(light.direction_to_light, sphere_normal);
            vec3 transmittance_to_light = sample_transmittance_lut(0.0, mu_light);
            vec3 light_luminance = transmittance_to_light * max(mu_light, 0.0) * light.color;
            // Normalized Lambert BRDF.
            vec3 ground_luminance = transmittance_to_ground * atmosphere.planet.rgb / PI;
            result.inscattering += ground_luminance * light_luminance;
        }
    }
    return result;
}
