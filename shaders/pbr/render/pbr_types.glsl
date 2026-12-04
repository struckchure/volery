// Port of bevy_pbr/src/render/pbr_types.wesl (Bevy 0.20.1): the
// per-fragment `StandardMaterial` values, Bevy's flag bits, `PbrInput` and
// their constructors. These are the values after texture sampling, not the
// uniform block (`standard_material_bindings`).
//
// Volery keeps two values Bevy recomputes during lighting, so the split
// shader gives the same pixels as the single function it replaced:
// `PbrInput.dielectric_f0` (F0 after the specular and specular-tint maps)
// and the alpha-to-coverage sample mode as a flag bit. The alpha-mode bits
// hold Bevy's alpha mode order (opaque 0 ... alpha-to-coverage 6).

const uint STANDARD_MATERIAL_FLAGS_BASE_COLOR_TEXTURE_BIT = 1u << 0u;
const uint STANDARD_MATERIAL_FLAGS_EMISSIVE_TEXTURE_BIT = 1u << 1u;
const uint STANDARD_MATERIAL_FLAGS_METALLIC_ROUGHNESS_TEXTURE_BIT = 1u << 2u;
const uint STANDARD_MATERIAL_FLAGS_OCCLUSION_TEXTURE_BIT = 1u << 3u;
const uint STANDARD_MATERIAL_FLAGS_DOUBLE_SIDED_BIT = 1u << 4u;
const uint STANDARD_MATERIAL_FLAGS_UNLIT_BIT = 1u << 5u;
const uint STANDARD_MATERIAL_FLAGS_FOG_ENABLED_BIT = 1u << 8u;
const uint STANDARD_MATERIAL_FLAGS_DEPTH_MAP_BIT = 1u << 9u;
const uint STANDARD_MATERIAL_FLAGS_ATTENUATION_ENABLED_BIT = 1u << 13u;
// Volery: alpha-to-coverage with more than one sample (alpha from fwidth).
const uint STANDARD_MATERIAL_FLAGS_A2C_MULTISAMPLE_BIT = 1u << 21u;
// Volery: the mesh has a baked lightmap.
const uint STANDARD_MATERIAL_FLAGS_LIGHTMAP_BIT = 1u << 22u;
const uint STANDARD_MATERIAL_FLAGS_ALPHA_MODE_RESERVED_BITS = 7u << 29u;
const uint STANDARD_MATERIAL_FLAGS_ALPHA_MODE_OPAQUE = 0u << 29u;
const uint STANDARD_MATERIAL_FLAGS_ALPHA_MODE_MASK = 1u << 29u;
const uint STANDARD_MATERIAL_FLAGS_ALPHA_MODE_BLEND = 2u << 29u;
const uint STANDARD_MATERIAL_FLAGS_ALPHA_MODE_PREMULTIPLIED = 3u << 29u;
const uint STANDARD_MATERIAL_FLAGS_ALPHA_MODE_ADD = 4u << 29u;
const uint STANDARD_MATERIAL_FLAGS_ALPHA_MODE_MULTIPLY = 5u << 29u;
const uint STANDARD_MATERIAL_FLAGS_ALPHA_MODE_ALPHA_TO_COVERAGE = 6u << 29u;

struct StandardMaterial {
    vec4 base_color;
    // rgb: emitted radiance after the emissive map; a: how much the camera's
    // exposure applies to it (Bevy's `emissive_exposure_weight`).
    vec4 emissive;
    vec4 attenuation_color;
    float perceptual_roughness;
    float metallic;
    float clearcoat;
    float clearcoat_perceptual_roughness;
    float anisotropy_strength;
    float diffuse_transmission;
    float specular_transmission;
    float thickness;
    float ior;
    float attenuation_distance;
    uint flags;
    float alpha_cutoff;
};

StandardMaterial standard_material_new() {
    StandardMaterial material;
    material.base_color = vec4(1.0);
    material.emissive = vec4(0.0,0.0,0.0,1.0);
    material.perceptual_roughness = 0.5;
    material.metallic = 0.0;
    material.clearcoat = 0.0;
    material.clearcoat_perceptual_roughness = 0.0;
    material.anisotropy_strength = 0.0;
    material.diffuse_transmission = 0.0;
    material.specular_transmission = 0.0;
    material.thickness = 0.0;
    material.ior = 1.5;
    material.attenuation_distance = 1.0;
    material.attenuation_color = vec4(1.0);
    material.flags = STANDARD_MATERIAL_FLAGS_ALPHA_MODE_OPAQUE;
    material.alpha_cutoff = 0.5;
    return material;
}

struct PbrInput {
    StandardMaterial material;
    // Ambient occlusion from the occlusion map (later also SSAO).
    vec3 diffuse_occlusion;
    float specular_occlusion;
    vec4 frag_coord;
    vec4 world_position;
    // The interpolated geometric normal, normalized, not flipped for back
    // faces (shadow normal bias reads it).
    vec3 world_normal;
    // Shading normal: normal-mapped and flipped for double-sided back faces.
    vec3 N;
    vec3 V;
    vec3 lightmap_light;
    vec3 clearcoat_N;
    float anisotropy_strength;
    vec3 anisotropy_T;
    vec3 anisotropy_B;
    bool is_orthographic;
    // The mesh's MESH_FLAGS_* bits.
    uint flags;
    // Volery: dielectric F0 after the specular and specular-tint maps.
    vec3 dielectric_f0;
};

PbrInput pbr_input_new() {
    PbrInput pbr_input;
    pbr_input.material = standard_material_new();
    pbr_input.diffuse_occlusion = vec3(1.0);
    pbr_input.specular_occlusion = 1.0;
    pbr_input.frag_coord = vec4(0.0,0.0,0.0,1.0);
    pbr_input.world_position = vec4(0.0,0.0,0.0,1.0);
    pbr_input.world_normal = vec3(0.0,0.0,1.0);
    pbr_input.N = vec3(0.0,0.0,1.0);
    pbr_input.V = vec3(1.0,0.0,0.0);
    pbr_input.lightmap_light = vec3(0.0);
    pbr_input.clearcoat_N = vec3(0.0);
    pbr_input.anisotropy_strength = 0.0;
    pbr_input.anisotropy_T = vec3(0.0);
    pbr_input.anisotropy_B = vec3(0.0);
    pbr_input.is_orthographic = false;
    pbr_input.flags = 0u;
    pbr_input.dielectric_f0 = vec3(0.04);
    return pbr_input;
}
