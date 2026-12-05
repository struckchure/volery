// Port of bevy_pbr/src/atmosphere/render_sky.wesl (Bevy 0.20.1): the sky
// (sky-view LUT, sun disks) where the view depth is empty, aerial
// perspective elsewhere, blended over the main pass after the opaque
// phase. Without dual-source blending (D14) the transmittance is the mean
// of the three channels, Bevy's fallback: colour = inscattering +
// grey transmittance × destination. The view depth is view 8 (sampler 0).
@vs atmosphere_render_sky_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;

void main() {
    fullscreen_vertex_shader();
}
@end

@fs atmosphere_render_sky_fs
@image_sample_type sky_depth_texture unfilterable_float
import core_pipeline::fullscreen_vertex_shader::FullscreenVertexOutput;
import render::maths::{PI, fast_acos};
import pbr::atmosphere::bruneton_functions::ray_intersects_ground;
import pbr::atmosphere::params::{AtmosphereParams, atmosphere_inner_radius, get_view_position, max_atmosphere_distance, direction_world_to_atmosphere, uv_to_ray_direction, atmosphere_uv_to_ndc, ndc_to_camera_dist};
import pbr::atmosphere::lights::{AtmosphereLight, atmosphere_light_count, atmosphere_directional_light, atmosphere_light_sampler};
import pbr::atmosphere::transmittance::{sample_transmittance_lut, sample_transmittance_lut_segment};
import pbr::atmosphere::inscattering::{RaymarchResult, raymarch_atmosphere};
import pbr::atmosphere::sky_view::sample_sky_view_lut;
import pbr::atmosphere::aerial_view::sample_aerial_view_lut;

@if(MULTISAMPLED)
layout(binding = 8) uniform texture2DMS sky_depth_texture;
@else
layout(binding = 8) uniform texture2D sky_depth_texture;

layout(location = 0) out vec4 frag_color;

vec3 sample_sun_radiance(vec3 ray_dir_ws) {
    vec3 view_pos = get_view_position();
    float r = length(view_pos);
    float mu_view = dot(ray_dir_ws, normalize(view_pos));
    float shadow_factor = ray_intersects_ground(atmosphere_inner_radius(), r, mu_view) ? 0.0 : 1.0;
    vec3 sun_radiance = vec3(0.0);
    int count = atmosphere_light_count();
    for (int i = 0; i < count; i++) {
        AtmosphereLight light;
        if (!atmosphere_directional_light(i, light)) continue;
        float neg_LdotV = dot(light.direction_to_light, ray_dir_ws);
        float angle_to_sun = fast_acos(clamp(neg_LdotV, -1.0, 1.0));
        float w = max(0.5 * fwidth(angle_to_sun), 1e-6);
        float sun_angular_size = light.sun_disk_angular_size;
        float sun_intensity = light.sun_disk_intensity;
        if (sun_angular_size > 0.0 && sun_intensity > 0.0) {
            float factor = 1.0 - smoothstep(sun_angular_size * 0.5 - w, sun_angular_size * 0.5 + w, angle_to_sun);
            float sun_solid_angle = (sun_angular_size * sun_angular_size) * 0.25 * PI;
            sun_radiance += (light.color / sun_solid_angle) * sun_intensity * factor * shadow_factor;
        }
    }
    return sun_radiance;
}

void main() {
    vec2 uv = fullscreen.uv;
    @if(MULTISAMPLED)
    float depth = texelFetch(sampler2DMS(sky_depth_texture, atmosphere_light_sampler), ivec2(gl_FragCoord.xy), 0).r;
    @else
    float depth = texelFetch(sampler2D(sky_depth_texture, atmosphere_light_sampler), ivec2(gl_FragCoord.xy), 0).r;
    vec3 ray_dir_ws = uv_to_ray_direction(uv);
    vec3 world_pos = get_view_position();
    float r = length(world_pos);
    float mu = dot(ray_dir_ws, normalize(world_pos));
    float max_samples = atmosphere.radii.w;
    bool should_raymarch = atmosphere.radii.z > 0.5;
    vec3 transmittance;
    vec3 inscattering;
    vec3 sun_radiance = sample_sun_radiance(ray_dir_ws);
    if (depth == 0.0) {
        vec3 ray_dir_as = direction_world_to_atmosphere(ray_dir_ws);
        transmittance = sample_transmittance_lut(r, mu);
        inscattering = sample_sky_view_lut(r, ray_dir_as);
        if (should_raymarch) {
            float t_max = max_atmosphere_distance(r, mu);
            RaymarchResult result = raymarch_atmosphere(world_pos, ray_dir_ws, t_max, max_samples, true);
            inscattering = result.inscattering;
            transmittance = result.transmittance;
        }
        inscattering += sun_radiance * transmittance;
    } else {
        float t = ndc_to_camera_dist(vec3(atmosphere_uv_to_ndc(uv), depth));
        inscattering = sample_aerial_view_lut(uv, t);
        transmittance = sample_transmittance_lut_segment(r, mu, t);
        if (should_raymarch) {
            RaymarchResult result = raymarch_atmosphere(world_pos, ray_dir_ws, t, max_samples, false);
            inscattering = result.inscattering;
            transmittance = result.transmittance;
        }
    }
    // Exposure compensation.
    inscattering *= atmosphere.view_position.w;
    float mean_transmittance = (transmittance.r + transmittance.g + transmittance.b) / 3.0;
    frag_color = vec4(inscattering, mean_transmittance);
}
@end
@program atmosphere_render_sky atmosphere_render_sky_vs atmosphere_render_sky_fs
