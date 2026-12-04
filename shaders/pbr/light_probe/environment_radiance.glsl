// Bevy's `generate_radiance_map` (environment_filter.wesl, Bevy 0.20.1): one
// mip of the specular map, GGX-filtered for roughness `params.y` with
// bounded-VNDF importance sampling (`params.z` samples, Hammersley points
// rotated by per-pixel PCG noise: Bevy's path without its STBN blue noise)
// and filtered importance sampling of the source mips. Writes layers 6-11
// of `destination` (Volery's specular half of the twelve-layer map), one
// dispatch per face: sokol storage views hold one array slice.
@cs light_probe_radiance_cs
import render::maths::PI;
import pbr::light_probe::environment_filter::{sample_cube_dir, hammersley_2d, rand_f, ggx_vndf_pdf, filter_g_smith, sample_visible_ggx, filter_address};
layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(binding = 0) uniform texture2DArray source;
layout(binding = 0) uniform sampler source_sampler;
layout(binding = 1, rgba16f) uniform writeonly image2DArray destination;
layout(binding = 0) uniform FilteringConstants {
    vec4 params; // destination size, roughness, sample count, source width + 65536 face
} filtering;

vec3 sample_environment(vec3 dir, float level) {
    return textureLod(sampler2DArray(source,source_sampler),filter_address(dir),level).rgb;
}

// Bevy's `calculate_environment_map_lod`.
float calculate_environment_map_lod(float pdf, float width, float samples) {
    float omega_s = 1.0/(samples*pdf);
    float omega_p = 4.0*PI/(6.0*width*width);
    return 0.5*log2(omega_s/omega_p);
}

void main() {
    int size = int(filtering.params.x);
    ivec2 id = ivec2(gl_GlobalInvocationID.xy);
    int face = int(filtering.params.w)/65536;
    float source_width = float(int(filtering.params.w)%65536);
    if (id.x>=size || id.y>=size) return;
    vec2 uv = (vec2(id)+0.5)/float(size);
    vec3 normal = sample_cube_dir(uv,face);
    vec3 view = normal;
    float perceptual_roughness = filtering.params.y;
    float roughness = clamp(perceptual_roughness,0.089,1.0);
    roughness *= roughness;
    vec3 radiance = vec3(0.0);
    if (perceptual_roughness<0.01) {
        radiance = sample_environment(normal,0.0);
    } else {
        uint rng = uint(id.x)*3966231743u ^ uint(id.y)*3928936651u;
        vec2 noise = vec2(rand_f(rng),rand_f(rng));
        uint sample_count = uint(filtering.params.z);
        float total_weight = 0.0;
        for (uint i=0u;i<sample_count;i++) {
            vec2 xi = fract(hammersley_2d(i,sample_count)+noise);
            vec3 light_dir = sample_visible_ggx(xi,roughness,normal,view);
            float NdotL = dot(normal,light_dir);
            if (NdotL>0.0) {
                vec3 half_vector = normalize(view+light_dir);
                float NdotH = dot(normal,half_vector);
                float NdotV = dot(normal,view);
                float G = filter_g_smith(NdotV,NdotL,roughness);
                float pdf = ggx_vndf_pdf(view,NdotH,roughness);
                float lod = max(0.0,calculate_environment_map_lod(pdf,source_width,float(sample_count)));
                radiance += sample_environment(light_dir,lod)*NdotL*G;
                total_weight += NdotL*G;
            }
        }
        if (total_weight>0.0) radiance /= total_weight;
    }
    imageStore(destination,ivec3(id,0),vec4(radiance,1.0));
}
@end
@program light_probe_radiance light_probe_radiance_cs
