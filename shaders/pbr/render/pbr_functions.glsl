// Port of the forward part of bevy_pbr/src/render/pbr_functions.wesl
// (Bevy 0.20.1): `alpha_discard`, `apply_pbr_lighting` and
// `main_pass_post_lighting_processing`, in Bevy's order:
//
//     PbrInput pbr_input = pbr_input_from_standard_material(gl_FrontFacing);
//     pbr_input.material.base_color = alpha_discard(pbr_input.material, pbr_input.material.base_color);
//     vec4 color = apply_pbr_lighting(pbr_input); // unless unlit
//     color = main_pass_post_lighting_processing(pbr_input, color);
//
// Lighting is Volery's physical path: CPU-clustered lights from the view's
// light texture (rect lights among them, with `AREA_LIGHT_LUTS`), the shadow
// array, the environment array and lightmaps.
// Tonemapping is the camera's post pass (scene-linear 3D views), so the
// post-lighting step applies fog, the HDR clamp and alpha premultiplication.
import pbr::render::pbr_types::{PbrInput, StandardMaterial};
import render::view::View;
import pbr::render::mesh_types::MESH_FLAGS_SHADOW_RECEIVER_BIT;
import pbr::render::physical_lighting_bindings::PhysicalLightingParams;
import pbr::render::material_brdf::material_direct_brdf;
import pbr::render::lighting_functions::{lighting_f_ab, lighting_pow5, lighting_cluster_texel, lighting_mask_contains};
import pbr::render::shadow_sampling::shadow_visibility;
import pbr::render::environment::{environment_lighting_full, environment_apply_fog};
@if(CONTACT_SHADOWS && DEPTH_PREPASS) {
import render::globals::Globals;
import pbr::render::utils::interleaved_gradient_noise;
import pbr::render::view_transformations::position_world_to_ndc;
import pbr::ssr::raymarch::{DepthRayMarch, DepthRayMarchResult, depth_ray_march_new_from_depth, depth_ray_march_from_cs, depth_ray_march_to_ws, depth_ray_march_march};
}
import pbr::render::rect_light::rect_light;
import pbr::render::light_texture::light_texture_mask;

// alpha_discard applies the material's alpha mode to `output_color`:
// opaque and mask write alpha 1, mask discards below the cutoff,
// multisampled alpha-to-coverage turns alpha into coverage.
vec4 alpha_discard(StandardMaterial material, vec4 output_color) {
    vec4 color = output_color;
    uint mode = material.flags&STANDARD_MATERIAL_FLAGS_ALPHA_MODE_RESERVED_BITS;
    bool a2c_multisample = (material.flags&STANDARD_MATERIAL_FLAGS_A2C_MULTISAMPLE_BIT)!=0u;
    bool a2c = mode==STANDARD_MATERIAL_FLAGS_ALPHA_MODE_ALPHA_TO_COVERAGE;
    bool mask = mode==STANDARD_MATERIAL_FLAGS_ALPHA_MODE_MASK || (a2c && !a2c_multisample);
    if (mask && color.a<material.alpha_cutoff) discard;
    if (mode==STANDARD_MATERIAL_FLAGS_ALPHA_MODE_OPAQUE || mask) color.a = 1.0;
    if (a2c && a2c_multisample)
        color.a = clamp((color.a-material.alpha_cutoff)/max(fwidth(color.a),0.0001)+0.5,0.0,1.0);
    return color;
}

@if(CONTACT_SHADOWS && DEPTH_PREPASS)
// calculate_contact_shadow marches the depth prepass from `world_position`
// towards the light (Bevy's): 1 lit, 0 occluded, a soft edge by how far the
// ray penetrates the occluder. Settings: `physical_lighting.reserved.yzw`
// (steps, thickness, length). Bevy's STBN blue noise is a build feature;
// Volery takes its default, interleaved gradient noise.
float calculate_contact_shadow(vec3 world_position, vec2 frag_coord, vec3 light_dir, uint contact_shadow_steps) {
    float noise = interleaved_gradient_noise(frag_coord, uint(globals.frame_count));
    vec2 depth_size = vec2(textureSize(sampler2D(prepass_depth_texture, view_nearest_sampler), 0));
    DepthRayMarch rm = depth_ray_march_new_from_depth(depth_size);
    depth_ray_march_from_cs(rm, position_world_to_ndc(world_position));
    depth_ray_march_to_ws(rm, world_position + light_dir * physical_lighting.reserved.w);
    rm.linear_steps = contact_shadow_steps;
    rm.depth_thickness_linear_z = physical_lighting.reserved.z;
    rm.march_behind_surfaces = true;
    rm.jitter = noise;
    DepthRayMarchResult rm_result = depth_ray_march_march(rm);
    if (rm_result.hit) {
        return clamp((rm_result.hit_penetration_frac - 0.5) / (1.0 - 0.5), 0.0, 1.0);
    }
    return 1.0;
}

// apply_pbr_lighting returns the exposed scene radiance of a lit material:
// ambient, lightmap, clustered lights with shadows, environment, emission.
vec4 apply_pbr_lighting(PbrInput in_) {
    vec4 color = in_.material.base_color;
    vec3 n = in_.N, v = in_.V;
    vec3 position = in_.world_position.xyz;
    float pr = in_.material.perceptual_roughness;
    float metallic = in_.material.metallic;
    float anisotropy = in_.anisotropy_strength;
    float coat_strength = in_.material.clearcoat;
    float coat_pr = in_.material.clearcoat_perceptual_roughness;
    vec3 coat_n = in_.clearcoat_N;
    vec3 diffuse = color.rgb*(1.0-metallic);
    vec3 dielectric_f0 = in_.dielectric_f0;
    vec3 f0 = mix(dielectric_f0,color.rgb,metallic);
    float nv = max(dot(n,v),0.0001);
    vec2 da = lighting_f_ab(1.0,nv), sa = lighting_f_ab(pr,nv);
    // Ambient (Bevy's `ambient_light`): diffuse occlusion on the diffuse
    // term, specular occlusion on the specular one (equal unless SSAO).
    vec3 radiance = ((diffuse*da.x+da.y)*in_.diffuse_occlusion+(f0*sa.x+sa.y)*clamp(dot(f0,vec3(16.5)),0.0,1.0)*in_.specular_occlusion)*physical_lighting.ambient_count.rgb;
    bool lightmapped = (in_.material.flags&STANDARD_MATERIAL_FLAGS_LIGHTMAP_BIT)!=0u;
    if (lightmapped) {
        if (physical_lighting.reserved.x<0.5) radiance = vec3(0.0);
        radiance += in_.lightmap_light*diffuse;
    }
    float view_depth = -(view.view_from_world*vec4(position,1.0)).z;
    int count = clamp(int(physical_lighting.ambient_count.w),0,256);
@if(CONTACT_SHADOWS && DEPTH_PREPASS)
    uint contact_shadow_steps = uint(max(physical_lighting.reserved.y,0.0));
@if(CONTACT_SHADOWS && DEPTH_PREPASS)
    bool contact_shadow_enabled = contact_shadow_steps>0u;
    for (int i=0;i<count;i++) {
        vec4 p = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(i*4,0),0);
        if (p.w>0.5 && physical_lighting.grid.w>0.5) {
            ivec2 coord = lighting_cluster_texel(i,count,position,view.clip_from_world,view.view_from_world,physical_lighting.grid,physical_lighting.depth);
            if (coord.x<0 || coord.y<1 || coord.y>=textureSize(sampler2D(physical_light_texture,view_nearest_sampler),0).y) continue;
            if (!lighting_mask_contains(texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),coord,0),i,count)) continue;
        }
        vec4 d = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(i*4+1,0),0);
        vec4 r = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(i*4+2,0),0);
        vec4 s = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(i*4+3,0),0);
        if (p.w>2.5) {
            // Rect lights (Bevy's loop after the directional lights; the
            // order of a sum does not matter). No shadows.
            @if(AREA_LIGHT_LUTS)
            radiance += rect_light(p,d,r,s,position,n,v,diffuse,f0,pr,coat_n,coat_strength,coat_pr);
            continue;
        }
        vec3 delta = p.xyz-position, l = d.xyz;
        float attenuation = 1.0;
        if (p.w>0.5) {
            float dist2 = max(dot(delta,delta),0.0001);
            l = delta*inversesqrt(dist2);
            float falloff = max(1.0-pow(dist2*d.w,2.0),0.0);
            attenuation = falloff*falloff/dist2;
            if (p.w>1.5) attenuation *= pow(clamp(dot(-l,d.xyz)*r.w+s.x,0.0,1.0),2.0);
        }
        // The light's texture mask (Bevy's `texture_sample`), when it has one.
        @if(LIGHT_TEXTURES)
        if (s.z>0.5) attenuation *= light_texture_mask(int(s.z)-1,int(p.w+0.5),position);
        float visibility = 1.0;
        if ((in_.flags&MESH_FLAGS_SHADOW_RECEIVER_BIT)!=0u)
            visibility = shadow_visibility(i,int(p.w),p.xyz,d.xyz,position,in_.world_normal,view_depth);
@if(CONTACT_SHADOWS && DEPTH_PREPASS)
        if (contact_shadow_enabled && (in_.flags&MESH_FLAGS_SHADOW_RECEIVER_BIT)!=0u && visibility>0.0 && s.y>0.5)
            visibility *= calculate_contact_shadow(position,in_.frag_coord.xy,l,contact_shadow_steps);
        radiance += material_direct_brdf(n,v,l,diffuse,f0,pr*pr,delta,p.w>0.5 ? s.w : 0.0,
            in_.anisotropy_T,in_.anisotropy_B,coat_n,anisotropy,coat_strength,coat_pr)*r.rgb*attenuation*visibility;
    }
    radiance += environment_lighting_full(n,v,color.rgb,metallic,pr,dielectric_f0,in_.anisotropy_B,
        anisotropy,coat_n,coat_strength,coat_pr,in_.diffuse_occlusion,in_.specular_occlusion,lightmapped);
    vec3 emission = in_.material.emissive.rgb;
    if (coat_strength>0.0) emission *= 1.0-coat_strength*(0.04+0.96*lighting_pow5(1.0-max(dot(coat_n,v),0.0)));
    emission *= color.a;
    color.rgb = radiance*view.exposure+emission*mix(1.0,view.exposure,clamp(in_.material.emissive.a,0.0,1.0));
    return color;
}

// main_pass_post_lighting_processing applies distance fog, clamps to the
// half-float range and premultiplies alpha for the additive and multiply
// blend modes (additive also writes alpha 0).
vec4 main_pass_post_lighting_processing(PbrInput pbr_input, vec4 input_color) {
    vec4 color = input_color;
    if ((pbr_input.material.flags&STANDARD_MATERIAL_FLAGS_FOG_ENABLED_BIT)!=0u)
        color.rgb = environment_apply_fog(color.rgb,length(view.world_position-pbr_input.world_position.xyz),view.exposure);
    color.rgb = clamp(color.rgb,vec3(0.0),vec3(65504.0));
    uint mode = pbr_input.material.flags&STANDARD_MATERIAL_FLAGS_ALPHA_MODE_RESERVED_BITS;
    if (mode==STANDARD_MATERIAL_FLAGS_ALPHA_MODE_ADD || mode==STANDARD_MATERIAL_FLAGS_ALPHA_MODE_MULTIPLY)
        color.rgb *= color.a;
    if (mode==STANDARD_MATERIAL_FLAGS_ALPHA_MODE_ADD) color.a = 0.0;
    return color;
}
