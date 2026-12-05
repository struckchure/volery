// Port of bevy_pbr/src/atmosphere/environment.wesl (Bevy 0.20.1): the sky
// from the sky-view LUT rendered into one face of one mip of an
// environment cube (`AtmosphereEnvironmentMapLight`), which the generated
// environment filters then turn into diffuse and specular light. Bevy
// writes mip 0 and downsamples; sokol cannot sample and store one image in
// a dispatch, so Volery renders every mip from the LUT (the sky is smooth).
// One dispatch per face and mip (storage view 9 holds one array slice); the
// face and size are in block 4.
@cs atmosphere_environment_cs
import pbr::light_probe::environment_filter::sample_cube_dir;
import pbr::atmosphere::params::{AtmosphereParams, get_view_position, direction_world_to_atmosphere};
import pbr::atmosphere::sky_view::sample_sky_view_lut;

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(binding = 9, rgba16f) uniform writeonly image2DArray environment_out;
layout(binding = 4) uniform AtmosphereEnvironmentFace {
    vec4 face; // face, size, -, -
} environment_face;

void main() {
    int size = int(environment_face.face.y);
    ivec2 id = ivec2(gl_GlobalInvocationID.xy);
    if (id.x >= size || id.y >= size) return;
    vec2 uv = (vec2(id) + 0.5) / float(size);
    vec3 ray_dir_ws = sample_cube_dir(uv, int(environment_face.face.x + 0.5));
    // Invert z: cubemaps are left-handed.
    ray_dir_ws.z = -ray_dir_ws.z;
    vec3 world_pos = get_view_position();
    float r = length(world_pos);
    vec3 ray_dir_as = direction_world_to_atmosphere(ray_dir_ws);
    vec3 inscattering = sample_sky_view_lut(r, ray_dir_as);
    imageStore(environment_out, ivec3(id, 0), vec4(inscattering, 1.0));
}
@end
@program atmosphere_environment atmosphere_environment_cs
