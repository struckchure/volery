// The atmosphere environment cube's per-texel math (Bevy 0.20.1's
// environment.wesl) and its face constants (uniform block 4: face, size),
// shared by the compute program (environment) and the fragment program
// devices without compute run (environment_raster, Volery D15).
import pbr::light_probe::environment_filter::sample_cube_dir;
import pbr::atmosphere::params::{AtmosphereParams, get_view_position, direction_world_to_atmosphere};
import pbr::atmosphere::sky_view::sample_sky_view_lut;

layout(binding = 4) uniform AtmosphereEnvironmentFace {
    vec4 face; // face, size, -, -
} environment_face;

/// The face size of the mip being rendered.
int environment_face_size() {
    return int(environment_face.face.y);
}

/// The sky's inscattering towards texel `id` of the face being rendered.
vec4 environment_texel(ivec2 id) {
    int size = int(environment_face.face.y);
    vec2 uv = (vec2(id) + 0.5) / float(size);
    vec3 ray_dir_ws = sample_cube_dir(uv, int(environment_face.face.x + 0.5));
    // Invert z: cubemaps are left-handed.
    ray_dir_ws.z = -ray_dir_ws.z;
    vec3 world_pos = get_view_position();
    float r = length(world_pos);
    vec3 ray_dir_as = direction_world_to_atmosphere(ray_dir_ws);
    vec3 inscattering = sample_sky_view_lut(r, ray_dir_as);
    return vec4(inscattering, 1.0);
}
