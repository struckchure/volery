// Bevy's `generate_radiance_map` (environment_filter.wesl, Bevy 0.20.1): one
// mip of the specular map, GGX-filtered for roughness `params.y` with
// bounded-VNDF importance sampling (`params.z` samples, Hammersley points
// rotated by per-pixel PCG noise: Bevy's path without its STBN blue noise)
// and filtered importance sampling of the source mips. Writes layers 6-11
// of `destination` (Volery's specular half of the twelve-layer map), one
// dispatch per face: sokol storage views hold one array slice. The math is
// in environment_filter_texels (shared with environment_radiance_raster).
@cs light_probe_radiance_cs
import pbr::light_probe::environment_filter_texels::{FilteringConstants, filter_destination_size, radiance_texel};
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(binding = 1, rgba16f) uniform writeonly image2DArray destination;
void main() {
    int size = filter_destination_size();
    ivec2 id = ivec2(gl_GlobalInvocationID.xy);
    if (id.x>=size || id.y>=size) return;
    imageStore(destination,ivec3(id,0),radiance_texel(id));
}
@end
@program light_probe_radiance light_probe_radiance_cs
