// Port of bevy_pbr/src/transmission.wesl (Bevy 0.20.1): screen-space
// specular transmission. `specular_transmissive_light` refracts the view ray
// through the material's thickness, projects the exit point and fetches what
// the opaque pass (and earlier transmissive steps) drew there from the view
// transmission texture (view 10, the environment's linear-clamp sampler 2,
// spec §3.3), blurred by roughness; Fresnel and the specular transmissive
// colour weight it, mixed with the transmitted environment light where the
// texture has nothing (alpha 0).
//
// Volery differences: 3D views render scene-linear (the camera's post pass
// tonemaps), so Bevy's `TONEMAP_IN_SHADER` inverse tonemapping never applies;
// the depth-prepass rejection also runs on GL 4.1 (Bevy skips it on WebGL2,
// where the depth texture cannot be sampled; Volery's prepass depth is its
// own texture). Without `VIEW_TRANSMISSION_TEXTURE` (a GL 4.1 variant out of
// image units) the background is empty, as Bevy's zero fallback image when
// `ScreenSpaceTransmission::steps` is 0: only the environment is refracted.
import render::view::View;
import pbr::render::lighting_functions::lighting_pow5;
@if(VIEW_TRANSMISSION_TEXTURE) {
import render::globals::Globals;
import pbr::render::utils::interleaved_gradient_noise;
@if(DEPTH_PREPASS)
import pbr::prepass::utils::prepass_depth;
// The view's colour before this transmissive step (Bevy's
// `view_transmission_texture`); Bevy's `view_transmission_sampler` is the
// environment's linear-clamp sampler 2 here.
import pbr::render::environment::environment_sampler;
layout(binding = 10) uniform texture2D view_transmission_texture;
}

// Bevy's `SCREEN_SPACE_SPECULAR_TRANSMISSION_BLUR_TAPS` (from
// `ScreenSpaceTransmission::quality`); 8 when unset.
@if(SCREEN_SPACE_SPECULAR_TRANSMISSION_BLUR_TAPS)
const int TRANSMISSION_BLUR_TAPS = constants::SCREEN_SPACE_SPECULAR_TRANSMISSION_BLUR_TAPS;
@if(!SCREEN_SPACE_SPECULAR_TRANSMISSION_BLUR_TAPS)
const int TRANSMISSION_BLUR_TAPS = 8;

// Bevy's `utils::SPIRAL_OFFSET_*` (slides 120-135 of
// https://www.iryoku.com/next-generation-post-processing-in-call-of-duty-advanced-warfare),
// even entries first so the 4-tap quality still does a full spiral.
const vec2 TRANSMISSION_SPIRAL_OFFSETS[8] = vec2[8](
    vec2(-0.7071, 0.7071), vec2(0.5303, 0.5303), vec2(0.3536, -0.3536), vec2(-0.1768, -0.1768),
    vec2(-0.0000, -0.8750), vec2(-0.6250, -0.0000), vec2(-0.0000, 0.3750), vec2(0.1250, 0.0000));

// The IOR scales roughness towards 0 as it tends to 1, leaving it as is for
// IOR 1.5 (Khronos glTF-Sample-Renderer's `ior_corrected_roughness`).
float ior_corrected_roughness(float roughness, float ior) {
    return roughness * clamp(ior * 2.0 - 2.0, 0.0, 1.0);
}

@if(VIEW_TRANSMISSION_TEXTURE) {
vec4 fetch_transmissive_background_non_rough(vec2 offset_position, vec3 frag_coord) {
    vec4 background_color = textureLod(sampler2D(view_transmission_texture, environment_sampler), offset_position, 0.0);
@if(DEPTH_PREPASS)
    // Reject what the depth prepass has in front of this fragment.
    if (prepass_depth(vec4(offset_position * view.viewport.zw, 0.0, 0.0)) > frag_coord.z) background_color.a = 0.0;
    return background_color;
}

vec4 fetch_transmissive_background(vec2 offset_position, vec3 frag_coord, float view_z, float transmission_roughness) {
    float aspect = view.viewport.z / view.viewport.w;
    // Proportional to the square of the roughness, reduced for IOR < 1.5,
    // inversely proportional to the view depth (Bevy's eyeballed blur;
    // `view_z` is view-space z, negative in front of the camera, which
    // mirrors the spiral).
    float blur_intensity = (transmission_roughness * transmission_roughness) / view_z;
    int num_taps = TRANSMISSION_BLUR_TAPS;
    int num_spirals = int(ceil(float(num_taps) / 8.0));
@if(TEMPORAL_JITTER)
    uint frame = uint(globals.frame_count);
@if(!TEMPORAL_JITTER)
    uint frame = 0u;
    float random_angle = interleaved_gradient_noise(frag_coord.xy, frame);
    // A pixel checkerboard makes the noise pattern less visible.
    int pixel_checkboard = (int(frag_coord.x) + int(frag_coord.y) + int(frame)) % 2;
    vec4 result = vec4(0.0);
    for (int i = 0; i < num_taps; i++) {
        int current_spiral = i >> 3;
        float angle = (random_angle + float(current_spiral) / float(num_spirals)) * 2.0 * 3.14159265358979323846;
        vec2 m = vec2(sin(angle), cos(angle));
        mat2 rotation_matrix = mat2(m.y, -m.x, m.x, m.y);
        // Each consecutive spiral slightly smaller than the previous one.
        vec2 spiral_offset = TRANSMISSION_SPIRAL_OFFSETS[i & 7] * (1.0 - (0.5 * float(current_spiral + 1) / float(num_spirals)));
        vec2 rotated_spiral_offset = (rotation_matrix * spiral_offset) * vec2(1.0, aspect);
        vec2 modified_offset_position = offset_position + rotated_spiral_offset * blur_intensity * (1.0 - float(pixel_checkboard) * 0.1);
        vec4 s = textureLod(sampler2D(view_transmission_texture, environment_sampler), modified_offset_position, 0.0);
@if(DEPTH_PREPASS)
        if (prepass_depth(vec4(modified_offset_position * view.viewport.zw, 0.0, 0.0)) > frag_coord.z) s = vec4(0.0);
        // As the blur grows, limit very bright values towards length 1 to
        // avoid firefly pixels. Bevy's `min(rgb, normalize(rgb) / saturate(b))`
        // with its negative view z divides by zero, and the GPU's min then
        // keeps the sample; spelled out so that no backend sees inf or NaN.
        float limit = clamp(blur_intensity / 2.0, 0.0, 1.0);
        vec3 limited = s.rgb;
        if (limit > 0.0 && dot(s.rgb, s.rgb) > 0.0) limited = min(s.rgb, normalize(s.rgb) / limit);
        result += vec4(limited, s.a);
    }
    return result / float(num_taps);
}
}

// specular_transmissive_light is the light refracted through the material
// from behind it (Bevy's): background and transmitted environment light,
// weighted by 1 - Fresnel at the exit and the specular transmissive colour.
vec3 specular_transmissive_light(vec4 world_position, vec3 frag_coord, float view_z, vec3 N, vec3 V, vec3 F0, float ior, float thickness, float perceptual_roughness, vec3 specular_transmissive_color, vec3 transmitted_environment_light_specular) {
    // Ratio between the refraction indices, air or vacuum outside the mesh.
    float eta = 1.0 / ior;
    vec3 I = -V;
    float NdotI = dot(N, I);
    // Refracted direction (Snell's law) and the exit position through the
    // thickness.
    float k = 1.0 - eta * eta * (1.0 - NdotI * NdotI);
    vec3 T = eta * I - (eta * NdotI + sqrt(k)) * N;
    vec3 exit_position = world_position.xyz + T * thickness;
    vec4 background_color = vec4(0.0);
@if(VIEW_TRANSMISSION_TEXTURE) {
    vec4 clip_exit_position = view.clip_from_world * vec4(exit_position, 1.0);
    vec2 subview_position = (clip_exit_position.xy / clip_exit_position.w) * vec2(0.5, -0.5) + 0.5;
    vec2 full_size = vec2(textureSize(sampler2D(view_transmission_texture, environment_sampler), 0));
    vec2 offset_position = (subview_position * view.viewport.zw + view.viewport.xy) / full_size;
    float transmission_roughness = ior_corrected_roughness(perceptual_roughness, ior);
    if (transmission_roughness == 0.0) {
        background_color = fetch_transmissive_background_non_rough(offset_position, frag_coord);
    } else {
        background_color = fetch_transmissive_background(offset_position, frag_coord, view_z, transmission_roughness);
    }
    // The texture is exposed already.
    background_color = vec4(background_color.rgb / view.exposure, background_color.a);
}
    // The exit normal is the entry normal inverted.
    float MinusNdotT = dot(-N, T);
    // 1 - Fresnel: the light not reflected at the exit. Bevy's
    // `lighting::fresnel` (f90 from F0).
    float f90 = clamp(dot(F0, vec3(16.5)), 0.0, 1.0);
    vec3 F = vec3(1.0) - (F0 + (vec3(f90) - F0) * lighting_pow5(1.0 - clamp(MinusNdotT, 0.0, 1.0)));
    return F * specular_transmissive_color * mix(transmitted_environment_light_specular, background_color.rgb, background_color.a);
}

// transmitted_diffuse_light is Bevy's point/spot/directional light with the
// transmissive lighting input: the second Lambertian lobe behind the
// surface, with inverted normal and view vectors, roughness 1, NdotV 1 and
// F0 0 (so no specular), i.e. Burley diffuse only.
vec3 transmitted_diffuse_light(vec3 N, vec3 V, vec3 L, vec3 diffuse_transmissive_color) {
    vec3 H = normalize(L + V);
    float NdotL = clamp(dot(N, L), 0.0, 1.0);
    float LdotH = clamp(dot(L, H), 0.0, 1.0);
    float fd90 = 0.5 + 2.0 * LdotH * LdotH;
    float light_scat = 1.0 + (fd90 - 1.0) * lighting_pow5(1.0 - NdotL);
    return diffuse_transmissive_color * light_scat / 3.14159265358979323846 * NdotL;
}
