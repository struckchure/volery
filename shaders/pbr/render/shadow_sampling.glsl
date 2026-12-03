// Shared receiving contract: one combined depth array, group0 view1/sampler1;
// UB4 fragment. Canonical View ABI is deliberately not imported here.
// Call only for meshes carrying MeshFlags::SHADOW_RECEIVER.
layout(binding = 4) uniform ShadowParams {
    mat4 matrices[32];
    vec4 meta[32]; // far split, world depth bias, normal bias scale, filter
    vec4 extra[32]; // overlap
    vec4 layers[256]; // base, count, kind, reserved by physical snapshot index
    vec4 options; // reserved
} shadows;
layout(binding = 1) uniform texture2DArray shadow_texture;
layout(binding = 1) uniform samplerShadow shadow_sampler;

int shadow_point_face(vec3 delta) {
    vec3 a = abs(delta);
    if (a.x >= a.y && a.x >= a.z) return delta.x >= 0.0 ? 0 : 1;
    if (a.y >= a.z) return delta.y >= 0.0 ? 2 : 3;
    return delta.z >= 0.0 ? 4 : 5;
}

float shadow_layer(int layer, vec3 position, vec3 normal, float scale, vec3 toward_light) {
    vec4 meta = shadows.meta[layer];
    vec4 clip = shadows.matrices[layer] *
        vec4(position + normal * meta.z * scale + toward_light * meta.y, 1.0);
    if (clip.w <= 0.0) return 1.0;
    vec3 projected = clip.xyz / clip.w;
    // Clip y points up, texture rows down, on every backend (D18).
    vec2 uv = projected.xy * vec2(0.5, -0.5) + 0.5;
    if (projected.z < 0.0 || projected.z > 1.0 ||
        any(lessThan(uv, vec2(0.0))) || any(greaterThan(uv, vec2(1.0)))) return 1.0;
    if (meta.w < 0.5)
        return texture(sampler2DArrayShadow(shadow_texture, shadow_sampler), vec4(uv, float(layer), projected.z));
    vec2 texel = 1.0 / vec2(textureSize(sampler2DArrayShadow(shadow_texture, shadow_sampler), 0).xy);
    float result = 0.0;
    for (int y = -1; y <= 1; y++) {
        for (int x = -1; x <= 1; x++) {
            float weight = float((x == 0 ? 2 : 1) * (y == 0 ? 2 : 1));
            result += weight * texture(sampler2DArrayShadow(shadow_texture, shadow_sampler),
                vec4(uv + vec2(x, y) * texel, float(layer), projected.z));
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
    float visibility = shadow_layer(layer, position, normal, scale, toward_light);
    if (kind == 0 && layer < end - 1) {
        float far = shadows.meta[layer].x;
        float start = far * (1.0 - shadows.extra[layer].x);
        if (view_depth > start && far > start) {
            float next = shadow_layer(layer + 1, position, normal, scale, toward_light);
            visibility = mix(visibility, next, clamp((view_depth - start) / (far - start), 0.0, 1.0));
        }
    }
    return visibility;
}
