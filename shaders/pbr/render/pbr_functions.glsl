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
// array, the environment array and lightmaps. Transmission is Bevy's: a
// second Lambertian lobe behind the surface for diffuse transmission
// (`STANDARD_MATERIAL_DIFFUSE_TRANSMISSION`), and screen-space refraction of
// the view transmission texture for specular transmission
// (`STANDARD_MATERIAL_SPECULAR_TRANSMISSION`, `pbr::transmission`).
// Tonemapping is the camera's post pass (scene-linear 3D views), so the
// post-lighting step applies fog, the HDR clamp and alpha premultiplication.
import pbr::render::pbr_types::{PbrInput, StandardMaterial};
import render::view::View;
import pbr::render::mesh_types::{MESH_FLAGS_SHADOW_RECEIVER_BIT, MESH_FLAGS_TRANSMITTED_SHADOW_RECEIVER_BIT};
import pbr::render::physical_lighting_bindings::PhysicalLightingParams;
import pbr::render::material_brdf::material_direct_brdf;
import pbr::render::lighting_functions::{lighting_f_ab, lighting_pow5, lighting_cluster_texel, lighting_mask_contains};
@if(CLUSTERED_FORWARD_DEBUG_Z_SLICES || CLUSTERED_FORWARD_DEBUG_CLUSTER_COMPLEXITY || CLUSTERED_FORWARD_DEBUG_CLUSTER_COHERENCY) {
import pbr::render::lighting_functions::{lighting_cluster_cell, lighting_cluster_light_count};
import pbr::render::utils::rand_f;
import render::maths::PI_2;
import render::color_operations::hsv_to_rgb;
}
import pbr::render::shadow_sampling::{shadow_visibility, cascade_debug_visualization};
import pbr::render::environment::{environment_lighting_full, environment_apply_fog, environment_transmitted_light};
@if(STANDARD_MATERIAL_DIFFUSE_OR_SPECULAR_TRANSMISSION)
import pbr::transmission::{specular_transmissive_light, transmitted_diffuse_light};
@if(CONTACT_SHADOWS && DEPTH_PREPASS) {
import render::globals::Globals;
import pbr::render::utils::interleaved_gradient_noise;
import pbr::render::view_transformations::position_world_to_ndc;
import pbr::ssr::raymarch::{DepthRayMarch, DepthRayMarchResult, depth_ray_march_new_from_depth, depth_ray_march_from_cs, depth_ray_march_to_ws, depth_ray_march_march};
}
import pbr::render::rect_light::rect_light;
import pbr::render::light_texture::light_texture_mask;
@if(IRRADIANCE_VOLUME)
import pbr::light_probe::irradiance_volume::irradiance_volume_light;
@if(ATMOSPHERE)
import pbr::atmosphere::view_transmittance::atmosphere_light_transmittance;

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

// cluster_debug_visualization is Bevy's (clustered_forward.wesl), on
// Volery's CPU clusters: CLUSTERED_FORWARD_DEBUG_Z_SLICES tints each z
// slice, CLUSTERED_FORWARD_DEBUG_CLUSTER_COMPLEXITY shades by the number
// of clustered lights in the fragment's cluster (Bevy counts its point and
// spot lights; Volery's cluster masks also hold rect lights), and
// CLUSTERED_FORWARD_DEBUG_CLUSTER_COHERENCY colours each cluster by a hash
// of Bevy's cluster index ((y from the top * x count + x) * z count + z).
// A view without clustering (one light list) is one cluster.
@if(CLUSTERED_FORWARD_DEBUG_Z_SLICES || CLUSTERED_FORWARD_DEBUG_CLUSTER_COMPLEXITY || CLUSTERED_FORWARD_DEBUG_CLUSTER_COHERENCY)
vec4 cluster_debug_visualization(vec4 input_color, vec3 position) {
    vec4 output_color = input_color;
    ivec4 found = lighting_cluster_cell(position,view.clip_from_world,view.view_from_world,physical_lighting.grid,physical_lighting.depth);
    ivec3 dims = found.w<0 ? ivec3(1) : ivec3(physical_lighting.grid.xyz);
    ivec4 cell = max(found,ivec4(0));
@if(CLUSTERED_FORWARD_DEBUG_Z_SLICES) {
    // NOTE: This debug mode visualizes the z-slices
    float cluster_overlay_alpha = 0.1;
    uint z_slice = uint(cell.z);
    // A hack to make the colors alternate a bit more
    if ((z_slice & 1u) == 1u) {
        z_slice = z_slice + uint(dims.z) / 2u;
    }
    vec3 slice_color_hsv = vec3(float(z_slice) / float(dims.z + 1) * PI_2, 1.0, 0.5);
    vec3 slice_color = hsv_to_rgb(slice_color_hsv);
    output_color = vec4((1.0 - cluster_overlay_alpha) * output_color.rgb + cluster_overlay_alpha * slice_color, output_color.a);
}
@if(CLUSTERED_FORWARD_DEBUG_CLUSTER_COMPLEXITY) {
    // NOTE: This debug mode visualizes the number of clusterable objects within
    // the cluster that contains the fragment. It shows a sort of cluster
    // complexity measure.
    float cluster_overlay_alpha = 0.1;
    float max_complexity_per_cluster = 64.0;
    int count = clamp(int(physical_lighting.ambient_count.w),0,256);
    int object_count = 0;
    if (found.w>=0) {
        int texel = found.w*4;
        vec4 m0 = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(texel%1024,1+texel/1024),0);
        vec4 m1 = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2((texel+1)%1024,1+(texel+1)/1024),0);
        vec4 m2 = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2((texel+2)%1024,1+(texel+2)/1024),0);
        vec4 m3 = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2((texel+3)%1024,1+(texel+3)/1024),0);
        object_count = lighting_cluster_light_count(m0,m1,m2,m3);
    } else if (physical_lighting.grid.w<0.5) {
        for (int i=0;i<count;i++) {
            if (texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(i*4,0),0).w>0.5) object_count++;
        }
    }
    output_color.r = (1.0 - cluster_overlay_alpha) * output_color.r + cluster_overlay_alpha *
        smoothstep(0.0, max_complexity_per_cluster, float(object_count));
    output_color.g = (1.0 - cluster_overlay_alpha) * output_color.g + cluster_overlay_alpha *
        (1.0 - smoothstep(0.0, max_complexity_per_cluster, float(object_count)));
}
@if(CLUSTERED_FORWARD_DEBUG_CLUSTER_COHERENCY) {
    // NOTE: Visualizes the cluster to which the fragment belongs
    float cluster_overlay_alpha = 0.1;
    uint rng = uint(((dims.y - 1 - cell.y) * dims.x + cell.x) * dims.z + cell.z);
    vec3 cluster_color_hsv = vec3(rand_f(rng) * PI_2, 1.0, 0.5);
    vec3 cluster_color = hsv_to_rgb(cluster_color_hsv);
    output_color = vec4((1.0 - cluster_overlay_alpha) * output_color.rgb + cluster_overlay_alpha * cluster_color, output_color.a);
}
    return output_color;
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
    float ior = in_.material.ior;
    float thickness = in_.material.thickness;
    float diffuse_transmission = in_.material.diffuse_transmission;
    float specular_transmission = in_.material.specular_transmission;
    vec3 specular_transmissive_color = specular_transmission*color.rgb;
    // Bevy's `calculate_diffuse_color`: diffuse strength falls with
    // metallicity and both transmissions.
    float diffuse_scale = (1.0-specular_transmission)*(1.0-diffuse_transmission);
    vec3 diffuse = color.rgb*(1.0-metallic)*diffuse_scale;
    // Diffuse transmission grows with diffuse_transmission, falls with
    // metallicity and specular transmission; its lobe sits `thickness`
    // behind the surface.
    vec3 diffuse_transmissive_color = color.rgb*(1.0-metallic)*(1.0-specular_transmission)*diffuse_transmission;
    vec3 diffuse_transmissive_lobe_world_position = position-in_.world_normal*thickness;
    vec3 transmitted_light = vec3(0.0);
@if(STANDARD_MATERIAL_DIFFUSE_TRANSMISSION)
    bool transmitted_shadows = (in_.flags&(MESH_FLAGS_SHADOW_RECEIVER_BIT|MESH_FLAGS_TRANSMITTED_SHADOW_RECEIVER_BIT))==(MESH_FLAGS_SHADOW_RECEIVER_BIT|MESH_FLAGS_TRANSMITTED_SHADOW_RECEIVER_BIT);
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
            // The transmitted lobe: inverted normal and view, F0 0,
            // roughness 1.
            @if(AREA_LIGHT_LUTS && STANDARD_MATERIAL_DIFFUSE_TRANSMISSION)
            transmitted_light += rect_light(p,d,r,s,diffuse_transmissive_lobe_world_position,-n,-v,diffuse_transmissive_color,vec3(0.0),1.0,-n,0.0,0.0);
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
        // A directional light through the atmosphere (Bevy's ATMOSPHERE
        // block): texel 3's x is its sun disk's angular size.
        vec3 atmosphere_transmittance = vec3(1.0);
        @if(ATMOSPHERE)
        if (p.w<0.5) atmosphere_transmittance = atmosphere_light_transmittance(position,l,s.x);
        float visibility = 1.0;
        if ((in_.flags&MESH_FLAGS_SHADOW_RECEIVER_BIT)!=0u)
            visibility = shadow_visibility(i,int(p.w),p.xyz,d.xyz,position,in_.world_normal,view_depth);
@if(CONTACT_SHADOWS && DEPTH_PREPASS)
        if (contact_shadow_enabled && (in_.flags&MESH_FLAGS_SHADOW_RECEIVER_BIT)!=0u && visibility>0.0 && mod(s.y,2.0)>0.5)
            visibility *= calculate_contact_shadow(position,in_.frag_coord.xy,l,contact_shadow_steps);
        vec3 light_contrib = material_direct_brdf(n,v,l,diffuse,f0,pr*pr,delta,p.w>0.5 ? s.w : 0.0,
            in_.anisotropy_T,in_.anisotropy_B,coat_n,anisotropy,coat_strength,coat_pr)*r.rgb*atmosphere_transmittance*attenuation;
        // Bevy's cascade debug view: directional lights only, before the
        // shadow factor.
        @if(DIRECTIONAL_LIGHT_SHADOW_MAP_DEBUG_CASCADES)
        if (p.w<0.5) light_contrib = cascade_debug_visualization(light_contrib,i,view_depth);
        radiance += light_contrib*visibility;
@if(STANDARD_MATERIAL_DIFFUSE_TRANSMISSION) {
        // The second Lambertian lobe (Bevy's transmissive lighting input):
        // the light seen from the lobe's position through the back face.
        vec3 t_delta = p.xyz-diffuse_transmissive_lobe_world_position, t_l = d.xyz;
        float t_attenuation = 1.0;
        if (p.w>0.5) {
            float t_dist2 = max(dot(t_delta,t_delta),0.0001);
            t_l = t_delta*inversesqrt(t_dist2);
            float t_falloff = max(1.0-pow(t_dist2*d.w,2.0),0.0);
            t_attenuation = t_falloff*t_falloff/t_dist2;
            if (p.w>1.5) t_attenuation *= pow(clamp(dot(-t_l,d.xyz)*r.w+s.x,0.0,1.0),2.0);
        }
        @if(LIGHT_TEXTURES)
        if (s.z>0.5) t_attenuation *= light_texture_mask(int(s.z)-1,int(p.w+0.5),diffuse_transmissive_lobe_world_position);
        float transmitted_shadow = 1.0;
        if (transmitted_shadows)
            transmitted_shadow = shadow_visibility(i,int(p.w),p.xyz,d.xyz,diffuse_transmissive_lobe_world_position,-in_.world_normal,view_depth);
        transmitted_light += transmitted_diffuse_light(-n,-v,t_l,diffuse_transmissive_color)*r.rgb*t_attenuation*transmitted_shadow;
}
    }
    // Transmitted ambient light (Bevy's `ambient_light` on the lobe: -N, -V,
    // NdotV 1, F0 0, roughness 1, no occlusion).
@if(STANDARD_MATERIAL_DIFFUSE_TRANSMISSION) {
    vec2 tda = lighting_f_ab(1.0,1.0);
    transmitted_light += (diffuse_transmissive_color*tda.x+tda.y)*physical_lighting.ambient_count.rgb;
}
    // Diffuse indirect light (Bevy's priority): lightmap, then irradiance
    // volumes, then the environment. A view with irradiance volumes takes
    // no environment diffuse light, as in Bevy.
    bool found_diffuse_indirect = lightmapped;
@if(IRRADIANCE_VOLUME) {
    if (!found_diffuse_indirect)
        radiance += irradiance_volume_light(position,n)*diffuse*in_.diffuse_occlusion;
    found_diffuse_indirect = true;
}
    radiance += environment_lighting_full(n,v,color.rgb,metallic,pr,dielectric_f0,in_.anisotropy_B,
        anisotropy,coat_n,coat_strength,coat_pr,in_.diffuse_occlusion,in_.specular_occlusion,found_diffuse_indirect,diffuse_scale,position);
    // The environment seen through the material: the view vector bent
    // through the thickness towards the exit point (Bevy's).
    vec3 specular_transmitted_environment_light = vec3(0.0);
@if(STANDARD_MATERIAL_DIFFUSE_OR_SPECULAR_TRANSMISSION) {
    vec3 transmitted_t = -normalize(v+refract(v,-n,1.0/ior)*thickness);
    vec3 transmitted_environment_diffuse, transmitted_environment_specular;
    environment_transmitted_light(position,n,transmitted_t,pr,transmitted_environment_diffuse,transmitted_environment_specular);
    @if(STANDARD_MATERIAL_DIFFUSE_TRANSMISSION)
    transmitted_light += transmitted_environment_diffuse*diffuse_transmissive_color;
    @if(STANDARD_MATERIAL_SPECULAR_TRANSMISSION)
    specular_transmitted_environment_light = transmitted_environment_specular*specular_transmissive_color;
}
    vec3 emission = in_.material.emissive.rgb;
    if (coat_strength>0.0) emission *= 1.0-coat_strength*(0.04+0.96*lighting_pow5(1.0-max(dot(coat_n,v),0.0)));
    emission *= color.a;
@if(STANDARD_MATERIAL_SPECULAR_TRANSMISSION) {
    // Bevy passes the view-space z, negative in front of the camera, as the
    // blur's depth.
    transmitted_light += specular_transmissive_light(in_.world_position,in_.frag_coord.xyz,-view_depth,n,v,f0,ior,thickness,pr,specular_transmissive_color,specular_transmitted_environment_light);
    if ((in_.material.flags&STANDARD_MATERIAL_FLAGS_ATTENUATION_ENABLED_BIT)!=0u && in_.material.attenuation_distance!=0.0) {
        // Beer's law.
        transmitted_light *= pow(in_.material.attenuation_color.rgb,vec3(thickness/in_.material.attenuation_distance));
    }
}
    radiance += transmitted_light;
    color.rgb = radiance*view.exposure+emission*mix(1.0,view.exposure,clamp(in_.material.emissive.a,0.0,1.0));
@if(CLUSTERED_FORWARD_DEBUG_Z_SLICES || CLUSTERED_FORWARD_DEBUG_CLUSTER_COMPLEXITY || CLUSTERED_FORWARD_DEBUG_CLUSTER_COHERENCY)
    color = cluster_debug_visualization(color,position);
    return color;
}

// fog_directional_scattering is the glow the directional lights add to the
// fog where the view direction lines up with them (the loop in Bevy's
// `apply_fog`): `pow(max(dot(view direction, direction to light), 0),
// exponent) * light colour * exposure`, cut where the light is shadowed (the
// view direction stands in for the surface normal in the shadow lookup).
// Zero when the fog's directional light colour has no strength.
vec3 fog_directional_scattering(vec3 view_to_world, float distance, vec3 position) {
    vec3 scattering = vec3(0.0);
    if (physical_lighting.environment_fog_directional_light_color.a<=0.0 || distance<=0.0) return scattering;
    vec3 direction = view_to_world/distance;
    float view_depth = -(view.view_from_world*vec4(position,1.0)).z;
    int count = clamp(int(physical_lighting.ambient_count.w),0,256);
    for (int i=0;i<count;i++) {
        vec4 p = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(i*4,0),0);
        if (p.w>0.5) continue; // directional lights only
        vec4 d = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(i*4+1,0),0);
        vec4 r = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(i*4+2,0),0);
        vec3 contribution = pow(max(dot(direction,d.xyz),0.0),physical_lighting.environment_fog_extinction.w)*r.rgb*view.exposure;
        scattering += contribution*shadow_visibility(i,0,p.xyz,d.xyz,position,-direction,view_depth);
    }
    return scattering;
}

// main_pass_post_lighting_processing applies distance fog, clamps to the
// half-float range and premultiplies alpha for the additive and multiply
// blend modes (additive also writes alpha 0).
vec4 main_pass_post_lighting_processing(PbrInput pbr_input, vec4 input_color) {
    vec4 color = input_color;
    if ((pbr_input.material.flags&STANDARD_MATERIAL_FLAGS_FOG_ENABLED_BIT)!=0u && physical_lighting.environment_fog_info.x>0.5) {
        vec3 view_to_world = pbr_input.world_position.xyz-view.world_position;
        float fog_distance = length(view_to_world);
        color.rgb = environment_apply_fog(color.rgb,fog_distance,fog_directional_scattering(view_to_world,fog_distance,pbr_input.world_position.xyz));
    }
    color.rgb = clamp(color.rgb,vec3(0.0),vec3(65504.0));
    uint mode = pbr_input.material.flags&STANDARD_MATERIAL_FLAGS_ALPHA_MODE_RESERVED_BITS;
    if (mode==STANDARD_MATERIAL_FLAGS_ALPHA_MODE_ADD || mode==STANDARD_MATERIAL_FLAGS_ALPHA_MODE_MULTIPLY)
        color.rgb *= color.a;
    if (mode==STANDARD_MATERIAL_FLAGS_ALPHA_MODE_ADD) color.a = 0.0;
    return color;
}

// This is the standard 4x4 ordered dithering pattern from [1], packed into
// bytes as Bevy packs it.
//
// [1]: https://en.wikipedia.org/wiki/Ordered_dithering#Threshold_map
@if(VISIBILITY_RANGE_DITHER)
const uvec4 DITHER_THRESHOLD_MAP = uvec4(
    0x0a020800u,
    0x060e040cu,
    0x09010b03u,
    0x050d070fu
);

// Processes a visibility range dither value and discards the fragment if
// needed.
//
// Visibility ranges, also known as HLODs, are crossfades between different
// levels of detail.
//
// The `dither` value ranges from [-16, 16]. When zooming out, positive values
// are used for meshes that are in the process of disappearing, while negative
// values are used for meshes that are in the process of appearing. In other
// words, when the camera is moving backwards, the `dither` value counts up from
// -16 to 0 when the object is fading in, stays at 0 while the object is
// visible, and then counts up to 16 while the object is fading out.
// Distinguishing between negative and positive values allows the dither
// patterns for different LOD levels of a single mesh to mesh together properly.
@if(VISIBILITY_RANGE_DITHER && VOLERY_FRAGMENT)
void visibility_range_dither(vec4 frag_coord, int dither) {
    // If `dither` is 0, the object is visible.
    if (dither == 0) {
        return;
    }

    // If `dither` is less than -15 or greater than 15, the object is culled.
    if (dither <= -16 || dither >= 16) {
        discard;
    }

    // Otherwise, check the dither pattern.
    uvec2 coords = uvec2(floor(frag_coord.xy)) % 4u;
    int threshold = int((DITHER_THRESHOLD_MAP[coords.y] >> (coords.x * 8u)) & 0xffu);
    if ((dither >= 0 && dither + threshold >= 16) || (dither < 0 && 1 + dither + threshold <= 0)) {
        discard;
    }
}
