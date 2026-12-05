// The directional lights the atmosphere scatters (Bevy's
// `lights.directional_lights`): read from the view's light table (view 0,
// nearest sampler 0), four texels a light; kind 0 is directional. Texel 3's
// x holds the sun disk's angular size and texel 2's w its intensity for
// directional lights.
import pbr::atmosphere::params::AtmosphereParams;

@image_sample_type atmosphere_light_texture unfilterable_float
@sampler_type atmosphere_light_sampler nonfiltering
layout(binding = 0) uniform texture2D atmosphere_light_texture;
layout(binding = 0) uniform sampler atmosphere_light_sampler;

struct AtmosphereLight {
    vec3 direction_to_light;
    vec3 color;
    float sun_disk_angular_size;
    float sun_disk_intensity;
};

int atmosphere_light_count() {
    return clamp(int(atmosphere.radii.y), 0, 256);
}

// atmosphere_directional_light reads light i; false when it is not
// directional.
bool atmosphere_directional_light(int i, out AtmosphereLight light) {
    vec4 p = texelFetch(sampler2D(atmosphere_light_texture, atmosphere_light_sampler), ivec2(i * 4, 0), 0);
    if (p.w > 0.5) return false;
    vec4 d = texelFetch(sampler2D(atmosphere_light_texture, atmosphere_light_sampler), ivec2(i * 4 + 1, 0), 0);
    vec4 r = texelFetch(sampler2D(atmosphere_light_texture, atmosphere_light_sampler), ivec2(i * 4 + 2, 0), 0);
    vec4 s = texelFetch(sampler2D(atmosphere_light_texture, atmosphere_light_sampler), ivec2(i * 4 + 3, 0), 0);
    light.direction_to_light = d.xyz;
    light.color = r.rgb;
    light.sun_disk_angular_size = s.x;
    light.sun_disk_intensity = r.w;
    return true;
}
