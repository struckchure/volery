// Port of bevy_pbr/src/atmosphere/sky_view_lut.wesl (Bevy 0.20.1): the
// sky's inscattering seen from the view, by zenith and azimuth in
// atmosphere space. Output in storage view 9.
@cs atmosphere_sky_view_lut_cs
import pbr::atmosphere::params::{AtmosphereParams, get_view_position, max_atmosphere_distance, direction_atmosphere_to_world, sky_view_lut_uv_to_zenith_azimuth, zenith_azimuth_to_ray_dir};
import pbr::atmosphere::inscattering::{RaymarchResult, raymarch_atmosphere};

layout(local_size_x = 16, local_size_y = 16, local_size_z = 1) in;
layout(binding = 9, rgba16f) uniform writeonly image2D sky_view_lut_out;

void main() {
    ivec2 idx = ivec2(gl_GlobalInvocationID.xy);
    vec2 size = atmosphere.view_lut_sizes.xy;
    if (idx.x >= int(size.x) || idx.y >= int(size.y)) return;
    vec2 uv = vec2(idx) / size;
    vec3 cam_pos = get_view_position();
    float r = length(cam_pos);
    vec2 zenith_azimuth = sky_view_lut_uv_to_zenith_azimuth(r, uv);
    vec3 ray_dir_as = zenith_azimuth_to_ray_dir(zenith_azimuth.x, zenith_azimuth.y);
    vec3 ray_dir_ws = direction_atmosphere_to_world(ray_dir_as);
    float mu = dot(ray_dir_ws, normalize(cam_pos));
    float t_max = max_atmosphere_distance(r, mu);
    RaymarchResult result = raymarch_atmosphere(cam_pos, ray_dir_ws, t_max, atmosphere.samples_b.x, true);
    imageStore(sky_view_lut_out, idx, vec4(result.inscattering, 1.0));
}
@end
@program atmosphere_sky_view_lut atmosphere_sky_view_lut_cs
