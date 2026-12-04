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
vec3 environment_lighting_full(vec3 n, vec3 v, vec3 base, float m, float pr, vec3 dielectric_f0, vec3 aniso_b, float anisotropy, vec3 coat_n, float coat_strength, float coat_pr, vec3 diffuse_occlusion, float specular_occlusion, bool lightmapped, float diffuse_scale) {
    if (physical_lighting.environment_map_info.z < 0.5) return vec3(0.0);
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
    vec3 radiance = environment_sample(reflection,6.0,pr*physical_lighting.environment_map_info.y);
    // Diffuse authored irradiance already includes / PI.
    vec3 irradiance = environment_sample(env_n,0.0,0.0);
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
        vec3 coat_radiance = environment_sample(reflect(-v,coat_n),6.0,
            clamp(coat_pr,0.089,1.0)*physical_lighting.environment_map_info.y);
        env_diffuse *= 1.0-coat_f;
        env_specular = env_specular*pow(1.0-coat_f,2.0)+coat_radiance*coat_f;
    }
    // Bevy's environment_map_light: diffuse occlusion on the diffuse lobe,
    // specular occlusion on the specular one.
    return (env_diffuse*diffuse_occlusion+env_specular*specular_occlusion)*physical_lighting.environment_map_info.x;
}

// Scalar compatibility path shares the same energy rule; no duplicate formulas.
vec3 environment_lighting(vec3 n, vec3 v, vec3 base, float metallic, float perceptual_roughness, float reflectance) {
    return environment_lighting_full(n,v,base,metallic,perceptual_roughness,
        vec3(0.16*reflectance*reflectance),vec3(0.0),0.0,n,0.0,1.0,vec3(1.0),1.0,false,1.0);
}

// environment_transmitted_light is Bevy's `environment_map_light` with the
// transmitted-environment input of `apply_pbr_lighting`: normal -N,
// reflection T (the refracted exit direction), NdotV 1, F0 1, metallic 0,
// diffuse colour 1 and F_ab (0.1, 0.1). Its split-sum terms then reduce to
// constants: Ess = 0.2, FssEss = 0.2, Fms * Ems = 0.8 and kD = 0, so the
// diffuse part is 0.8 * irradiance(-N) and the specular part
// 0.2 * radiance(T); the caller weights them by its transmissive colours.
void environment_transmitted_light(vec3 n, vec3 t, float pr, out vec3 diffuse, out vec3 specular) {
    diffuse = vec3(0.0);
    specular = vec3(0.0);
    if (physical_lighting.environment_map_info.z < 0.5) return;
    float intensity = physical_lighting.environment_map_info.x;
    diffuse = 0.8*environment_sample(-n,0.0,0.0)*intensity;
    specular = 0.2*environment_sample(t,6.0,pr*physical_lighting.environment_map_info.y)*intensity;
}

float environment_fog_visibility(float distance) {
    float d = max(distance,0.0);
    float mode = physical_lighting.environment_fog_info.x;
    if (mode < 0.5) return 1.0;
    if (mode < 1.5) return clamp((physical_lighting.environment_fog_info.z-d)/(physical_lighting.environment_fog_info.z-physical_lighting.environment_fog_info.y),0.0,1.0);
    float optical_depth = physical_lighting.environment_fog_info.w*d;
    return mode < 2.5 ? exp(-optical_depth) : exp(-optical_depth*optical_depth);
}

// Call after surface lighting/emission exposure, before tone/alpha finishing.
// Fog changes RGB, never surface opacity. Same path covers runtime unlit.
vec3 environment_apply_fog(vec3 exposed_rgb, float distance, float exposure) {
    float amount = (1.0-environment_fog_visibility(distance))*clamp(physical_lighting.environment_fog_color.a,0.0,1.0);
    return mix(exposed_rgb,physical_lighting.environment_fog_color.rgb*exposure,amount);
}
