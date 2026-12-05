// Full StandardMaterial UB3: 43 vec4s/688 bytes. No camera/light data clone.
// transmission: specular, diffuse, thickness, IOR; attenuation: colour rgb,
// distance (0 when Bevy's ATTENUATION_ENABLED is off: infinite distance).
layout(binding = 3) uniform StandardMaterialParams {
    vec4 base_color;
    vec4 alpha;
    vec4 surface;
    vec4 emissive;
    vec4 normal_occlusion;
    vec4 specular;
    vec4 uv_rows[26];
    vec4 extensions;
    vec4 parallax;
    vec4 lightmap_info;
    vec4 extension_flags;
    vec4 extra_samplers[5];
    vec4 transmission;
    vec4 attenuation;
} standard_material;

// Up to twelve material images, plus per-entity lightmap14. Together with
// light0, shadow1/environment2 this is at most sixteen active fragment images
// on GL. The five extension images are declared only when the material has
// them, as Bevy's `pbr_anisotropy_texture`, `pbr_multi_layer_material_textures`
// and `pbr_specular_textures` features gate them; a material without them
// leaves five GL 4.1 image units free.
// The lightmap is read with texelFetch, through the group-0 nearest sampler
// (slot 0); sampler slot 3 is the mesh group's vertex-stage sampler on GL
// 4.1 (pbr::render::deform_textures).
layout(binding = 20) uniform texture2D base_tex;
layout(binding = 21) uniform texture2D emissive_tex;
layout(binding = 22) uniform texture2D metal_tex;
layout(binding = 23) uniform texture2D normal_tex;
layout(binding = 24) uniform texture2D occlusion_tex;
layout(binding = 25) uniform texture2D specular_tex;
layout(binding = 26) uniform texture2D depth_tex;
@if(PBR_ANISOTROPY_TEXTURE_SUPPORTED)
layout(binding = 27) uniform texture2D anisotropy_tex;
@if(PBR_MULTI_LAYER_MATERIAL_TEXTURES_SUPPORTED)
layout(binding = 28) uniform texture2D clearcoat_tex;
@if(PBR_MULTI_LAYER_MATERIAL_TEXTURES_SUPPORTED)
layout(binding = 29) uniform texture2D clearcoat_roughness_tex;
@if(PBR_MULTI_LAYER_MATERIAL_TEXTURES_SUPPORTED)
layout(binding = 30) uniform texture2D clearcoat_normal_tex;
@if(PBR_SPECULAR_TEXTURES_SUPPORTED)
layout(binding = 31) uniform texture2D specular_color_tex;
layout(binding = 14) uniform texture2D lightmap_tex;
layout(binding = 6) uniform sampler base_smp;
layout(binding = 7) uniform sampler emissive_smp;
layout(binding = 8) uniform sampler metal_smp;
layout(binding = 9) uniform sampler normal_smp;
layout(binding = 10) uniform sampler occlusion_smp;
layout(binding = 11) uniform sampler specular_smp;
layout(binding = 4) uniform sampler depth_smp;
