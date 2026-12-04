// Port of the rect-light part of bevy_pbr/src/render/pbr_lighting.wesl
// (Bevy 0.20.1): `ltc_integrate_edge`, `ltc_integrate_quad` and
// `rect_light`, linearly transformed cosines (Heitz et al. 2016) over
// Bevy's LTC tables. The tables (`area_light_luts`, a two-layer array) are
// in view 8 and share the environment's linear-clamp sampler 2 (spec §3.3).
// Rect lights are records of kind 3 in the physical light texture: position,
// right axis, 1/range², luminance, up axis, width and height.
import pbr::render::environment::environment_sample;

@if(AREA_LIGHT_LUTS)
layout(binding = 8) uniform texture2DArray area_light_luts;

@if(AREA_LIGHT_LUTS)
float ltc_integrate_edge(vec3 v1, vec3 v2) {
    float x = dot(v1,v2);
    float y = abs(x);
    float a = 0.8543985+(0.4965155+0.0145206*y)*y;
    float b = 3.4175940+(4.1616724+y)*y;
    float v = a/b;
    float theta_sintheta = x>0.0 ? v : 0.5*inversesqrt(max(1.0-x*x,1e-7))-v;
    return cross(v1,v2).z*theta_sintheta;
}

@if(AREA_LIGHT_LUTS)
float ltc_integrate_quad(vec3 N, vec3 V, vec3 P, mat3 Minv, vec3 points[4]) {
    vec3 T1 = normalize(V-N*dot(V,N));
    vec3 T2 = -cross(N,T1);
    mat3 Minv_local = Minv*transpose(mat3(T1,T2,N));
    vec3 L[4];
    for (int i=0;i<4;i++) L[i] = Minv_local*(points[i]-P);
    // Clip against the z >= 0 hemisphere (at most five vertices).
    vec3 clipped[5];
    int n_clipped = 0;
    for (int i=0;i<4;i++) {
        vec3 a = L[i];
        vec3 b = L[(i+1)%4];
        if (a.z>=0.0) {
            clipped[n_clipped] = a;
            n_clipped++;
        }
        if ((a.z>=0.0)!=(b.z>=0.0)) {
            clipped[n_clipped] = mix(a,b,a.z/(a.z-b.z));
            n_clipped++;
        }
    }
    if (n_clipped==0) return 0.0;
    for (int i=0;i<n_clipped;i++) clipped[i] = normalize(clipped[i]);
    float sum = 0.0;
    for (int i=0;i<n_clipped;i++) sum += ltc_integrate_edge(clipped[i],clipped[(i+1)%n_clipped]);
    return sum;
}

// rect_light returns the unexposed radiance of the rect light whose record
// texels are p, d, r, s (Bevy's `rect_light`, with its clearcoat layer).
@if(AREA_LIGHT_LUTS)
vec3 rect_light(vec4 p, vec4 d, vec4 r, vec4 s, vec3 P, vec3 N, vec3 V, vec3 diffuse_color,
        vec3 F0, float perceptual_roughness, vec3 clearcoat_N, float clearcoat_strength,
        float clearcoat_perceptual_roughness) {
    vec3 position = p.xyz, right = d.xyz, up = vec3(r.w,s.xy);
    float width = s.z, height = s.w;
    vec3 light_to_frag = position-P;
    float distance_square = dot(light_to_frag,light_to_frag);
    float factor = distance_square*d.w;
    float smooth_factor = clamp(1.0-factor*factor,0.0,1.0);
    float range_falloff = smooth_factor*smooth_factor;

    vec3 light_normal = cross(up,right);
    vec3 hw = right*width*0.5;
    vec3 hh = up*height*0.5;
    vec3 corners[4];
    corners[0] = position+hw-hh;
    corners[1] = position-hw-hh;
    corners[2] = position-hw+hh;
    corners[3] = position+hw+hh;
    // Backface test
    if (dot(light_normal,P-corners[0])<=0.0) return vec3(0.0);

    const float LUT_SCALE = 63.0/64.0;
    const float LUT_BIAS = 0.5/64.0;
    float NdotV = max(dot(N,V),0.0001);
    vec2 uv = vec2(perceptual_roughness,sqrt(1.0-NdotV))*LUT_SCALE+LUT_BIAS;
    vec4 t1 = textureLod(sampler2DArray(area_light_luts,environment_sampler),vec3(uv,0.0),0.0);
    vec4 t2 = textureLod(sampler2DArray(area_light_luts,environment_sampler),vec3(uv,1.0),0.0);
    // The GGX inverse-LTC matrix.
    mat3 Minv = mat3(vec3(t1.x,0.0,t1.y),vec3(0.0,1.0,0.0),vec3(t1.z,0.0,t1.w));
    float spec = ltc_integrate_quad(N,V,P,Minv,corners);
    // Lambertian diffuse; Burley would need a second table.
    float diff = ltc_integrate_quad(N,V,P,mat3(1.0),corners);
    // t2.x is the BSDF magnitude, t2.y the Fresnel term.
    vec3 spec_weight = F0*t2.x+(1.0-F0)*t2.y;
    if (clearcoat_strength>0.0) {
        float clearcoat_NdotV = max(dot(clearcoat_N,V),0.0001);
        vec2 cc_uv = vec2(clearcoat_perceptual_roughness,sqrt(1.0-clearcoat_NdotV))*LUT_SCALE+LUT_BIAS;
        vec4 tc1 = textureLod(sampler2DArray(area_light_luts,environment_sampler),vec3(cc_uv,0.0),0.0);
        vec4 tc2 = textureLod(sampler2DArray(area_light_luts,environment_sampler),vec3(cc_uv,1.0),0.0);
        mat3 Minv_cc = mat3(vec3(tc1.x,0.0,tc1.y),vec3(0.0,1.0,0.0),vec3(tc1.z,0.0,tc1.w));
        float spec_cc = ltc_integrate_quad(clearcoat_N,V,P,Minv_cc,corners);
        // Clearcoat has F0 = 0.04.
        float spec_weight_cc = 0.04*tc2.x+(1.0-0.04)*tc2.y;
        float Fc = clearcoat_strength*spec_weight_cc;
        float inv_Fc = 1.0-Fc;
        return ((spec_weight*spec*inv_Fc+diffuse_color*diff)*inv_Fc
            +spec_weight_cc*spec_cc*clearcoat_strength)*r.rgb*range_falloff;
    }
    return (spec_weight*spec+diffuse_color*diff)*r.rgb*range_falloff;
}
