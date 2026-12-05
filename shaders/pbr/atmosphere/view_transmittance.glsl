// The atmosphere's effect on directional lights in the forward and
// deferred shaders (Bevy's `@if(ATMOSPHERE)` block of pbr_lighting.wesl and
// its `sample_transmittance_lut`, Bevy 0.20.1): the transmittance LUT at
// view 13 with the environment's linear-clamp sampler 2 (spec §3.3), and the
// planet's radii and world_to_atmosphere in the light table's last row,
// texels 1016-1019 (Bevy binds an `Atmosphere` storage buffer; every
// uniform block is taken).
import pbr::render::physical_lighting_bindings::{PhysicalLightingParams, physical_light_texture};
import pbr::render::mesh_view_bindings::view_nearest_sampler;
import pbr::render::environment::environment_sampler;
import pbr::atmosphere::bruneton_functions::{transmittance_lut_r_mu_to_uv, calculate_visible_sun_ratio, clamp_to_surface};

layout(binding = 13) uniform texture2D atmosphere_transmittance_texture;

const int ATMOSPHERE_RECORD_TEXEL = 1016;

vec4 atmosphere_record(int texel) {
    int row = textureSize(sampler2D(physical_light_texture, view_nearest_sampler), 0).y - 1;
    return texelFetch(sampler2D(physical_light_texture, view_nearest_sampler), ivec2(ATMOSPHERE_RECORD_TEXEL + texel, row), 0);
}

// atmosphere_light_transmittance is what reaches a point P from a
// directional light toward L through the atmosphere: the LUT's
// transmittance times the visible fraction of the sun's disk.
vec3 atmosphere_light_transmittance(vec3 P, vec3 L, float sun_disk_angular_size) {
    vec4 radii = atmosphere_record(0);
    vec4 r0 = atmosphere_record(1);
    vec4 r1 = atmosphere_record(2);
    vec4 r2 = atmosphere_record(3);
    vec4 p = vec4(P, 1.0);
    vec3 P_as = vec3(dot(r0, p), dot(r1, p), dot(r2, p));
    vec3 P_clamped = clamp_to_surface(radii.x, P_as);
    float r = length(P_clamped);
    vec3 local_up = normalize(P_clamped);
    float mu_light = dot(L, local_up);
    vec2 uv = transmittance_lut_r_mu_to_uv(radii.x, radii.y, r, mu_light);
    vec3 transmittance = textureLod(sampler2D(atmosphere_transmittance_texture, environment_sampler), uv, 0.0).rgb;
    float sun_visibility = calculate_visible_sun_ratio(radii.x, r, mu_light, sun_disk_angular_size);
    return transmittance * sun_visibility;
}
