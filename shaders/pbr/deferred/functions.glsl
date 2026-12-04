// Port of bevy_pbr/src/deferred/functions.wesl (Bevy 0.20.1): a PbrInput
// to the Rgba32Uint G-buffer and back. Volery's PbrInput carries
// `dielectric_f0` where Bevy's carries `material.reflectance`; the G-buffer
// stores Bevy's scalar reflectance (sqrt(F0 / 0.16), its luminance), so a
// specular tint is lost there as in Bevy. Emission is stored already scaled
// by the camera exposure weight (Volery's emissive.a), and unpacked with
// weight 0, so the lighting pass adds it unchanged.
import pbr::render::pbr_types::{PbrInput, pbr_input_new, STANDARD_MATERIAL_FLAGS_UNLIT_BIT, STANDARD_MATERIAL_FLAGS_LIGHTMAP_BIT};
import pbr::render::rgb9e5::{vec3_to_rgb9e5_, rgb9e5_to_vec3_};
import pbr::deferred::types;
import render::view::View;
import pbr::render::view_transformations::{position_ndc_to_world, frag_coord_to_ndc};
import render::utils::{octahedral_encode, octahedral_decode};

// The lighting pass id StandardMaterial writes (Bevy's default, 1).
const uint DEFAULT_PBR_DEFERRED_LIGHTING_PASS_ID = 1u;

uvec4 deferred_gbuffer_from_pbr_input(PbrInput in_) {
    vec3 rec_709_coeffs = vec3(0.2126, 0.7152, 0.0722);
    float diffuse_occlusion = dot(in_.diffuse_occlusion, rec_709_coeffs);
    float reflectance = sqrt(max(dot(in_.dielectric_f0, rec_709_coeffs), 0.0) / 0.16);
    uint clearcoat = uint(round(clamp(in_.material.clearcoat, 0.0, 1.0) * 15.0));
    uint clearcoat_perceptual_roughness =
        uint(round(clamp(in_.material.clearcoat_perceptual_roughness, 0.0, 0.5) * 30.0));
    float clearcoat_props = float(clearcoat | (clearcoat_perceptual_roughness << 4u)) / 255.0;
    uint props = pack_unorm4x8_(vec4(reflectance, in_.material.metallic, diffuse_occlusion, clearcoat_props));
    uint flags = deferred_flags_from_mesh_material_flags(in_.flags, in_.material.flags);
    vec2 octahedral_normal = octahedral_encode(normalize(in_.N));
    vec3 base_color_srgb = vec3(0.0);
    vec3 emissive = in_.material.emissive.rgb * mix(1.0, view.exposure, clamp(in_.material.emissive.a, 0.0, 1.0));
    if ((in_.material.flags & STANDARD_MATERIAL_FLAGS_UNLIT_BIT) != 0u) {
        emissive = in_.material.base_color.rgb;
    } else {
        base_color_srgb = pow(in_.material.base_color.rgb, vec3(1.0 / 2.2));
    }
    if ((in_.material.flags & STANDARD_MATERIAL_FLAGS_LIGHTMAP_BIT) != 0u) {
        vec3 diffuse_color = in_.material.base_color.rgb * (1.0 - in_.material.metallic);
        emissive += in_.lightmap_light * diffuse_color * view.exposure;
    }
    return uvec4(
        pack_unorm4x8_(vec4(base_color_srgb, in_.material.perceptual_roughness)),
        vec3_to_rgb9e5_(emissive),
        props,
        pack_24bit_normal_and_flags(octahedral_normal, flags));
}

PbrInput pbr_input_from_deferred_gbuffer(vec4 frag_coord, uvec4 gbuffer) {
    PbrInput pbr = pbr_input_new();
    uint flags = unpack_flags(gbuffer.a);
    uvec2 deferred_flags = mesh_material_flags_from_deferred_flags(flags);
    pbr.flags = deferred_flags.x;
    pbr.material.flags = deferred_flags.y;
    vec4 base_rough = unpack_unorm4x8_(gbuffer.r);
    pbr.material.perceptual_roughness = clamp(base_rough.a, 0.089, 1.0);
    vec3 emissive = rgb9e5_to_vec3_(gbuffer.g);
    if ((pbr.material.flags & STANDARD_MATERIAL_FLAGS_UNLIT_BIT) != 0u) {
        pbr.material.base_color = vec4(emissive, 1.0);
        pbr.material.emissive = vec4(vec3(0.0), 0.0);
    } else {
        pbr.material.base_color = vec4(pow(base_rough.rgb, vec3(2.2)), 1.0);
        pbr.material.emissive = vec4(emissive, 0.0);
    }
    vec4 props = unpack_unorm4x8_(gbuffer.b);
    uint clearcoat_props = uint(round(props.a * 255.0));
    pbr.dielectric_f0 = vec3(0.16 * props.r * props.r);
    pbr.material.clearcoat = float(clearcoat_props & 0x0Fu) / 15.0;
    pbr.material.clearcoat_perceptual_roughness = float(clearcoat_props >> 4u) / 30.0;
    pbr.material.metallic = props.g;
    pbr.diffuse_occlusion = vec3(props.b);
    pbr.specular_occlusion = props.b;
    vec3 N = octahedral_decode(unpack_24bit_normal(gbuffer.a));
    vec4 world_position = vec4(position_ndc_to_world(frag_coord_to_ndc(frag_coord)), 1.0);
    bool is_orthographic = abs(view.clip_from_view[3][3] - 1.0) < 0.0001;
    vec3 V = is_orthographic ? normalize(view.world_from_view[2].xyz) : normalize(view.world_position - world_position.xyz);
    pbr.frag_coord = frag_coord;
    pbr.world_normal = N;
    pbr.world_position = world_position;
    pbr.N = N;
    pbr.V = V;
    pbr.clearcoat_N = N;
    pbr.is_orthographic = is_orthographic;
    return pbr;
}
