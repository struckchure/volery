// Canonical per-view physical ABI: 64 bytes, never a per-light uniform array.
layout(binding = 6) uniform PhysicalLightingParams {
    vec4 ambient_count;
    vec4 grid;
    vec4 depth;
    vec4 reserved; // x: ambient affects lightmapped meshes
} physical_lighting;
layout(binding = 0) uniform texture2D physical_light_texture;
layout(binding = 0) uniform sampler physical_light_sampler;
