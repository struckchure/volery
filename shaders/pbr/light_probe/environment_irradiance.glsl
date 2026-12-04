// Bevy's `generate_irradiance_map` (environment_filter.wesl, Bevy 0.20.1):
// the diffuse map, the cosine-weighted average of the source radiance over
// each texel's hemisphere (`params.z` samples), which is irradiance / pi as
// Volery's environment maps store it. One dispatch per face (`params.y`,
// layers 0-5 of mip 0): sokol storage views hold one array slice.
@cs light_probe_irradiance_cs
import pbr::light_probe::environment_filter::{sample_cube_dir, sample_cosine_hemisphere, filter_address};
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(binding = 0) uniform texture2DArray source;
layout(binding = 0) uniform sampler source_sampler;
layout(binding = 1, rgba16f) uniform writeonly image2DArray destination;
layout(binding = 0) uniform FilteringConstants {
    vec4 params; // destination size, face, sample count, -
} filtering;
void main() {
    int size = int(filtering.params.x);
    ivec2 id = ivec2(gl_GlobalInvocationID.xy);
    int face = int(filtering.params.y+0.5);
    if (id.x>=size || id.y>=size) return;
    vec2 uv = (vec2(id)+0.5)/float(size);
    vec3 normal = sample_cube_dir(uv,face);
    vec3 irradiance = vec3(0.0);
    uint sample_count = uint(filtering.params.z);
    for (uint i=0u;i<sample_count;i++) {
        uint rng = uint(id.x)*2131358057u ^ uint(id.y)*3416869721u ^ uint(face)*1199786941u ^ i*566200673u;
        vec3 sample_dir = sample_cosine_hemisphere(normal,rng);
        irradiance += textureLod(sampler2DArray(source,source_sampler),filter_address(sample_dir),0.0).rgb;
    }
    imageStore(destination,ivec3(id,0),vec4(irradiance/float(sample_count),1.0));
}
@end
@program light_probe_irradiance light_probe_irradiance_cs
