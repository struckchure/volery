// Port of bevy_pbr/src/render/pbr_fragment.wesl (Bevy 0.20.1):
// `pbr_input_from_standard_material` reads the StandardMaterial bindings
// and the mesh's interpolated values into a `PbrInput`. Materials that
// extend StandardMaterial call it, change the input, then light it with
// `pbr_functions`.
//
// The mesh flags come from the standard vertex stage's flat output at
// location 8 (`standard_material_vs`), because the mesh data is bound to
// the vertex stage only.
import pbr::render::pbr_types::{PbrInput, pbr_input_new};
import pbr::render::forward_io::VertexOutput;
import render::view::View;
import pbr::render::standard_material_functions;
@if(SCREEN_SPACE_AMBIENT_OCCLUSION) import pbr::ssao::utils::ssao_multibounce;
@if(SCREEN_SPACE_AMBIENT_OCCLUSION) import pbr::render::mesh_view_bindings::view_nearest_sampler;

// Sample types of the unfilterable bindings, here so that every program
// using `pbr_input_from_standard_material` (StandardMaterial and its
// extensions) gets them.
@image_sample_type physical_light_texture unfilterable_float
@image_sample_type lightmap_tex unfilterable_float
@sampler_type lightmap_smp nonfiltering
@image_sample_type anisotropy_tex unfilterable_float
@image_sample_type clearcoat_tex unfilterable_float
@image_sample_type clearcoat_roughness_tex unfilterable_float
@image_sample_type clearcoat_normal_tex unfilterable_float
@image_sample_type specular_color_tex unfilterable_float

layout(location = 8) flat in uint standard_mesh_flags;
// The mesh's linear transform (`standard_vertex`), for the thickness scale
// and the forward decal's tangent scale.
@if(STANDARD_MATERIAL_DIFFUSE_OR_SPECULAR_TRANSMISSION || FORWARD_DECAL) {
layout(location = 9) flat in vec3 standard_world_from_local_x;
layout(location = 10) flat in vec3 standard_world_from_local_y;
layout(location = 11) flat in vec3 standard_world_from_local_z;
}

// The camera's SSAO visibility (Bevy's `screen_space_ambient_occlusion_texture`,
// group 0): view 6, sampler 0 (spec §3.3).
@if(SCREEN_SPACE_AMBIENT_OCCLUSION) {
@image_sample_type screen_space_ambient_occlusion_texture unfilterable_float
layout(binding = 6) uniform texture2D screen_space_ambient_occlusion_texture;
}

// pbr_input_from_standard_material samples every StandardMaterial texture
// at this fragment. Lighting inputs (normal map, roughness, occlusion,
// extension maps, lightmap, emission) are read only for lit materials.
// pbr_input_from_standard_material_at replaces the vertex output's world
// position and uv (Bevy passes a modified `VertexOutput`; Volery's is an
// input block): `uv_offset` is added to the first uv set, as the forward
// decal does.
PbrInput pbr_input_from_standard_material_at(bool is_front, vec4 world_position, vec2 uv_offset) {
    PbrInput pbr_input = pbr_input_new();
    material_uv_shift = vec2(0.0);
    material_mesh_uv_offset = uv_offset;
    vec3 raw_n = vec3(0.0,0.0,1.0);
    vec4 tangent = vec4(1.0,0.0,0.0,1.0);
@if(VERTEX_NORMALS)
    raw_n = mesh.world_normal;
@if(VERTEX_TANGENTS)
    tangent = mesh.world_tangent;
    vec3 geometric_n = normalize(raw_n);
    vec3 raw_t = tangent.xyz, raw_b = tangent.w*cross(raw_n,raw_t);
    bool double_sided = standard_material.normal_occlusion.w>0.5;
    float face_sign = double_sided && !is_front ? -1.0 : 1.0;
    vec3 coat_n = geometric_n*face_sign;
    vec3 position = world_position.xyz;
    bool is_orthographic = abs(view.clip_from_view[3][3]-1.0)<0.0001;
    vec3 v = is_orthographic ?
        normalize(view.world_from_view[2].xyz) : normalize(view.world_position-position);
    bool has_depth_map = standard_material.uv_rows[13].w>0.5;
    if (has_depth_map) {
        vec3 Vt = -vec3(dot(v,raw_t),dot(v,raw_b),dot(v,raw_n));
        vec2 original = material_raw_uv(6);
        vec2 offset = material_parallax_uv(original,Vt)-original;
        mat2 transform = mat2(standard_material.uv_rows[12].x,standard_material.uv_rows[13].x,
            standard_material.uv_rows[12].y,standard_material.uv_rows[13].y);
        if (abs(determinant(transform))>0.0000001) material_uv_shift = inverse(transform)*offset;
    }
    vec4 color = standard_material.base_color*texture(sampler2D(base_tex,base_smp),material_uv(0),view.mip_bias);
@if(VERTEX_COLORS)
    color *= mesh.color;

    uint flags = uint(clamp(int(standard_material.alpha.y),0,7)) << 29u;
    bool unlit = standard_material.alpha.z>=0.5;
    if (unlit) flags |= STANDARD_MATERIAL_FLAGS_UNLIT_BIT;
    if (double_sided) flags |= STANDARD_MATERIAL_FLAGS_DOUBLE_SIDED_BIT;
    if (has_depth_map) flags |= STANDARD_MATERIAL_FLAGS_DEPTH_MAP_BIT;
    if (standard_material.extension_flags.y>0.5) flags |= STANDARD_MATERIAL_FLAGS_FOG_ENABLED_BIT;
    if (standard_material.surface.w>1.5) flags |= STANDARD_MATERIAL_FLAGS_A2C_MULTISAMPLE_BIT;
    if (standard_material.lightmap_info.w>0.5) flags |= STANDARD_MATERIAL_FLAGS_LIGHTMAP_BIT;
    pbr_input.material.base_color = color;
    pbr_input.material.alpha_cutoff = standard_material.alpha.x;
    pbr_input.material.flags = flags;
    pbr_input.frag_coord = gl_FragCoord;
    pbr_input.world_position = world_position;
    pbr_input.world_normal = geometric_n;
    pbr_input.is_orthographic = is_orthographic;
    pbr_input.flags = standard_mesh_flags;
    pbr_input.V = v;
    pbr_input.N = coat_n;
    pbr_input.clearcoat_N = coat_n;
    if (unlit) return pbr_input;

    vec3 n = coat_n;
    if (standard_material.uv_rows[7].w>0.5) {
        vec3 mapped = texture(sampler2D(normal_tex,normal_smp),material_uv(3),view.mip_bias).xyz*2.0-1.0;
        mapped.xy *= vec2(standard_material.normal_occlusion.x,
            standard_material.normal_occlusion.x*standard_material.normal_occlusion.y);
        mapped *= face_sign;
        n = normalize(raw_t*mapped.x+raw_b*mapped.y+raw_n*mapped.z);
    }
    float anisotropy = standard_material.extensions.x;
    float coat_strength = standard_material.extensions.z;
    float coat_pr = standard_material.extensions.w;
    vec2 aniso_direction = vec2(cos(standard_material.extensions.y),sin(standard_material.extensions.y));
    if (standard_material.uv_rows[17].w>0.5) {
        vec3 texel = material_extension_sample(0,material_uv(8)).rgb;
        vec2 direction = texel.rg*2.0-1.0;
        direction = dot(direction,direction)>0.0000001 ? normalize(direction) : vec2(1.0,0.0);
        aniso_direction = mat2(aniso_direction,aniso_direction.yx*vec2(-1.0,1.0))*direction;
        anisotropy = clamp(anisotropy*texel.b,0.0,1.0);
    }
    if (standard_material.uv_rows[19].w>0.5) coat_strength = clamp(coat_strength*material_extension_sample(1,material_uv(9)).r,0.0,1.0);
    if (standard_material.uv_rows[21].w>0.5) coat_pr *= material_extension_sample(2,material_uv(10)).g;
    if (standard_material.uv_rows[23].w>0.5) {
        vec3 mapped = material_extension_sample(3,material_uv(11)).xyz*2.0-1.0;
        mapped.xy *= vec2(standard_material.extension_flags.x,
            standard_material.extension_flags.x*standard_material.normal_occlusion.y);
        mapped *= face_sign;
        coat_n = normalize(raw_t*mapped.x+raw_b*mapped.y+raw_n*mapped.z);
    }
    vec3 aniso_t = normalize(raw_t*aniso_direction.x+raw_b*aniso_direction.y);
    vec3 aniso_b = normalize(cross(raw_n,aniso_t));
    vec4 mr = texture(sampler2D(metal_tex,metal_smp),material_uv(2),view.mip_bias);
    float pr = clamp(standard_material.surface.x*mr.g,0.089,1.0);
    float metallic = clamp(standard_material.surface.y*mr.b,0.0,1.0);
    vec3 reflectance = standard_material.surface.z*standard_material.specular.rgb;
    float specular_alpha = standard_material.uv_rows[11].w>0.5 ?
        texture(sampler2D(specular_tex,specular_smp),material_uv(5),view.mip_bias).a : 1.0;
    vec3 specular_color = standard_material.uv_rows[25].w>0.5 ?
        material_extension_sample(4,material_uv(12)).rgb : vec3(1.0);
    if (standard_material.specular.w<0.5) {
        if (standard_material.uv_rows[11].w>0.5) reflectance *= specular_alpha*0.5;
        reflectance *= specular_color;
    }
    vec3 dielectric_f0 = 0.16*reflectance*reflectance;
    if (standard_material.specular.w>0.5) dielectric_f0 *= specular_alpha*specular_color;
    float ao = mix(1.0,texture(sampler2D(occlusion_tex,occlusion_smp),material_uv(4),view.mip_bias).r,
        standard_material.normal_occlusion.z);

    pbr_input.N = n;
    pbr_input.clearcoat_N = coat_n;
    pbr_input.anisotropy_strength = anisotropy;
    pbr_input.anisotropy_T = aniso_t;
    pbr_input.anisotropy_B = aniso_b;
    pbr_input.material.perceptual_roughness = pr;
    pbr_input.material.metallic = metallic;
    pbr_input.material.clearcoat = coat_strength;
    pbr_input.material.clearcoat_perceptual_roughness = coat_pr;
    pbr_input.material.anisotropy_strength = anisotropy;
    pbr_input.dielectric_f0 = dielectric_f0;
    vec3 diffuse_occlusion = vec3(ao);
    float specular_occlusion = ao;
@if(SCREEN_SPACE_AMBIENT_OCCLUSION) {
    ivec2 ssao_tex_pos = ivec2(gl_FragCoord.xy - view.viewport.xy);
    float ssao = texelFetch(sampler2D(screen_space_ambient_occlusion_texture, view_nearest_sampler), ssao_tex_pos, 0).r;
    vec3 ssao_bounce = ssao_multibounce(ssao, pbr_input.material.base_color.rgb);
    diffuse_occlusion = min(diffuse_occlusion, ssao_bounce);
    // Use SSAO to estimate the specular occlusion.
    // Lagarde and Rousiers 2014, "Moving Frostbite to Physically Based Rendering"
    float ssao_pr = clamp(pr, 0.089, 1.0);
    float roughness = ssao_pr * ssao_pr;
    float NdotV = max(dot(n, v), 0.0001);
    specular_occlusion = clamp(pow(NdotV + ssao, exp2(-16.0 * roughness - 1.0)) - 1.0 + ssao, 0.0, 1.0);
}
    pbr_input.diffuse_occlusion = diffuse_occlusion;
    pbr_input.specular_occlusion = specular_occlusion;
    // Transmission (Bevy's): IOR and attenuation, the specular and diffuse
    // transmission and the thickness, scaled by the mesh's transform along
    // the normal (a squashed mesh is thinner). Bevy's transmission maps
    // need its `pbr_transmission_textures` feature, off by default; Volery
    // has no image unit for them (spec §3.3), so they are not sampled.
    pbr_input.material.ior = standard_material.transmission.w;
    pbr_input.material.attenuation_color = vec4(standard_material.attenuation.rgb, 1.0);
    pbr_input.material.attenuation_distance = standard_material.attenuation.w;
    if (standard_material.attenuation.w != 0.0)
        pbr_input.material.flags |= STANDARD_MATERIAL_FLAGS_ATTENUATION_ENABLED_BIT;
    pbr_input.material.specular_transmission = standard_material.transmission.x;
    pbr_input.material.diffuse_transmission = standard_material.transmission.y;
    float thickness = standard_material.transmission.z;
@if(STANDARD_MATERIAL_DIFFUSE_OR_SPECULAR_TRANSMISSION)
    thickness *= length(transpose(mat3(standard_world_from_local_x, standard_world_from_local_y,
        standard_world_from_local_z)) * geometric_n);
    pbr_input.material.thickness = thickness;
    if ((flags&STANDARD_MATERIAL_FLAGS_LIGHTMAP_BIT)!=0u)
        pbr_input.lightmap_light = material_lightmap_sample(material_uv(7));
    pbr_input.material.emissive = vec4(standard_material.emissive.rgb*
        texture(sampler2D(emissive_tex,emissive_smp),material_uv(1),view.mip_bias).rgb,standard_material.emissive.a);
    return pbr_input;
}

PbrInput pbr_input_from_standard_material(bool is_front) {
    return pbr_input_from_standard_material_at(is_front, mesh.world_position, vec2(0.0));
}
