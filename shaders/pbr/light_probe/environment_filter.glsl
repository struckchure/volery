// Helpers of bevy_pbr/src/light_probe/environment_filter.wesl (Bevy 0.20.1)
// and the bevy_pbr `utils` / `pbr_lighting` functions it uses, for the
// generated-environment-map compute programs (T11u): cube directions and
// addresses (the same face layout as `environment::cube`), Hammersley
// points, the PCG random numbers, cosine-hemisphere and bounded-VNDF GGX
// sampling, Smith G and the VNDF pdf.
import render::maths::{PI, orthonormalize};
import environment::cube::environment_cube_address;

// sample_cube_dir is Bevy's: the direction of face `face` at `uv`.
vec3 sample_cube_dir(vec2 uv, int face) {
    vec2 uvc = 2.0*uv-1.0;
    vec3 dir;
    if (face==0) dir = vec3(1.0,-uvc.y,-uvc.x);
    else if (face==1) dir = vec3(-1.0,-uvc.y,uvc.x);
    else if (face==2) dir = vec3(uvc.x,1.0,uvc.y);
    else if (face==3) dir = vec3(uvc.x,-1.0,-uvc.y);
    else if (face==4) dir = vec3(uvc.x,-uvc.y,1.0);
    else dir = vec3(-uvc.x,-uvc.y,-1.0);
    return normalize(dir);
}

// hammersley_2d is Bevy's low-discrepancy point i of n.
vec2 hammersley_2d(uint i, uint n) {
    return vec2(float(i)/float(n),float(bitfieldReverse(i))*2.3283064365386963e-10);
}

// rand_f is Bevy's PCG hash step: a float in [0, 1].
float rand_f(inout uint state) {
    state = state*747796405u+2891336453u;
    uint word = ((state >> ((state >> 28u)+4u)) ^ state)*277803737u;
    return float((word >> 22u) ^ word)*uintBitsToFloat(0x2f800004u);
}

// sample_cosine_hemisphere is Bevy's (Ray Tracing Gems, ch. 16).
vec3 sample_cosine_hemisphere(vec3 normal, inout uint rng) {
    float cos_theta = 1.0-2.0*rand_f(rng);
    float phi = 2.0*PI*rand_f(rng);
    float sin_theta = sqrt(max(1.0-cos_theta*cos_theta,0.0));
    vec3 direction = normal+vec3(sin_theta*cos(phi),sin_theta*sin(phi),cos_theta);
    float len_sq = dot(direction,direction);
    if (len_sq<1e-8) return normal;
    return direction*inversesqrt(len_sq);
}

float filter_d_ggx(float roughness, float NdotH) {
    float one_minus = 1.0-NdotH*NdotH;
    float a = NdotH*roughness;
    float k = roughness/(one_minus+a*a);
    return k*k*(1.0/PI);
}

// filter_g_smith is Bevy's `G_Smith`.
float filter_g_smith(float NdotV, float NdotL, float roughness) {
    float k = roughness/2.0;
    return (NdotL/(NdotL*(1.0-k)+k))*(NdotV/(NdotV*(1.0-k)+k));
}

// ggx_vndf_pdf is Bevy's bounded-VNDF pdf.
float ggx_vndf_pdf(vec3 i, float NdotH, float roughness) {
    float ndf = filter_d_ggx(roughness,NdotH);
    vec2 ai = roughness*i.xy;
    float len2 = dot(ai,ai);
    float t = sqrt(len2+i.z*i.z);
    if (i.z>=0.0) {
        float a = roughness;
        float s = 1.0+length(i.xy);
        float a2 = a*a, s2 = s*s;
        float k = (1.0-a2)*s2/(s2+a2*i.z*i.z);
        return ndf/(2.0*(k*i.z+t));
    }
    return ndf*(t-i.z)/(2.0*len2);
}

// sample_visible_ggx is Bevy's bounded VNDF sampling (Listing 1 of
// "Bounded VNDF Sampling for Smith-GGX Reflections").
vec3 sample_visible_ggx(vec2 xi, float roughness, vec3 normal, vec3 view) {
    vec3 n = normal;
    float alpha = roughness;
    float wi_n = dot(view,n);
    vec3 wi_z = -n*wi_n;
    vec3 wi_xy = view+wi_z;
    vec3 wi_std = -normalize(alpha*wi_xy+wi_z);
    float wi_std_z = dot(wi_std,n);
    float s = 1.0+length(wi_xy);
    float a = clamp(alpha,0.0,1.0);
    float a2 = a*a, s2 = s*s;
    float k = (1.0-a2)*s2/(s2+a2*wi_n*wi_n);
    float b = wi_n>0.0 ? k*wi_std_z : wi_std_z;
    float z = 1.0-xi.y*(1.0+b);
    float sin_theta = sqrt(max(0.0,1.0-z*z));
    float phi = 2.0*PI*xi.x-PI;
    vec3 c_std = vec3(sin_theta*cos(phi),sin_theta*sin(phi),z);
    vec3 c = orthonormalize(n)*c_std;
    vec3 wm_std = c+wi_std;
    vec3 wm_std_z = n*dot(n,wm_std);
    vec3 wm_std_xy = wm_std_z-wm_std;
    vec3 H = normalize(alpha*wm_std_xy+wm_std_z);
    return reflect(-view,H);
}

// filter_address is the array address of `dir` (face layers 0-5).
vec3 filter_address(vec3 dir) {
    return environment_cube_address(dir);
}
