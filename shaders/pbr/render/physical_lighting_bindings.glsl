// The per-view fragment block, 176 bytes, never a per-light uniform array:
// physical lighting (pbr), then the environment map and fog
// (environment_render). Uniform block 5 is left to material extensions
// (Bevy's extension bindings, Phase 11 T11d).
import pbr::render::mesh_view_bindings::view_nearest_sampler;
layout(binding = 6) uniform PhysicalLightingParams {
    vec4 ambient_count;
    vec4 grid;
    vec4 depth;
    vec4 reserved; // x: ambient affects lightmapped meshes
    vec4 environment_rotation;
    vec4 environment_map_info; // intensity, max authored mip, enabled, reflection probe count (pbr, T11s)
    vec4 environment_fog_color; // scene-linear RGB, opacity
    vec4 environment_fog_info; // 0 disabled / 1 linear / 2 exp / 3 exp2 / 4 atmospheric, start,end,density
    vec4 environment_fog_directional_light_color; // scene-linear RGB, strength
    vec4 environment_fog_extinction; // atmospheric extinction, directional light exponent
    vec4 environment_fog_inscattering; // atmospheric inscattering
} physical_lighting;
layout(binding = 0) uniform texture2D physical_light_texture;
