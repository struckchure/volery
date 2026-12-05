// The scattering medium's LUTs (Bevy's `medium_density_lut`,
// `medium_scattering_lut`, `medium_sampler` and their samplers in
// atmosphere/functions.wesl, Bevy 0.20.1): views 1 and 2, linear sampler 1.
import pbr::atmosphere::params::{AtmosphereParams, atmosphere_inner_radius, atmosphere_outer_radius};

layout(binding = 1) uniform texture2D medium_density_lut;
layout(binding = 2) uniform texture2D medium_scattering_lut;
layout(binding = 1) uniform sampler medium_sampler;

const float ABSORPTION_DENSITY = 0.0;
const float SCATTERING_DENSITY = 1.0;
const float PHASE_MAPPING_N = 0.5;

/// The medium's absorption (component 0) or scattering (component 1)
/// density at radius r.
vec3 sample_density_lut(float r, float component) {
    float normalized_altitude = (r - atmosphere_inner_radius()) / (atmosphere_outer_radius() - atmosphere_inner_radius());
    vec2 uv = vec2(1.0 - normalized_altitude, component);
    return textureLod(sampler2D(medium_density_lut, medium_sampler), uv, 0.0).xyz;
}

/// The medium's phase-weighted scattering at radius r for -(L·V), with
/// Bevy's non-linear phase mapping against banding.
vec3 sample_scattering_lut(float r, float neg_LdotV) {
    float normalized_altitude = (r - atmosphere_inner_radius()) / (atmosphere_outer_radius() - atmosphere_inner_radius());
    float phase_uv = 0.5 + 0.5 * sign(neg_LdotV) * (1.0 - pow(1.0 - abs(neg_LdotV), PHASE_MAPPING_N));
    vec2 uv = vec2(1.0 - normalized_altitude, phase_uv);
    return textureLod(sampler2D(medium_scattering_lut, medium_sampler), uv, 0.0).xyz;
}
