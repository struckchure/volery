// Port of bevy_pbr/src/deferred/types.wesl (Bevy 0.20.1): the G-buffer's
// flag bits and unorm packing helpers (desktop layout; Bevy's WebGL2 layout,
// which also packs depth, is not ported: GL 4.1 keeps the desktop one).
import pbr::render::mesh_types::MESH_FLAGS_SHADOW_RECEIVER_BIT;
import pbr::render::pbr_types::{STANDARD_MATERIAL_FLAGS_FOG_ENABLED_BIT, STANDARD_MATERIAL_FLAGS_UNLIT_BIT};

const uint DEFERRED_FLAGS_UNLIT_BIT = 1u << 0u;
const uint DEFERRED_FLAGS_FOG_ENABLED_BIT = 1u << 1u;
const uint DEFERRED_MESH_FLAGS_SHADOW_RECEIVER_BIT = 1u << 2u;

uint deferred_flags_from_mesh_material_flags(uint mesh_flags, uint mat_flags) {
    uint flags = 0u;
    if ((mesh_flags & MESH_FLAGS_SHADOW_RECEIVER_BIT) != 0u) flags |= DEFERRED_MESH_FLAGS_SHADOW_RECEIVER_BIT;
    if ((mat_flags & STANDARD_MATERIAL_FLAGS_FOG_ENABLED_BIT) != 0u) flags |= DEFERRED_FLAGS_FOG_ENABLED_BIT;
    if ((mat_flags & STANDARD_MATERIAL_FLAGS_UNLIT_BIT) != 0u) flags |= DEFERRED_FLAGS_UNLIT_BIT;
    return flags;
}

// x: mesh flags, y: material flags.
uvec2 mesh_material_flags_from_deferred_flags(uint deferred_flags) {
    uint mat_flags = 0u;
    uint mesh_flags = 0u;
    if ((deferred_flags & DEFERRED_MESH_FLAGS_SHADOW_RECEIVER_BIT) != 0u) mesh_flags |= MESH_FLAGS_SHADOW_RECEIVER_BIT;
    if ((deferred_flags & DEFERRED_FLAGS_FOG_ENABLED_BIT) != 0u) mat_flags |= STANDARD_MATERIAL_FLAGS_FOG_ENABLED_BIT;
    if ((deferred_flags & DEFERRED_FLAGS_UNLIT_BIT) != 0u) mat_flags |= STANDARD_MATERIAL_FLAGS_UNLIT_BIT;
    return uvec2(mesh_flags, mat_flags);
}

const float U12MAXF = 4095.0;

// pack_24bit_normal_and_flags: 12 bits per octahedral coordinate, 8 flag bits.
uint pack_24bit_normal_and_flags(vec2 octahedral_normal, uint flags) {
    uint unorm1 = uint(clamp(octahedral_normal.x, 0.0, 1.0) * U12MAXF + 0.5);
    uint unorm2 = uint(clamp(octahedral_normal.y, 0.0, 1.0) * U12MAXF + 0.5);
    return (unorm1 & 0xFFFu) | ((unorm2 & 0xFFFu) << 12u) | ((flags & 0xFFu) << 24u);
}

vec2 unpack_24bit_normal(uint packed) {
    uint unorm1 = packed & 0xFFFu;
    uint unorm2 = (packed >> 12u) & 0xFFFu;
    return vec2(float(unorm1) / U12MAXF, float(unorm2) / U12MAXF);
}

uint unpack_flags(uint packed) {
    return (packed >> 24u) & 0xFFu;
}

// Bevy's own unorm4x8 (WGSL's built-in rounds differently on some drivers).
vec4 unpack_unorm4x8_(uint v) {
    return vec4(float(v & 0xFFu), float((v >> 8u) & 0xFFu), float((v >> 16u) & 0xFFu),
        float((v >> 24u) & 0xFFu)) / 255.0;
}

uint pack_unorm4x8_(vec4 values) {
    uvec4 v = uvec4(clamp(values, vec4(0.0), vec4(1.0)) * 255.0 + 0.5);
    return (v.w << 24u) | (v.z << 16u) | (v.y << 8u) | v.x;
}
