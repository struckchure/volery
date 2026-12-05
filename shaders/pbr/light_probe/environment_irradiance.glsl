// Bevy's `generate_irradiance_map` (environment_filter.wesl, Bevy 0.20.1):
// the diffuse map, the cosine-weighted average of the source radiance over
// each texel's hemisphere (`params.z` samples), which is irradiance / pi as
// Volery's environment maps store it. One dispatch per face (`params.y`,
// layers 0-5 of mip 0): sokol storage views hold one array slice. The math
// is in environment_filter_texels (shared with
// environment_irradiance_raster).
@cs light_probe_irradiance_cs
import pbr::light_probe::environment_filter_texels::{FilteringConstants, filter_destination_size, irradiance_texel};
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(binding = 1, rgba16f) uniform writeonly image2DArray destination;
void main() {
    int size = filter_destination_size();
    ivec2 id = ivec2(gl_GlobalInvocationID.xy);
    if (id.x>=size || id.y>=size) return;
    imageStore(destination,ivec3(id,0),irradiance_texel(id));
}
@end
@program light_probe_irradiance light_probe_irradiance_cs
