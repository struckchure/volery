// Port of bevy_pbr/src/volumetric_fog/volumetric_fog.wesl (Bevy 0.20.1): a
// postprocessing pass that draws each fog volume's hull (its cube, or a
// near-plane quad when the camera is inside) and raymarches the fog,
// sampling the lights' shadow maps for in-scattering (Scratchapixel's
// volume rendering and Alexandre Pestana's volumetric lights).
//
// Volery differences: the lights come from the view's light table (view 0,
// four texels a light; texel 3's y has the volumetric flag, bit 2) rather
// than Bevy's sorted directional array and clusters, so every volumetric
// light is tested (lights out of range attenuate to zero, as clustering
// would cull them), and each point and spot light has a raymarch of its
// own, as the directional lights do, so that a light's table texels are
// read once a ray and not once a step (PF15: the pass's cost fell by half);
// with no such light that march is not run at all. Shadows use one
// hardware 2x2 lookup per step, Bevy's
// SHADOW_FILTER_METHOD_HARDWARE_2X2, on the combined shadow array (view 1).
// Bindings in the material range (Bevy's group 1): the hull transform in
// vertex block 2, the settings in fragment block 3, the view depth in view
// 3 (sampler 0), the density texture in view 20 with its own sampler in
// slot 6.
@vs volumetric_fog_vs
layout(binding = 2) uniform VolumetricFogVertex {
    mat4 clip_from_local;
} volumetric_fog_vertex;

layout(location = 0) in vec3 position;

void main() {
    gl_Position = volumetric_fog_vertex.clip_from_local * vec4(position, 1.0);
}
@end

@fs volumetric_fog_fs
@image_sample_type physical_light_texture unfilterable_float
@image_sample_type fog_depth_texture unfilterable_float
import render::view::View;
import render::globals::Globals;
import pbr::render::mesh_view_bindings::view_nearest_sampler;
import pbr::render::physical_lighting_bindings::{PhysicalLightingParams, physical_light_texture};
import pbr::render::shadow_sampling::{ShadowParams, shadow_compare, shadow_point_face};
import pbr::render::utils::interleaved_gradient_noise;
import pbr::render::view_transformations::{direction_view_to_world, frag_coord_to_ndc, position_ndc_to_view, position_view_to_world};

// The GPU version of `VolumetricFog` and `FogVolume` (Bevy's
// `VolumetricFogUniform`, packed into vec4s; the hull transform is in the
// vertex block).
layout(binding = 3) uniform VolumetricFog {
    mat4 uvw_from_world;
    vec4 far_planes[6];
    vec4 fog_color; // rgb, ambient intensity
    vec4 light_tint; // rgb, step count
    vec4 ambient_color; // rgb, bounding radius
    vec4 coefficients; // absorption, scattering, density factor, scattering asymmetry
    vec4 density_texture_offset; // xyz, light intensity
    vec4 jitter; // x: jitter strength
} volumetric_fog;

@if(MULTISAMPLED)
layout(binding = 3) uniform texture2DMS fog_depth_texture;
@else
layout(binding = 3) uniform texture2D fog_depth_texture;

@if(DENSITY_TEXTURE)
layout(binding = 20) uniform texture3D density_texture;
@if(DENSITY_TEXTURE)
layout(binding = 6) uniform sampler density_sampler;

layout(location = 0) out vec4 frag_color;

// 1 / (4π)
const float FRAC_4_PI = 0.07957747154594767;

// The common Henyey-Greenstein asymmetric phase function: how much light
// goes toward the viewer as opposed to away from it.
float henyey_greenstein(float neg_LdotV) {
    float g = volumetric_fog.coefficients.w;
    float denom = 1.0 + g * g - 2.0 * g * neg_LdotV;
    return FRAC_4_PI * (1.0 - g * g) / (denom * sqrt(denom));
}

vec4 fog_light_texel(int light, int texel) {
    return texelFetch(sampler2D(physical_light_texture, view_nearest_sampler), ivec2(light * 4 + texel, 0), 0);
}

// fog_shadow_layer is one hardware 2x2 lookup in a shadow layer; `outside`
// is returned outside the layer's map.
float fog_shadow_layer(int layer, vec3 position, float outside) {
    vec4 clip = shadows.matrices[layer] * vec4(position, 1.0);
    if (clip.w <= 0.0) return outside;
    vec3 projected = clip.xyz / clip.w;
    // Clip y points up, texture rows down, on every backend (D18).
    vec2 uv = projected.xy * vec2(0.5, -0.5) + 0.5;
    if (projected.z < 0.0 || projected.z > 1.0 ||
        any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) return outside;
    return shadow_compare(uv, float(layer), projected.z);
}

// fog_shadow is the light's shadow at a point of the ray, without a normal
// (Bevy's `fetch_point_shadow_without_normal` and
// `fetch_spot_shadow_without_normal`, and the directional raymarch's
// cascade lookup, which leaves points outside every cascade unlit). Lights
// without shadow maps are unshadowed.
float fog_shadow(int light_index, int kind, vec3 light_position, vec3 direction, vec3 position, float view_depth) {
    if (light_index < 0 || light_index >= 256) return 1.0;
    vec4 allocation = shadows.layers[light_index];
    if (allocation.y < 0.5) return 1.0;
    int layer = int(allocation.x);
    int end = layer + int(allocation.y);
    vec3 delta = position - light_position;
    if (kind == 0) {
        while (layer < end - 1 && view_depth > shadows.meta[layer].x) layer++;
        if (view_depth > shadows.meta[layer].x) return 0.0;
        return fog_shadow_layer(layer, position + direction * shadows.meta[layer].y, 0.0);
    }
    if (kind == 1) layer += shadow_point_face(delta);
    vec3 toward_light = dot(delta, delta) > 0.000001 ? normalize(-delta) : vec3(0.0);
    return fog_shadow_layer(layer, position + toward_light * shadows.meta[layer].y, 1.0);
}

// fog_density is the fog's density at step `step_index` of the ray.
float fog_density(vec3 Ro_uvw, vec3 Rd_step_uvw, float step_index) {
    float density = volumetric_fog.coefficients.z;
    // The uvs should never leave the unit box, but floating-point error
    // can take them out of it.
@if(DENSITY_TEXTURE) {
    vec3 P_uvw = Ro_uvw + Rd_step_uvw * step_index;
    if (all(greaterThanEqual(P_uvw, vec3(0.0))) && all(lessThanEqual(P_uvw, vec3(1.0)))) {
        density *= textureLod(sampler3D(density_texture, density_sampler),
            P_uvw + volumetric_fog.density_texture_offset.xyz, 0.0).r;
    } else {
        density = 0.0;
    }
}
    return density;
}

void main() {
    // Unpack the `volumetric_fog` settings.
    vec3 fog_color = volumetric_fog.fog_color.rgb;
    float ambient_intensity = volumetric_fog.fog_color.w;
    vec3 light_tint = volumetric_fog.light_tint.rgb;
    uint step_count = uint(max(volumetric_fog.light_tint.w, 1.0));
    vec3 ambient_color = volumetric_fog.ambient_color.rgb;
    float bounding_radius = volumetric_fog.ambient_color.w;
    float absorption = volumetric_fog.coefficients.x;
    float scattering = volumetric_fog.coefficients.y;
    float light_intensity = volumetric_fog.density_texture_offset.w;
    float jitter_strength = volumetric_fog.jitter.x;

    float exposure = view.exposure;

    // Sample the depth to put an upper bound on the length of the ray (as
    // we shouldn't trace through solid objects). If this is multisampled,
    // just use sample 0; this is approximate but good enough.
    vec4 frag_coord = gl_FragCoord;
    @if(MULTISAMPLED)
    float ndc_end_depth_from_buffer = texelFetch(sampler2DMS(fog_depth_texture, view_nearest_sampler), ivec2(frag_coord.xy), 0).r;
    @else
    float ndc_end_depth_from_buffer = texelFetch(sampler2D(fog_depth_texture, view_nearest_sampler), ivec2(frag_coord.xy), 0).r;
    float view_end_depth_from_buffer = -position_ndc_to_view(
        frag_coord_to_ndc(vec4(frag_coord.xy, ndc_end_depth_from_buffer, 1.0))).z;

    // Build the view ray from the near plane so this works for orthographic
    // projections too, then clip it against the six face planes.
    vec2 ndc_xy = frag_coord_to_ndc(frag_coord).xy;
    vec3 Ro_view = position_ndc_to_view(vec3(ndc_xy, 1.0));
    vec3 Rd_view = normalize(position_ndc_to_view(vec3(ndc_xy, 0.5)) - Ro_view);

    float t_enter = 0.0;
    float t_exit = 3.402823e+38;
    bool misses = false;
    for (int plane_index = 0; plane_index < 6; plane_index++) {
        vec4 plane = volumetric_fog.far_planes[plane_index];
        float dist = dot(plane.xyz, Ro_view) + plane.w;
        float denom = dot(plane.xyz, Rd_view);
        if (abs(denom) < 1e-9) {
            if (dist < 0.0) misses = true;
            continue;
        }
        float t = -dist / denom;
        if (denom > 0.0) {
            t_enter = max(t_enter, t);
        } else {
            t_exit = min(t_exit, t);
        }
    }

    if (misses || t_exit <= t_enter) {
        frag_color = vec4(0.0);
        return;
    }

    vec3 start_pos_view = Ro_view + Rd_view * t_enter;

    // We assume world and view have the same scale here.
    float start_depth_view = -start_pos_view.z;
    float end_depth_view = min(-(Ro_view + Rd_view * t_exit).z, view_end_depth_from_buffer);

    float ray_length_view = max(0.0, end_depth_view - start_depth_view);
    // If the end is in front of the start, the first opaque pixel occludes
    // the volume.
    if (ray_length_view == 0.0) {
        frag_color = vec4(0.0);
        return;
    }
    float inv_step_count = 1.0 / float(step_count);
    float step_size_world = ray_length_view * inv_step_count;

    // The ray origin and direction in world coordinates.
    vec3 Ro_world = position_view_to_world(start_pos_view);
    vec3 Rd_world = normalize(direction_view_to_world(Rd_view));

    // Offset by jitter.
    float jitter = interleaved_gradient_noise(frag_coord.xy, uint(globals.frame_count)) * jitter_strength;
    Ro_world += Rd_world * jitter;

    // Beer's law accumulates the ambient light all along the path.
    vec3 accumulated_color = exp(-ray_length_view * (absorption + scattering)) * ambient_color *
        ambient_intensity;

    // The fraction of the background that shows through.
    float background_alpha = 1.0;

    // With a density texture, march in its local space too.
    vec3 Ro_uvw = vec3(0.0);
    vec3 Rd_step_uvw = vec3(0.0);
@if(DENSITY_TEXTURE) {
    Ro_uvw = (volumetric_fog.uvw_from_world * vec4(Ro_world, 1.0)).xyz;
    Rd_step_uvw = mat3(volumetric_fog.uvw_from_world) * (Rd_world * step_size_world);
}

    int count = clamp(int(physical_lighting.ambient_count.w), 0, 256);
    // Whether a light's raymarch has computed the background alpha.
    bool marched = false;

    // Directional lights: one raymarch each, sampling the cascades.
    for (int light_index = 0; light_index < count; light_index++) {
        vec4 p = fog_light_texel(light_index, 0);
        vec4 s = fog_light_texel(light_index, 3);
        if (p.w > 0.5 || mod(floor(s.y / 2.0), 2.0) < 0.5) continue;
        vec4 d = fog_light_texel(light_index, 1);
        vec4 r = fog_light_texel(light_index, 2);
        vec3 L = d.xyz;

        // The phase: the fraction of light scattered toward the camera
        // instead of away from it.
        float phase = henyey_greenstein(dot(normalize(L), Rd_world));

        background_alpha = 1.0;
        marched = true;
        for (uint step_index = 0u; step_index < step_count; step_index++) {
            // As an optimization, break if we've gotten too dark.
            if (background_alpha < 0.001) break;

            vec3 P_world = Ro_world + Rd_world * float(step_index) * step_size_world;
            vec3 P_view = start_pos_view + Rd_view * float(step_index) * step_size_world;

            float density = fog_density(Ro_uvw, Rd_step_uvw, float(step_index));

            // Absorption and out-scattering.
            float sample_attenuation = exp(-step_size_world * density * (absorption + scattering));
            background_alpha *= sample_attenuation;

            // In-scattering: the directional light, where the shadow map
            // says the point is lit.
            float local_light_attenuation = fog_shadow(light_index, 0, p.xyz, L, P_world, -P_view.z);
            if (local_light_attenuation != 0.0) {
                float light_attenuation = exp(-density * bounding_radius * (absorption + scattering));
                vec3 light_factors_per_step = fog_color * light_tint * light_attenuation *
                    scattering * density * step_size_world * light_intensity * exposure;
                vec3 light_color_per_step = r.rgb * phase * light_factors_per_step;
                accumulated_color += light_color_per_step * local_light_attenuation * background_alpha;
            }
        }
    }

    // Point and spot lights: one raymarch each as well. Bevy marches once
    // for all of them, looking the lights up in the step's cluster; here a
    // light's four table texels and its shadow allocation are read once,
    // before its march, rather than at every step of every ray, which was
    // most of the pass's cost. The fog's density and the background alpha
    // come out the same in every march, so the sums are the same.
    for (int light_index = 0; light_index < count; light_index++) {
        vec4 p = fog_light_texel(light_index, 0);
        // Rect lights (kind 3) never scatter into fog.
        if (p.w < 0.5 || p.w > 2.5) continue;
        vec4 s = fog_light_texel(light_index, 3);
        if (mod(floor(s.y / 2.0), 2.0) < 0.5) continue;
        vec4 d = fog_light_texel(light_index, 1);
        vec4 r = fog_light_texel(light_index, 2);
        bool spot = p.w > 1.5;
        vec4 allocation = shadows.layers[light_index];
        bool shadowed = allocation.y >= 0.5;
        int base_layer = int(allocation.x);

        background_alpha = 1.0;
        marched = true;
        for (uint step_index = 0u; step_index < step_count; step_index++) {
            if (background_alpha < 0.001) break;

            vec3 P_world = Ro_world + Rd_world * float(step_index) * step_size_world;

            float density = fog_density(Ro_uvw, Rd_step_uvw, float(step_index));

            float sample_attenuation = exp(-step_size_world * density * (absorption + scattering));
            background_alpha *= sample_attenuation;

            vec3 light_to_frag = p.xyz - P_world;
            float distance_square = dot(light_to_frag, light_to_frag);
            // Bevy's `getDistanceAttenuation`.
            float factor = distance_square * d.w;
            float smooth_factor = clamp(1.0 - factor * factor, 0.0, 1.0);
            float local_light_attenuation = smooth_factor * smooth_factor / max(distance_square, 0.0001);
            vec3 L = distance_square > 0.000001 ? light_to_frag * inversesqrt(distance_square) : vec3(0.0);
            if (spot) {
                // The spot cone (Filament's, with precomputed scale and
                // offset).
                float attenuation = clamp(dot(-L, d.xyz) * r.w + s.x, 0.0, 1.0);
                local_light_attenuation *= attenuation * attenuation;
            }
            if (local_light_attenuation == 0.0) continue;
            if (shadowed) {
                // Bevy's `fetch_point_shadow_without_normal` and
                // `fetch_spot_shadow_without_normal`: the point moved
                // toward the light by the depth bias.
                int layer = spot ? base_layer : base_layer + shadow_point_face(-light_to_frag);
                local_light_attenuation *= fog_shadow_layer(layer, P_world + L * shadows.meta[layer].y, 1.0);
            }

            float light_attenuation = exp(-density * bounding_radius * (absorption + scattering));
            vec3 light_factors_per_step = fog_color * light_tint * light_attenuation *
                scattering * density * step_size_world * light_intensity * exposure;
            accumulated_color += r.rgb * light_factors_per_step * (local_light_attenuation * background_alpha);
        }
    }

    // Without a volumetric light the fog still hides what is behind it.
    if (!marched) {
        background_alpha = 1.0;
        for (uint step_index = 0u; step_index < step_count; step_index++) {
            if (background_alpha < 0.001) break;
            float density = fog_density(Ro_uvw, Rd_step_uvw, float(step_index));
            background_alpha *= exp(-step_size_world * density * (absorption + scattering));
        }
    }

    // The colour with alpha, to blend onto the render target.
    frag_color = vec4(accumulated_color, 1.0 - background_alpha);
}
@end

@program volumetric_fog volumetric_fog_vs volumetric_fog_fs
