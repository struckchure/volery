// The sky-view LUT (view 6, linear sampler 2): Bevy's `sample_sky_view_lut`.
import render::maths::fast_atan2;
import pbr::atmosphere::params::sky_view_lut_r_mu_azimuth_to_uv;
import pbr::atmosphere::transmittance::atmosphere_lut_sampler;

layout(binding = 6) uniform texture2D sky_view_lut;

vec3 sample_sky_view_lut(float r, vec3 ray_dir_as) {
    float mu = ray_dir_as.y;
    float azimuth = fast_atan2(ray_dir_as.x, -ray_dir_as.z);
    vec2 uv = sky_view_lut_r_mu_azimuth_to_uv(r, mu, azimuth);
    return textureLod(sampler2D(sky_view_lut, atmosphere_lut_sampler), uv, 0.0).rgb;
}
