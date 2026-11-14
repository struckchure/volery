// Generalized preserved Burley/GGX path: scalar material defaults reduce to the
// constant slice, but colored F0, anisotropy and clearcoat remain exact inputs.
import pbr::render::lighting_functions::{lighting_pow5, lighting_f_ab, lighting_half, lighting_representative_sphere};

vec2 material_coat_brdf(vec3 n, vec3 v, vec3 l, vec3 delta, float radius, float strength, float perceptual_roughness) {
    const float pi = 3.14159265358979323846;
    float pr = clamp(perceptual_roughness,0.089,1.0);
    float rough = pr*pr, brdf_rough = rough, intensity = 1.0;
    if (radius>0.0) {
        vec4 point = lighting_representative_sphere(n,v,delta,radius,rough);
        l = point.xyz;
        intensity = pow(rough/max(point.w,0.0001),2.0);
        brdf_rough = mix(rough,point.w,1.0-pow(1.0-rough,4.0));
    }
    vec3 h = lighting_half(n,v,l);
    float nh = max(dot(n,h),0.0), lh = max(dot(l,h),0.0001), nl = max(dot(n,l),0.0);
    float k = brdf_rough/max(1.0-nh*nh+pow(nh*brdf_rough,2.0),0.000001);
    float Fc = (0.04+0.96*lighting_pow5(1.0-lh))*strength;
    float Frc = intensity*k*k/pi*0.25/(lh*lh)*Fc;
    if (radius>0.0) Frc *= clamp(nl/max(nl+radius*radius/max(dot(delta,delta),0.0001),0.0001),0.0,1.0);
    return vec2(Fc,Frc*nl);
}

vec3 material_direct_brdf(vec3 n, vec3 v, vec3 l, vec3 diffuse, vec3 f0, float rough,
    vec3 delta, float radius, vec3 t, vec3 b, vec3 coat_n,
    float anisotropy, float coat_strength, float coat_roughness) {
    const float pi = 3.14159265358979323846;
    float nl = max(dot(n,l),0.0), nv = max(dot(n,v),0.0001);
    float diffuse_lh = max(dot(l,lighting_half(n,v,l)),0.0);
    vec3 spec_l = l;
    float brdf_rough = rough, spec_intensity = 1.0;
    if (radius>0.0) {
        vec4 point = lighting_representative_sphere(n,v,delta,radius,rough);
        spec_l = point.xyz;
        spec_intensity = pow(rough/max(point.w,0.0001),2.0);
        brdf_rough = mix(rough,point.w,1.0-pow(1.0-rough,4.0));
    }
    float spec_nl = max(dot(n,spec_l),0.0);
    if (spec_nl<=0.0 && nl<=0.0 && coat_strength<=0.0) return vec3(0.0);
    vec3 h = lighting_half(n,v,spec_l);
    float nh = max(dot(n,h),0.0), lh = max(dot(spec_l,h),0.0);
    float a2 = brdf_rough*brdf_rough;
    float k = brdf_rough/max(1.0-nh*nh+(nh*brdf_rough)*(nh*brdf_rough),0.000001);
    float D = k*k/pi;
    float Vis = 0.5/max(spec_nl*sqrt((nv-a2*nv)*nv+a2)+nv*sqrt((spec_nl-a2*spec_nl)*spec_nl+a2),0.000001);
    if (anisotropy>0.0) {
        float ab = brdf_rough*brdf_rough;
        float at = mix(ab,1.0,anisotropy*anisotropy);
        float a = at*ab;
        vec3 f = vec3(ab*dot(t,h),at*dot(b,h),a*nh);
        float w2 = a/max(dot(f,f),0.00000001);
        D = a*w2*w2/pi;
        float gv = spec_nl*length(vec3(at*dot(t,v),ab*dot(b,v),nv));
        float gl = nv*length(vec3(at*dot(t,l),ab*dot(b,l),spec_nl));
        Vis = clamp(0.5/max(gv+gl,0.000001),0.0,1.0);
    }
    float f90 = clamp(dot(f0,vec3(16.5)),0.0,1.0);
    vec3 F = f0+(vec3(f90)-f0)*lighting_pow5(1.0-lh);
    float fd90 = 0.5+2.0*rough*diffuse_lh*diffuse_lh;
    float fd = (1.0+(fd90-1.0)*lighting_pow5(1.0-nl))*(1.0+(fd90-1.0)*lighting_pow5(1.0-nv))/pi;
    vec2 fab = lighting_f_ab(sqrt(rough),nv);
    vec3 compensation = vec3(1.0)+f0*(1.0/(fab.x+fab.y)-1.0);
    float solid_visibility = 1.0;
    if (radius>0.0) {
        float solid_angle = radius*radius/max(dot(delta,delta),0.0001);
        solid_visibility = clamp(spec_nl/max(spec_nl+solid_angle,0.0001),0.0,1.0);
    }
    vec3 diffuse_light = diffuse*fd*nl;
    vec3 specular_light = D*Vis*F*compensation*spec_nl*spec_intensity*solid_visibility;
    if (coat_strength>0.0) {
        vec2 coat = material_coat_brdf(coat_n,v,l,delta,radius,coat_strength,coat_roughness);
        float inv_Fc = 1.0-coat.x;
        return (diffuse_light+specular_light*inv_Fc)*inv_Fc+vec3(coat.y);
    }
    return diffuse_light+specular_light;
}
