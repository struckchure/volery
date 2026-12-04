// Port of bevy_pbr/src/ssr.wesl (Bevy 0.20.1): a fullscreen pass that
// performs screen-space reflections on the deferred G-buffer.
//
// Volery differences, from sokol and the deferred path (spec §3.7): Bevy's
// pass reads the main texture after the deferred lighting pass and writes
// the other post-process texture; here the deferred lighting pass renders
// off screen (`color_texture`), and this pass draws into the main pass in
// its place, only on the deferred lighting pass id, writing the G-buffer
// pass's depth as the lighting pass does. The raymarch reads the G-buffer
// pass's depth (view 3), the depth the G-buffer was written with. There is
// no STBN texture (spec §3.3, plan decision 6), so the noise is Bevy's PCG
// fallback, and the environment map is Volery's (a uniform switch, not an
// `ENVIRONMENT_MAP` def). Bindings in the material range (Bevy's group 2):
// the settings in uniform block 3, the color texture in view 20 with its
// own linear sampler in slot 6.
@vs ssr_vs
import core_pipeline::fullscreen_vertex_shader::fullscreen_vertex_shader;

void main() {
    fullscreen_vertex_shader();
}
@end

@fs ssr_fs
@image_sample_type physical_light_texture unfilterable_float
@image_sample_type deferred_prepass_texture uint
@image_sample_type deferred_lighting_pass_id_texture uint
import core_pipeline::fullscreen_vertex_shader::FullscreenVertexOutput;
import render::view::View;
import render::maths::{PI, orthonormalize};
import pbr::render::pbr_types::PbrInput;
import pbr::render::environment::environment_lighting_full;
import pbr::render::view_transformations::{frag_coord_to_ndc, ndc_to_uv, position_world_to_ndc};
import pbr::deferred::functions::{pbr_input_from_deferred_gbuffer, DEFAULT_PBR_DEFERRED_LIGHTING_PASS_ID};
import pbr::prepass::utils::prepass_depth_texture;
import pbr::render::mesh_view_bindings::view_nearest_sampler;
import pbr::ssr::raymarch::{DepthRayMarch, DepthRayMarchResult, depth_ray_march_from_cs, depth_ray_march_march, depth_ray_march_new_from_depth, depth_ray_march_to_ws_dir};

// The G-buffer and the lighting pass ids, read with the nearest sampler
// (slot 0); the depth is `prepass_depth_texture` (view 3).
layout(binding = 4) uniform utexture2D deferred_prepass_texture;
layout(binding = 5) uniform utexture2D deferred_lighting_pass_id_texture;

// The deferred lighting pass's output.
layout(binding = 20) uniform texture2D color_texture;
// Linear, clamped.
layout(binding = 6) uniform sampler color_sampler;

// Settings for screen space reflections (Bevy's
// `ScreenSpaceReflectionsSettings`; Volery packs the u32s as ints).
layout(binding = 3) uniform ScreenSpaceReflectionsSettings {
    float min_perceptual_roughness;
    float min_perceptual_roughness_fully_active;
    float max_perceptual_roughness_starts_to_fade;
    float max_perceptual_roughness;
    float edge_fadeout_fully_active;
    float edge_fadeout_no_longer_active;
    float thickness;
    int linear_steps;
    float linear_march_exponent;
    int bisection_steps;
    int use_secant;
    int _padding;
} ssr_settings;

layout(location = 0) out vec4 frag_color;

// Bevy's `pbr::utils::rand_f` (PCG).
float rand_f(inout uint state) {
    state = state * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return float((word >> 22u) ^ word) * uintBitsToFloat(0x2f800004u);
}

vec2 rand_vec2f(inout uint state) {
    float x = rand_f(state);
    float y = rand_f(state);
    return vec2(x, y);
}

// Bevy's `pbr_lighting::sample_visible_ggx`:
// https://gpuopen.com/download/Bounded_VNDF_Sampling_for_Smith-GGX_Reflections.pdf (Listing 1)
vec3 sample_visible_ggx(vec2 xi, float roughness, vec3 normal, vec3 view_dir) {
    vec3 n = normal;
    float alpha = roughness;

    // Decompose view into components parallel/perpendicular to the normal
    float wi_n = dot(view_dir, n);
    vec3 wi_z = -n * wi_n;
    vec3 wi_xy = view_dir + wi_z;

    // Warp view vector to the unit-roughness configuration
    vec3 wi_std = -normalize(alpha * wi_xy + wi_z);

    // Compute wi_std.z once for reuse
    float wi_std_z = dot(wi_std, n);

    // Bounded VNDF sampling
    // Compute the bound parameter k (Eq. 5) and the scaled z-limit b (Eq. 6)
    float s = 1.0 + length(wi_xy);
    float a = clamp(alpha, 0.0, 1.0);
    float a2 = a * a;
    float s2 = s * s;
    float k = (1.0 - a2) * s2 / (s2 + a2 * wi_n * wi_n);
    float b = wi_n > 0.0 ? k * wi_std_z : wi_std_z;

    // Sample a spherical cap in (-b, 1]
    float z = 1.0 - xi.y * (1.0 + b);
    float sin_theta = sqrt(max(0.0, 1.0 - z * z));
    float phi = 2.0 * PI * xi.x - PI;
    float x = sin_theta * cos(phi);
    float y = sin_theta * sin(phi);
    vec3 c_std = vec3(x, y, z);

    // Rotate the sample so that the normal aligns with +Z
    mat3 TBN = orthonormalize(n);
    vec3 c = TBN * c_std;

    // Half-vector in the standard frame
    vec3 wm_std = c + wi_std;
    vec3 wm_std_z = n * dot(n, wm_std);
    vec3 wm_std_xy = wm_std_z - wm_std;

    // Unwarp back to original roughness and compute microfacet normal
    vec3 H = normalize(alpha * wm_std_xy + wm_std_z);

    // Reflect view to obtain the outgoing (light) direction
    return reflect(-view_dir, H);
}

vec3 F_Schlick_vec(vec3 f0, float f90, float VdotH) {
    // not using mix to keep the vec3 and float versions identical
    return f0 + (f90 - f0) * pow(1.0 - VdotH, 5.0);
}

struct BrdfSample {
    vec3 wi;
    vec3 value_over_pdf;
};

BrdfSample sample_specular_brdf(vec3 wo, float roughness, vec3 F0, vec2 urand, vec3 N) {
    BrdfSample brdf_sample;

    // Use VNDF sampling for the half-vector.
    vec3 wi = sample_visible_ggx(urand, roughness, N, wo);
    vec3 H = normalize(wo + wi);
    float NdotL = max(dot(N, wi), 0.0001);
    float NdotV = max(dot(N, wo), 0.0001);
    float VdotH = max(dot(wo, H), 0.0001);

    vec3 F = F_Schlick_vec(F0, 1.0, VdotH);

    // Height-correlated Smith G2 / G1(V)
    float a2 = roughness * roughness;
    float lambdaV = NdotL * sqrt((NdotV - a2 * NdotV) * NdotV + a2);
    float lambdaL = NdotV * sqrt((NdotL - a2 * NdotL) * NdotL + a2);

    brdf_sample.wi = wi;
    brdf_sample.value_over_pdf = F * (NdotV * NdotL + lambdaV) / (lambdaV + lambdaL);

    return brdf_sample;
}

// Returns the reflected color in the RGB channel and the specular occlusion
// in the alpha channel.
//
// The general approach here is similar to [1]. We first project the
// reflection ray into screen space. Then we perform uniform steps along that
// screen-space reflected ray, converting each step to view space.
//
// * `R_world`: The reflection vector in world space.
// * `P_world`: The current position in world space.
// * `jitter`: Jitter to apply to the first step of the linear search; 0..=1
//   range.
//
// [1]: https://lettier.github.io/3d-game-shaders-for-beginners/screen-space-reflection.html
vec4 evaluate_ssr(vec3 R_world, vec3 P_world, float jitter) {
    vec2 depth_size = vec2(textureSize(sampler2D(prepass_depth_texture, view_nearest_sampler), 0));

    DepthRayMarch raymarch = depth_ray_march_new_from_depth(depth_size);
    depth_ray_march_from_cs(raymarch, position_world_to_ndc(P_world));
    depth_ray_march_to_ws_dir(raymarch, normalize(R_world));
    raymarch.linear_steps = uint(ssr_settings.linear_steps);
    raymarch.bisection_steps = uint(ssr_settings.bisection_steps);
    raymarch.use_secant = ssr_settings.use_secant != 0;
    raymarch.depth_thickness_linear_z = ssr_settings.thickness;
    raymarch.jitter = jitter;
    raymarch.march_behind_surfaces = false;

    DepthRayMarchResult raymarch_result = depth_ray_march_march(raymarch);
    if (raymarch_result.hit) {
        return vec4(textureLod(sampler2D(color_texture, color_sampler), raymarch_result.hit_uv, 0.0).rgb, 0.0);
    }

    return vec4(0.0, 0.0, 0.0, 1.0);
}

void main() {
    ivec2 pixel = ivec2(gl_FragCoord.xy);
    uint pass_id = texelFetch(usampler2D(deferred_lighting_pass_id_texture, view_nearest_sampler), pixel, 0).r;
    if (pass_id != DEFAULT_PBR_DEFERRED_LIGHTING_PASS_ID) discard;

    // Sample the depth.
    vec4 frag_coord = gl_FragCoord;
    frag_coord.z = texelFetch(sampler2D(prepass_depth_texture, view_nearest_sampler), pixel, 0).r;

    // Load the G-buffer data.
    vec4 fragment = texelFetch(sampler2D(color_texture, color_sampler), pixel, 0);
    uvec4 gbuffer = texelFetch(usampler2D(deferred_prepass_texture, view_nearest_sampler), pixel, 0);
    PbrInput pbr_input = pbr_input_from_deferred_gbuffer(vec4(frag_coord.xyz, 0.0), gbuffer);

    // Don't do anything if the surface is too rough or too smooth
    float perceptual_roughness = pbr_input.material.perceptual_roughness;

    float min_fade;
    if (ssr_settings.min_perceptual_roughness >= ssr_settings.min_perceptual_roughness_fully_active) {
        min_fade = step(ssr_settings.min_perceptual_roughness, perceptual_roughness);
    } else {
        min_fade = smoothstep(
            ssr_settings.min_perceptual_roughness,
            ssr_settings.min_perceptual_roughness_fully_active,
            perceptual_roughness
        );
    }

    float max_fade;
    if (ssr_settings.max_perceptual_roughness_starts_to_fade >= ssr_settings.max_perceptual_roughness) {
        max_fade = step(perceptual_roughness, ssr_settings.max_perceptual_roughness);
    } else {
        max_fade = 1.0 - smoothstep(
            ssr_settings.max_perceptual_roughness_starts_to_fade,
            ssr_settings.max_perceptual_roughness,
            perceptual_roughness
        );
    }

    float fade = clamp(min_fade, 0.0, 1.0) * clamp(max_fade, 0.0, 1.0);

    vec3 ndc_position = frag_coord_to_ndc(vec4(gl_FragCoord.xy, frag_coord.z, 1.0));
    vec2 uv = ndc_to_uv(ndc_position.xy);
    vec2 dist = min(uv, vec2(1.0) - uv);
    vec2 fade_xy;
    if (ssr_settings.edge_fadeout_no_longer_active >= ssr_settings.edge_fadeout_fully_active) {
        fade_xy = step(vec2(ssr_settings.edge_fadeout_no_longer_active), dist);
    } else {
        fade_xy = smoothstep(
            vec2(ssr_settings.edge_fadeout_no_longer_active),
            vec2(ssr_settings.edge_fadeout_fully_active),
            dist
        );
    }
    fade *= fade_xy.x * fade_xy.y;

    // Unpack the PBR input.
    float specular_occlusion = pbr_input.specular_occlusion;
    vec3 world_position = pbr_input.world_position.xyz;
    vec3 N = pbr_input.N;
    vec3 V = pbr_input.V;

    // Build a basis for sampling the BRDF.
    mat3 tangent_to_world = orthonormalize(N);

    float roughness = perceptual_roughness * perceptual_roughness;
    float metallic = pbr_input.material.metallic;
    vec3 base_color = pbr_input.material.base_color.rgb;
    vec3 F0 = mix(pbr_input.dielectric_f0, base_color, metallic);

    // Get some random numbers: Bevy's PCG fallback (no STBN texture). We use
    // a XOR-sum of products with large primes to decorrelate the seed from
    // the screen-space coordinates and frame count, avoiding visible
    // "crawling" artifacts.
    uint state = (uint(gl_FragCoord.x) * 2131358057u) ^
                 (uint(gl_FragCoord.y) * 3416869721u) ^
                 (uint(view.frame_count) * 1199786941u);
    vec2 urand = rand_vec2f(state);
    float raymarch_jitter = rand_f(state);

    // Sample the BRDF.
    vec3 N_tangent = vec3(0.0, 0.0, 1.0);
    vec3 V_tangent = V * tangent_to_world;

    BrdfSample brdf_sample = sample_specular_brdf(V_tangent, roughness, F0, urand, N_tangent);
    vec3 R_stochastic = tangent_to_world * brdf_sample.wi;

    // Do the raymarching.
    vec4 ssr_specular = evaluate_ssr(R_stochastic, world_position, raymarch_jitter);
    vec3 indirect_light = (ssr_specular.rgb * brdf_sample.value_over_pdf) * fade;

    // The specular part of the environment map (Bevy's `ENVIRONMENT_MAP`
    // block; zero while the view has none): no diffuse occlusion input, so
    // only the specular lobe, occluded where SSR hits.
    vec3 environment_specular = environment_lighting_full(N, V, base_color, metallic,
        perceptual_roughness, pbr_input.dielectric_f0, vec3(0.0), 0.0, pbr_input.clearcoat_N,
        pbr_input.material.clearcoat, pbr_input.material.clearcoat_perceptual_roughness,
        vec3(0.0), specular_occlusion, false, 1.0, world_position);
    indirect_light += (view.exposure * environment_specular) * (1.0 - (1.0 - ssr_specular.a) * fade);

    // Write the results.
    frag_color = vec4(fragment.rgb + indirect_light, fragment.a);
    gl_FragDepth = frag_coord.z;
}
@end
@program ssr ssr_vs ssr_fs
