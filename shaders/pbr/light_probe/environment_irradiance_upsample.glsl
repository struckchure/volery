// Spreads the 32 × 32 diffuse map (Bevy's irradiance map size; Volery
// filters it into a small six-layer array first, `irradiance_size` in
// environment_render/generate.v) over the diffuse layers 0-5 of mip 0 of a
// larger twelve-layer map. Each texel looks the small map up along its own
// cube direction, as Bevy's PBR shader samples its 32 × 32 cube. One
// dispatch per face: params x = destination size, y = face.
@cs light_probe_irradiance_upsample_cs
import pbr::light_probe::environment_filter::{sample_cube_dir, filter_address};

layout(binding = 0) uniform texture2DArray irradiance_map;
layout(binding = 0) uniform sampler irradiance_sampler;
layout(binding = 0) uniform UpsampleConstants {
    vec4 params;
} upsample;
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(binding = 1, rgba16f) uniform writeonly image2DArray destination;

void main() {
    int size = int(upsample.params.x);
    int face = int(upsample.params.y + 0.5);
    ivec2 id = ivec2(gl_GlobalInvocationID.xy);
    if (id.x >= size || id.y >= size) return;
    vec3 dir = sample_cube_dir((vec2(id) + 0.5) / float(size), face);
    vec3 c = textureLod(sampler2DArray(irradiance_map, irradiance_sampler), filter_address(dir), 0.0).rgb;
    imageStore(destination, ivec3(id, 0), vec4(c, 1.0));
}
@end
@program light_probe_irradiance_upsample light_probe_irradiance_upsample_cs
