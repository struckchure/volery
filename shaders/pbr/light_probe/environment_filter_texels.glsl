// The generated environment map filters' per-texel math (Bevy's
// `generate_irradiance_map` and `generate_radiance_map`,
// environment_filter.wesl, Bevy 0.20.1) and their bindings: the six-layer
// source array (view 0, sampler 0) and the constants (uniform block 0).
// Shared by the compute programs (environment_irradiance,
// environment_radiance) and the fragment programs devices without compute
// run (environment_irradiance_raster, environment_radiance_raster, Volery
// D15), so both write the same values.
import render::maths::PI;
import pbr::light_probe::environment_filter::{sample_cube_dir, sample_cosine_hemisphere, hammersley_2d, rand_f, ggx_vndf_pdf, filter_g_smith, sample_visible_ggx, filter_address};

layout(binding = 0) uniform texture2DArray source;
layout(binding = 0) uniform sampler source_sampler;
// Irradiance: destination size, face, sample count, -.
// Radiance: destination size, roughness, sample count, source width +
// 65536 face.
layout(binding = 0) uniform FilteringConstants {
    vec4 params;
} filtering;

/// The destination texel size (both filters).
int filter_destination_size() {
    return int(filtering.params.x);
}

/// The diffuse texel `id` of face `params.y`: the cosine-weighted average
/// of the source radiance over its hemisphere (`params.z` samples), which
/// is irradiance / pi as Volery's environment maps store it.
vec4 irradiance_texel(ivec2 id) {
    int size = int(filtering.params.x);
    int face = int(filtering.params.y+0.5);
    vec2 uv = (vec2(id)+0.5)/float(size);
    vec3 normal = sample_cube_dir(uv,face);
    vec3 irradiance = vec3(0.0);
    uint sample_count = uint(filtering.params.z);
    for (uint i=0u;i<sample_count;i++) {
        uint rng = uint(id.x)*2131358057u ^ uint(id.y)*3416869721u ^ uint(face)*1199786941u ^ i*566200673u;
        vec3 sample_dir = sample_cosine_hemisphere(normal,rng);
        irradiance += textureLod(sampler2DArray(source,source_sampler),filter_address(sample_dir),0.0).rgb;
    }
    return vec4(irradiance/float(sample_count),1.0);
}

vec3 sample_environment(vec3 dir, float level) {
    return textureLod(sampler2DArray(source,source_sampler),filter_address(dir),level).rgb;
}

// Bevy's `calculate_environment_map_lod`.
float calculate_environment_map_lod(float pdf, float width, float samples) {
    float omega_s = 1.0/(samples*pdf);
    float omega_p = 4.0*PI/(6.0*width*width);
    return 0.5*log2(omega_s/omega_p);
}

/// The specular texel `id`: GGX-filtered for roughness `params.y` with
/// bounded-VNDF importance sampling (`params.z` samples, Hammersley points
/// rotated by per-pixel PCG noise: Bevy's path without its STBN blue noise)
/// and filtered importance sampling of the source mips.
vec4 radiance_texel(ivec2 id) {
    int size = int(filtering.params.x);
    int face = int(filtering.params.w)/65536;
    float source_width = float(int(filtering.params.w)%65536);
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
    return vec4(radiance,1.0);
}
