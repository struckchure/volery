// The atmosphere passes' parameters (Bevy's `atmosphere`, `settings`,
// `atmosphere_transforms` and the parts of `view` they read, from
// bevy_pbr/src/atmosphere/{types,bindings}.wesl, Bevy 0.20.1) in one
// uniform block (slot 3, every stage), with the position, mapping and
// transform helpers of functions.wesl that need no texture. sokol blocks
// hold floats, so Bevy's u32 sizes and counts are floats here.
import render::maths::{PI, HALF_PI, PI_2, fast_acos_4, ray_sphere_intersect};
import pbr::atmosphere::bruneton_functions::{distance_to_top_atmosphere_boundary, distance_to_bottom_atmosphere_boundary, ray_intersects_ground, clamp_to_surface};

layout(binding = 3) uniform AtmosphereParams {
    mat4 world_to_atmosphere;
    mat4 world_from_atmosphere;
    mat4 atmosphere_from_world;
    mat4 view_from_clip;
    mat4 world_from_view;
    vec4 view_position; // world position, exposure
    vec4 planet; // ground albedo, inner radius
    vec4 radii; // outer radius, light count, rendering method, sky max samples
    vec4 lut_sizes; // transmittance w, h; multiscattering w, h
    vec4 view_lut_sizes; // sky view w, h; aerial view w, h
    vec4 samples_a; // aerial view depth, transmittance samples, multiscattering dirs, multiscattering samples
    vec4 samples_b; // sky view samples, aerial view samples, aerial view max distance, -
} atmosphere;

/// 1 / π
const float FRAC_PI = 0.3183098862;
/// 1 / (2π)
const float FRAC_2_PI = 0.15915494309;
/// 1 / (4π)
const float FRAC_4_PI = 0.07957747154594767;
const vec3 MIN_EXTINCTION = vec3(1e-12);
// Where in a raymarch segment the single sample is taken (Bevy's 0.3,
// closer to the start, for the exponential falloff of the density).
const float MIDPOINT_RATIO = 0.3;

float atmosphere_inner_radius() { return atmosphere.planet.w; }
float atmosphere_outer_radius() { return atmosphere.radii.x; }

vec2 unit_to_sub_uvs(vec2 val, vec2 resolution) {
    return (val + 0.5 / resolution) * (resolution / (resolution + 1.0));
}

vec2 sub_uvs_to_unit(vec2 val, vec2 resolution) {
    return (val - 0.5 / resolution) * (resolution / (resolution - 1.0));
}

vec2 multiscattering_lut_r_mu_to_uv(float r, float mu) {
    float u = 0.5 + 0.5 * mu;
    float v = clamp((r - atmosphere_inner_radius()) / (atmosphere_outer_radius() - atmosphere_inner_radius()), 0.0, 1.0);
    return unit_to_sub_uvs(vec2(u, v), atmosphere.lut_sizes.zw);
}

vec2 multiscattering_lut_uv_to_r_mu(vec2 uv) {
    vec2 adj_uv = sub_uvs_to_unit(uv, atmosphere.lut_sizes.zw);
    float r = mix(atmosphere_inner_radius(), atmosphere_outer_radius(), adj_uv.y);
    float mu = adj_uv.x * 2.0 - 1.0;
    return vec2(r, mu);
}

vec2 sky_view_lut_r_mu_azimuth_to_uv(float r, float mu, float azimuth) {
    float inner = atmosphere_inner_radius();
    float u = (azimuth * FRAC_2_PI) + 0.5;
    float v_horizon = sqrt(r * r - inner * inner);
    float cos_beta = v_horizon / r;
    // fast_acos_4 for precision at small angles (no horizon artifacts).
    float beta = fast_acos_4(cos_beta);
    float horizon_zenith = PI - beta;
    float view_zenith = fast_acos_4(mu);
    // Compress texels towards the horizon, where detail matters most.
    float l = view_zenith - horizon_zenith;
    float v = 0.5 + 0.5 * sign(l) * sqrt(abs(l) / HALF_PI);
    return unit_to_sub_uvs(vec2(u, v), atmosphere.view_lut_sizes.xy);
}

vec2 sky_view_lut_uv_to_zenith_azimuth(float r, vec2 uv) {
    float inner = atmosphere_inner_radius();
    vec2 adj_uv = sub_uvs_to_unit(vec2(uv.x, 1.0 - uv.y), atmosphere.view_lut_sizes.xy);
    float azimuth = (adj_uv.x - 0.5) * PI_2;
    float v_horizon = sqrt(r * r - inner * inner);
    float cos_beta = v_horizon / r;
    float beta = fast_acos_4(cos_beta);
    float horizon_zenith = PI - beta;
    float t = abs(2.0 * (adj_uv.y - 0.5));
    float l = sign(adj_uv.y - 0.5) * HALF_PI * t * t;
    return vec2(horizon_zenith - l, azimuth);
}

float ndc_to_camera_dist(vec3 ndc) {
    vec4 view_pos = atmosphere.view_from_clip * vec4(ndc, 1.0);
    vec3 p_view = view_pos.xyz / view_pos.w;
    vec3 p_world = (atmosphere.world_from_view * vec4(p_view, 1.0)).xyz;
    vec3 p_atmo = (atmosphere.world_to_atmosphere * vec4(p_world, 1.0)).xyz;
    vec3 cam_atmo = (atmosphere.world_to_atmosphere * vec4(atmosphere.view_position.xyz, 1.0)).xyz;
    return length(p_atmo - cam_atmo);
}

float max_atmosphere_distance(float r, float mu) {
    float t_top = distance_to_top_atmosphere_boundary(atmosphere_outer_radius(), r, mu);
    float t_bottom = distance_to_bottom_atmosphere_boundary(atmosphere_inner_radius(), r, mu);
    return ray_intersects_ground(atmosphere_inner_radius(), r, mu) ? t_bottom : t_top;
}

/// The observer's position in the atmosphere.
vec3 get_view_position() {
    vec3 atmo_pos = (atmosphere.world_to_atmosphere * vec4(atmosphere.view_position.xyz, 1.0)).xyz;
    return clamp_to_surface(atmosphere_inner_radius(), atmo_pos);
}

/// The up vector at distance t along a ray from height r (the world is
/// assumed locally flat at the view).
vec3 get_local_up(float r, float t, vec3 ray_dir) {
    return normalize(vec3(0.0, r, 0.0) + t * ray_dir);
}

/// The radius at distance t along a ray from height r with zenith cosine mu.
float get_local_r(float r, float mu, float t) {
    return sqrt(t * t + 2.0 * r * mu * t + r * r);
}

vec2 atmosphere_uv_to_ndc(vec2 uv) {
    return uv * vec2(2.0, -2.0) + vec2(-1.0, 1.0);
}

vec3 direction_world_to_atmosphere(vec3 dir_ws) {
    return (atmosphere.atmosphere_from_world * vec4(dir_ws, 0.0)).xyz;
}

vec3 direction_atmosphere_to_world(vec3 dir_as) {
    return (atmosphere.world_from_atmosphere * vec4(dir_as, 0.0)).xyz;
}

/// A normalized world-space ray direction through a uv of the view, from
/// the near plane (the far plane of an infinite reverse projection is at
/// infinity).
vec3 uv_to_ray_direction(vec2 uv) {
    vec4 view_position_homogeneous = atmosphere.view_from_clip * vec4(atmosphere_uv_to_ndc(uv), 1.0, 1.0);
    vec3 view_ray_direction = view_position_homogeneous.xyz / view_position_homogeneous.w;
    return normalize((atmosphere.world_from_view * vec4(view_ray_direction, 0.0)).xyz);
}

vec3 zenith_azimuth_to_ray_dir(float zenith, float azimuth) {
    float sin_zenith = sin(zenith);
    float mu = cos(zenith);
    return vec3(sin(azimuth) * sin_zenith, mu, -cos(azimuth) * sin_zenith);
}
