// Port of bevy_pbr/src/ssao/utils.wesl (Bevy 0.20.1).

// ssao_multibounce approximates single-bounce ambient occlusion to
// multi-bounce ambient occlusion.
// https://blog.selfshadow.com/publications/s2016-shading-course/activision/s2016_pbs_activision_occlusion.pdf#page=78
vec3 ssao_multibounce(float visibility, vec3 base_color) {
    vec3 a = 2.0404 * base_color - 0.3324;
    vec3 b = -4.7951 * base_color + 0.6417;
    vec3 c = 2.7552 * base_color + 0.6903;
    vec3 x = vec3(visibility);
    return max(x, ((x * a + b) * x + c) * x);
}
