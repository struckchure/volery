// Port of bevy_pbr/src/atmosphere/aerial_view_lut.wesl (Bevy 0.20.1): the
// inscattering from the view to each distance slice, in log space, for
// aerial perspective. Output in storage view 9, a 2D atlas of the slices
// (see pbr::atmosphere::aerial_view). The march is in view_lut_functions
// (shared with aerial_view_lut_raster).
@cs atmosphere_aerial_view_lut_cs
import pbr::atmosphere::params::{AtmosphereParams, uv_to_ray_direction, get_view_position};
import pbr::atmosphere::view_lut_functions::{aerial_view_march_slice, aerial_view_slice_value};

layout(local_size_x = 16, local_size_y = 16, local_size_z = 1) in;
layout(binding = 9, rgba16f) uniform writeonly image2D aerial_view_lut_out;

void main() {
    ivec2 idx = ivec2(gl_GlobalInvocationID.xy);
    vec2 size = atmosphere.view_lut_sizes.zw;
    if (idx.x >= int(size.x) || idx.y >= int(size.y)) return;
    vec2 uv = (vec2(idx) + 0.5) / size;
    vec3 ray_dir = uv_to_ray_direction(uv);
    vec3 world_pos = get_view_position();
    uint slices = uint(atmosphere.samples_a.x);
    float prev_t = 0.0;
    vec3 total_inscattering = vec3(0.0);
    vec3 throughput = vec3(1.0);
    for (uint slice_i = 0u; slice_i < slices; slice_i++) {
        aerial_view_march_slice(world_pos, ray_dir, slice_i, prev_t, total_inscattering, throughput);
        imageStore(aerial_view_lut_out, ivec2(idx.x, idx.y + int(slice_i) * int(size.y)), aerial_view_slice_value(total_inscattering));
    }
}
@end
@program atmosphere_aerial_view_lut atmosphere_aerial_view_lut_cs
