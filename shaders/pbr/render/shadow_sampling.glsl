// Shared receiving contract: one combined depth array, group0 view1/sampler1;
// UB4 fragment. Canonical View ABI is deliberately not imported here.
// Call only for meshes carrying MeshFlags::SHADOW_RECEIVER.
//
// With PCSS_SAMPLERS_AVAILABLE (a view with a soft-shadowed light, T11o) the
// array is read through the nearest sampler 0 instead of the comparison
// sampler, and shadow_compare does the 2x2 percentage-closer filter in the
// shader: Bevy's blocker search needs the raw depths, and sokol does not
// pair a depth texture with a plain sampler (pkg/pbr/pcss.v).
import pbr::render::physical_lighting_bindings::PhysicalLightingParams;
import pbr::render::mesh_view_bindings::view_nearest_sampler;
import render::maths::PI_2;
import render::color_operations::hsv_to_rgb;

layout(binding = 4) uniform ShadowParams {
    mat4 matrices[32];
    vec4 meta[32]; // far split, world depth bias, normal bias scale, filter
    vec4 extra[32]; // overlap, world texel size (directional cascades)
    vec4 layers[256]; // base, count, kind, PCSS light size by physical snapshot index
    vec4 options; // reserved
} shadows;
@if(PCSS_SAMPLERS_AVAILABLE) {
@image_sample_type shadow_texture unfilterable_float
}
layout(binding = 1) uniform texture2DArray shadow_texture;
@if(!PCSS_SAMPLERS_AVAILABLE)
layout(binding = 1) uniform samplerShadow shadow_sampler;

// shadow_map_size is the size of the array's layers in texels.
vec2 shadow_map_size() {
    @if(PCSS_SAMPLERS_AVAILABLE)
    return vec2(textureSize(sampler2DArray(shadow_texture, view_nearest_sampler), 0).xy);
    @else
    return vec2(textureSize(sampler2DArrayShadow(shadow_texture, shadow_sampler), 0).xy);
}

// shadow_compare is the hardware 2x2 percentage-closer lookup (Bevy's
// `sample_shadow_map_hardware`): reverse-Z, lit where depth >= the stored
// depth, bilinearly weighted.
float shadow_compare(vec2 uv, float layer, float depth) {
    @if(PCSS_SAMPLERS_AVAILABLE) {
    ivec2 size = ivec2(shadow_map_size());
    vec2 st = uv * vec2(size) - 0.5;
    vec2 f = fract(st);
    ivec2 i0 = ivec2(floor(st));
    float lit[4];
    for (int k = 0; k < 4; k++) {
        ivec2 c = clamp(i0 + ivec2(k & 1, k >> 1), ivec2(0), size - 1);
        float stored = texelFetch(sampler2DArray(shadow_texture, view_nearest_sampler),
            ivec3(c, int(layer)), 0).r;
        lit[k] = depth >= stored ? 1.0 : 0.0;
    }
    return mix(mix(lit[0], lit[1], f.x), mix(lit[2], lit[3], f.x), f.y);
    } @else {
    return texture(sampler2DArrayShadow(shadow_texture, shadow_sampler), vec4(uv, layer, depth));
    }
}

@if(PCSS_SAMPLERS_AVAILABLE)
const vec2 D3D_SAMPLE_POINT_POSITIONS[8] = vec2[8](
    vec2(0.125, -0.375), vec2(-0.125, 0.375), vec2(0.625, 0.125), vec2(-0.375, -0.625),
    vec2(-0.625, 0.625), vec2(-0.875, -0.125), vec2(0.375, 0.875), vec2(0.875, -0.875));

@if(PCSS_SAMPLERS_AVAILABLE)
const vec2 SPIRAL_OFFSETS[8] = vec2[8](
    vec2(-0.7071, 0.7071), vec2(-0.0000, -0.8750), vec2(0.5303, 0.5303), vec2(-0.6250, -0.0000),
    vec2(0.3536, -0.3536), vec2(-0.0000, 0.3750), vec2(-0.1768, -0.1768), vec2(0.1250, 0.0000));

// Bevy's SPOT_SHADOW_TEXEL_SIZE, used for spot lights and point-light faces.
@if(PCSS_SAMPLERS_AVAILABLE)
const float SPOT_SHADOW_TEXEL_SIZE = 0.0134277345;

// Bevy's `search_for_blockers_in_shadow_map`: the average depth of the
// blockers in a region the light's size wide, 0 when there are none.
@if(PCSS_SAMPLERS_AVAILABLE)
float shadow_search_blockers(vec2 uv, float layer, float depth, float texel_size, float search_size) {
    vec2 map_size = shadow_map_size();
    vec2 uv_offset_scale = search_size / (texel_size * map_size);
    vec2 sum = vec2(0.0);
    for (int i = 0; i < 8; i++) {
        float sampled_depth = textureLod(sampler2DArray(shadow_texture, view_nearest_sampler),
            vec3(uv + D3D_SAMPLE_POINT_POSITIONS[i] * uv_offset_scale, layer), 0.0).r;
        if (sampled_depth >= depth) sum += vec2(sampled_depth, 1.0);
    }
    return sum.y == 0.0 ? 0.0 : sum.x / sum.y;
}

// Bevy's `sample_shadow_map_jimenez_fourteen` (non-temporal): eight 2x2
// lookups on a randomly rotated spiral (Jimenez 2014).
@if(PCSS_SAMPLERS_AVAILABLE)
float shadow_jimenez_fourteen(vec2 uv, float layer, float depth, float texel_size, float blur_size) {
    // Bevy's `random_rotation_matrix` with interleaved gradient noise, frame 1.
    vec2 xy = gl_FragCoord.xy + 5.588238;
    float angle = 2.0 * 3.14159265358979 * fract(52.9829189 * fract(0.06711056 * xy.x + 0.00583715 * xy.y));
    vec2 m = vec2(sin(angle), cos(angle));
    mat2 rotation = mat2(m.y, -m.x, m.x, m.y);
    vec2 map_size = shadow_map_size();
    // Bevy's empirical fudge factor across cascades.
    float f = 0.015 + (texel_size - 0.00390625) * (0.035 - 0.015) / (0.022949219 - 0.00390625);
    vec2 uv_offset_scale = f * blur_size / (texel_size * map_size);
    float sum = 0.0;
    for (int i = 0; i < 8; i++)
        sum += shadow_compare(uv + (rotation * SPIRAL_OFFSETS[i]) * uv_offset_scale, layer, depth);
    return sum / 8.0;
}

// Bevy's `sample_shadow_map_pcss`.
@if(PCSS_SAMPLERS_AVAILABLE)
float shadow_pcss(vec2 uv, float layer, float depth, float texel_size, float light_size) {
    float z_blocker = shadow_search_blockers(uv, layer, depth, texel_size, light_size);
    // Don't let the blur size go below 0.5, or shadows look aliased.
    float blur_size = max((z_blocker - depth) * light_size / depth, 0.5);
    return shadow_jimenez_fourteen(uv, layer, depth, texel_size, blur_size);
}

int shadow_point_face(vec3 delta) {
    vec3 a = abs(delta);
    if (a.x >= a.y && a.x >= a.z) return delta.x >= 0.0 ? 0 : 1;
    if (a.y >= a.z) return delta.y >= 0.0 ? 2 : 3;
    return delta.z >= 0.0 ? 4 : 5;
}

float shadow_layer(int layer, vec3 position, vec3 normal, float scale, vec3 toward_light, float light_size) {
    vec4 meta = shadows.meta[layer];
    vec4 clip = shadows.matrices[layer] *
        vec4(position + normal * meta.z * scale + toward_light * meta.y, 1.0);
    if (clip.w <= 0.0) return 1.0;
    vec3 projected = clip.xyz / clip.w;
    // Clip y points up, texture rows down, on every backend (D18).
    vec2 uv = projected.xy * vec2(0.5, -0.5) + 0.5;
    if (projected.z < 0.0 || projected.z > 1.0 ||
        any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) return 1.0;
    @if(PCSS_SAMPLERS_AVAILABLE)
    if (light_size > 0.0) {
        // Directional cascades carry their world texel size; spot lights and
        // point-light faces use Bevy's spot constant.
        float texel_size = shadows.extra[layer].y > 0.0 ? shadows.extra[layer].y : SPOT_SHADOW_TEXEL_SIZE;
        return shadow_pcss(uv, float(layer), projected.z, texel_size, light_size);
    }
    if (meta.w < 0.5)
        return shadow_compare(uv, float(layer), projected.z);
    vec2 texel = 1.0 / shadow_map_size();
    float result = 0.0;
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            float weight = float((x == 0 ? 2 : 1) * (y == 0 ? 2 : 1));
            result += weight * shadow_compare(uv + vec2(x, y) * texel, float(layer), projected.z);
        }
    }
    return result / 16.0;
}

// direction is toward emitter for directional, FROM emitter for spot.
float shadow_visibility(int light_index, int kind, vec3 light_position, vec3 direction,
    vec3 position, vec3 normal, float view_depth) {
    if (light_index < 0 || light_index >= 256) return 1.0;
    vec4 allocation = shadows.layers[light_index];
    if (allocation.y < 0.5) return 1.0;
    int layer = int(allocation.x);
    int end = layer + int(allocation.y);
    float scale = 1.0;
    vec3 delta = position - light_position;
    if (kind == 1) {
        layer += shadow_point_face(delta);
        scale = max(abs(delta.x), max(abs(delta.y), abs(delta.z)));
    } else if (kind == 2) {
        scale = max(dot(delta, direction), 0.0);
    } else {
        while (layer < end - 1 && view_depth > shadows.meta[layer].x) layer++;
        if (view_depth > shadows.meta[layer].x) return 1.0;
    }
    vec3 toward_light = kind == 0 ? direction :
        (dot(delta, delta) > 0.000001 ? normalize(-delta) : normal);
    float light_size = allocation.w;
    float visibility = shadow_layer(layer, position, normal, scale, toward_light, light_size);
    if (kind == 0 && layer < end - 1) {
        float far = shadows.meta[layer].x;
        float start = far * (1.0 - shadows.extra[layer].x);
        if (view_depth > start && far > start) {
            float next = shadow_layer(layer + 1, position, normal, scale, toward_light, light_size);
            visibility = mix(visibility, next, clamp((view_depth - start) / (far - start), 0.0, 1.0));
        }
    }
    return visibility;
}

// MAX_CASCADES_PER_LIGHT is Bevy's (4; `CascadeShadowConfig` allows no more).
const int MAX_CASCADES_PER_LIGHT = 4;

// get_cascade_index is Bevy's: the first of the directional light's
// cascades whose far bound lies beyond `view_depth` (the positive view
// distance, Bevy's -view_z), or the cascade count past the last one.
int get_cascade_index(int light_index, float view_depth) {
    if (light_index < 0 || light_index >= 256) return 0;
    vec4 allocation = shadows.layers[light_index];
    int first = int(allocation.x);
    int count = int(allocation.y + 0.5);
    for (int i = 0; i < count; i++) {
        if (view_depth < shadows.meta[first + i].x) return i;
    }
    return count;
}

// cascade_debug_visualization tints a directional light's contribution with
// its cascade's colour (Bevy's, under DIRECTIONAL_LIGHT_SHADOW_MAP_DEBUG_CASCADES).
vec3 cascade_debug_visualization(vec3 output_color, int light_id, float view_depth) {
    float overlay_alpha = 0.95;
    int cascade_index = get_cascade_index(light_id, view_depth);
    vec3 cascade_color_hsv = vec3(
        float(cascade_index) / float(MAX_CASCADES_PER_LIGHT + 1) * PI_2,
        1.0,
        0.5
    );
    vec3 cascade_color = hsv_to_rgb(cascade_color_hsv);
    return (1.0 - overlay_alpha) * output_color.rgb + overlay_alpha * cascade_color;
}
