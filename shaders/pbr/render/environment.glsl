// Receiver ABI: view2/sampler2; its four std140 vec4s are the second half of
// the per-view fragment block 6 (physical_lighting_bindings).
// Fixed superset roots must bind a black twelve-layer fallback when disabled.
// Returns scene radiance; exposure/tone/alpha remain the Standard root's job.
import environment::cube::{environment_cube_address, environment_rotate};

import pbr::render::physical_lighting_bindings::PhysicalLightingParams;
layout(binding = 2) uniform texture2DArray environment_texture;
layout(binding = 2) uniform sampler environment_sampler;

vec3 environment_sample(vec3 direction, float layer_offset, float lod) {
    vec3 address = environment_cube_address(environment_rotate(direction,physical_lighting.environment_rotation));
    address.z += layer_offset;
    return textureLod(sampler2DArray(environment_texture,environment_sampler),address,lod).rgb;
}

// environment_probe_sample samples the view's probe array at `layer_offset`
// in probe space (no view rotation: Bevy rotates only the view's map).
vec3 environment_probe_sample(vec3 direction, float layer_offset, float lod) {
    vec3 address = environment_cube_address(direction);
    address.z += layer_offset;
    return textureLod(sampler2DArray(environment_texture,environment_sampler),address,lod).rgb;
}

// light_probe_sample_dir is Bevy's `compute_cubemap_sample_dir`: the
// direction in probe space, parallax-corrected by intersecting the ray with
// the correction box (half extents `bounds.xyz`, on when `bounds.w` is 1).
vec3 light_probe_sample_dir(vec3 world_origin, vec3 world_direction, mat4 light_from_world, vec4 bounds) {
    if (bounds.w > 0.5) {
        vec3 origin = (light_from_world*vec4(world_origin,1.0)).xyz;
        vec3 direction = (light_from_world*vec4(world_direction,0.0)).xyz;
        vec3 t0 = (-bounds.xyz-origin)/direction;
        vec3 t1 = (bounds.xyz-origin)/direction;
        // Forward intersections only (Bevy's FLOAT_MAX for the others).
        t0 = mix(vec3(3.40282347e+38),t0,greaterThanEqual(t0,vec3(0.0)));
        t1 = mix(vec3(3.40282347e+38),t1,greaterThanEqual(t1,vec3(0.0)));
        vec3 t_min = min(t0,t1);
        return origin+direction*min(min(t_min.x,t_min.y),t_min.z);
    }
    return (light_from_world*vec4(world_direction,0.0)).xyz;
}

// environment_radiances is Bevy's `compute_radiances`: the irradiance along
// `n` and the radiance along `r` (at `lod`) at world position `P`, blended
// over the view's reflection probes that contain `P` by their falloff
// weights, the view's environment map filling in up to a total weight of 1,
// then normalised by the total. With no probes it is the view's map. The
// probes' records are the light texture's last row (reflection_probe.v),
// their count `environment_map_info.w`; intensities are applied here.
void environment_radiances(vec3 P, vec3 n, vec3 r, float lod, out vec3 irradiance, out vec3 radiance) {
    irradiance = vec3(0.0);
    radiance = vec3(0.0);
    float total_weight = 0.0;
    // Reflection probes; irradiance volumes count in sixteens.
    int count = int(physical_lighting.environment_map_info.w+0.5)%16;
    if (count>0) {
        int row = textureSize(sampler2D(physical_light_texture,view_nearest_sampler),0).y-1;
        for (int i=0;i<count;i++) {
            vec4 r0 = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(i*8,row),0);
            vec4 r1 = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(i*8+1,row),0);
            vec4 r2 = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(i*8+2,row),0);
            vec4 falloff_intensity = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(i*8+3,row),0);
            vec4 bounds = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(i*8+4,row),0);
            vec4 layers = texelFetch(sampler2D(physical_light_texture,view_nearest_sampler),ivec2(i*8+5,row),0);
            mat4 light_from_world = transpose(mat4(r0,r1,r2,vec4(0.0,0.0,0.0,1.0)));
            vec3 probe_space_pos = (light_from_world*vec4(P,1.0)).xyz;
            vec3 falloff = max(falloff_intensity.xyz,vec3(0.0001));
            vec3 axis_weights = clamp((1.0-2.0*abs(probe_space_pos))/(2.0*falloff),0.0,1.0);
            float weight = min(min(axis_weights.x,axis_weights.y),axis_weights.z);
            if (weight==0.0) continue;
            float scale = falloff_intensity.w*weight;
            irradiance += environment_probe_sample(light_probe_sample_dir(P,n,light_from_world,bounds),layers.x,0.0)*scale;
            radiance += environment_probe_sample(light_probe_sample_dir(P,r,light_from_world,bounds),layers.x+6.0,lod)*scale;
            total_weight += weight;
        }
    }
    if (total_weight<0.9999 && physical_lighting.environment_map_info.z>0.5) {
        float scale = physical_lighting.environment_map_info.x*(1.0-total_weight);
        irradiance += environment_sample(n,0.0,0.0)*scale;
        radiance += environment_sample(r,6.0,lod)*scale;
        total_weight = 1.0;
    }
    if (total_weight!=0.0) {
        irradiance /= total_weight;
        radiance /= total_weight;
    }
}

// Analytic DFG fit, shared convention with physical lighting's lighting_f_ab.
vec2 environment_dfg(float pr, float nv) {
    vec4 r = pr*vec4(-1.0,-0.0275,-0.572,0.022)+vec4(1.0,0.0425,1.04,-0.04);
    float a = min(r.x*r.x,exp2(-9.28*nv))*r.x+r.y;
    return max(vec2(-1.04,1.04)*a+r.zw,vec2(0.00005));
}

float environment_pow5(float x) {
    float x2 = x*x;
    return x2*x2*x;
}

// Full archived environment path. Caller supplies textured dielectric F0 and
// the anisotropy bitangent / coat normal in world space, after normal mapping.
// `diffuse_scale` is Bevy's `calculate_diffuse_color` factor for
// transmission, (1 - specular_transmission) * (1 - diffuse_transmission).
// `position` is the fragment's world position, for reflection probes.
vec3 environment_lighting_full(vec3 n, vec3 v, vec3 base, float m, float pr, vec3 dielectric_f0, vec3 aniso_b, float anisotropy, vec3 coat_n, float coat_strength, float coat_pr, vec3 diffuse_occlusion, float specular_occlusion, bool lightmapped, float diffuse_scale, vec3 position) {
    if (physical_lighting.environment_map_info.z < 0.5 && physical_lighting.environment_map_info.w < 0.5) return vec3(0.0);
    m = clamp(m,0.0,1.0);
    pr = clamp(pr,0.089,1.0);
    float nv = max(dot(n,v),0.0001);
    vec3 f0 = mix(dielectric_f0,base,m);
    vec2 sa = environment_dfg(pr,nv);
    vec3 env_n = n;
    vec3 reflection = reflect(-v,n);
    if (anisotropy > 0.0) {
        vec3 bent = normalize(cross(cross(aniso_b,v),aniso_b));
        float bend = 1.0-anisotropy*(1.0-pr*pr);
        env_n = normalize(mix(bent,n,pow(bend,4.0)));
        reflection = normalize(mix(reflect(-v,env_n),env_n,pow(pr,4.0)));
    }
    // Diffuse authored irradiance already includes / PI. Both carry the
    // maps' intensities.
    vec3 irradiance, radiance;
    environment_radiances(position,env_n,reflection,pr*physical_lighting.environment_map_info.y,irradiance,radiance);
    vec3 diffuse = base*(1.0-m)*diffuse_scale;
    // Preserve archived pbr.glsl's split-sum multiscattering energy partition.
    // Do not reuse the ambient approximation or direct-light compensation here:
    // a white furnace needs ss + ms + (1 - ss - ms) = 1.
    float spec_occ = clamp(dot(f0,vec3(16.5)),0.0,1.0);
    float Ems = 1.0-(sa.x+sa.y);
    vec3 die_ss = (dielectric_f0*sa.x+sa.y)*spec_occ;
    vec3 met_ss = (base*sa.x+sa.y)*spec_occ;
    vec3 die_avg = dielectric_f0+(1.0-dielectric_f0)/21.0;
    vec3 met_avg = base+(1.0-base)/21.0;
    vec3 die_ms = die_ss*die_avg/(1.0-Ems*die_avg)*Ems;
    vec3 met_ms = met_ss*met_avg/(1.0-Ems*met_avg)*Ems;
    vec3 env_diffuse = lightmapped ? vec3(0.0) :
        (mix(die_ms,met_ms,m)+diffuse*(1.0-die_ss-die_ms))*irradiance;
    vec3 env_specular = mix(die_ss,met_ss,m)*radiance;
    if (coat_strength > 0.0) {
        float coat_f = coat_strength*(0.04+0.96*environment_pow5(1.0-max(dot(coat_n,v),0.0)));
        vec3 coat_irradiance, coat_radiance;
        environment_radiances(position,coat_n,reflect(-v,coat_n),
            clamp(coat_pr,0.089,1.0)*physical_lighting.environment_map_info.y,coat_irradiance,coat_radiance);
        env_diffuse *= 1.0-coat_f;
        env_specular = env_specular*pow(1.0-coat_f,2.0)+coat_radiance*coat_f;
    }
    // Bevy's environment_map_light: diffuse occlusion on the diffuse lobe,
    // specular occlusion on the specular one.
    return env_diffuse*diffuse_occlusion+env_specular*specular_occlusion;
}

// Scalar compatibility path shares the same energy rule; no duplicate formulas.
vec3 environment_lighting(vec3 n, vec3 v, vec3 base, float metallic, float perceptual_roughness, float reflectance) {
    return environment_lighting_full(n,v,base,metallic,perceptual_roughness,
        vec3(0.16*reflectance*reflectance),vec3(0.0),0.0,n,0.0,1.0,vec3(1.0),1.0,false,1.0,vec3(0.0));
}

// environment_transmitted_light is Bevy's `environment_map_light` with the
// transmitted-environment input of `apply_pbr_lighting`: normal -N,
// reflection T (the refracted exit direction), NdotV 1, F0 1, metallic 0,
// diffuse colour 1 and F_ab (0.1, 0.1). Its split-sum terms then reduce to
// constants: Ess = 0.2, FssEss = 0.2, Fms * Ems = 0.8 and kD = 0, so the
// diffuse part is 0.8 * irradiance(-N) and the specular part
// 0.2 * radiance(T); the caller weights them by its transmissive colours.
void environment_transmitted_light(vec3 position, vec3 n, vec3 t, float pr, out vec3 diffuse, out vec3 specular) {
    diffuse = vec3(0.0);
    specular = vec3(0.0);
    if (physical_lighting.environment_map_info.z < 0.5 && physical_lighting.environment_map_info.w < 0.5) return;
    vec3 irradiance, radiance;
    environment_radiances(position,-n,t,pr*physical_lighting.environment_map_info.y,irradiance,radiance);
    diffuse = 0.8*irradiance;
    specular = 0.2*radiance;
}

// Distance fog (Bevy's `fog.wesl`; formulas from the Direct3D 9 fog
// formulas, Catlike Coding's rendering part 14 and Inigo Quilez's
// "Atmospheric Fog and Scattering"). Call after surface lighting/emission
// exposure, before tone/alpha finishing. Fog changes RGB, never surface
// opacity. Same path covers runtime unlit.
//
// `scattering` is the directional lights' glow along the view direction
// (the caller sums it; zero when the fog's directional light colour is
// off). As in Bevy, the fog colour is mixed with the exposed colour as it
// is: it is not scaled by the exposure.
vec3 environment_apply_fog(vec3 exposed_rgb, float distance, vec3 scattering) {
    float mode = physical_lighting.environment_fog_info.x;
    if (mode < 0.5) return exposed_rgb;
    float d = max(distance,0.0);
    vec4 fog_color = physical_lighting.environment_fog_color;
    vec4 directional = physical_lighting.environment_fog_directional_light_color;
    if (directional.a > 0.0) fog_color.rgb += scattering*directional.rgb*directional.a;
    if (mode > 3.5) {
        // Atmospheric: separate extinction and inscattering per channel.
        vec3 extinction_factor = 1.0-1.0/exp(d*physical_lighting.environment_fog_extinction.xyz);
        vec3 inscattering_factor = 1.0-1.0/exp(d*physical_lighting.environment_fog_inscattering.xyz);
        return exposed_rgb*(1.0-extinction_factor*fog_color.a)+fog_color.rgb*inscattering_factor*fog_color.a;
    }
    float amount;
    if (mode < 1.5) {
        amount = 1.0-clamp((physical_lighting.environment_fog_info.z-d)/(physical_lighting.environment_fog_info.z-physical_lighting.environment_fog_info.y),0.0,1.0);
    } else {
        float optical_depth = physical_lighting.environment_fog_info.w*d;
        amount = 1.0-1.0/exp(mode < 2.5 ? optical_depth : optical_depth*optical_depth);
    }
    return mix(exposed_rgb,fog_color.rgb,amount*fog_color.a);
}
