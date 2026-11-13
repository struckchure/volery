// Volery port of Bevy's assets/shaders/animate_shader.wesl, used by
// examples/shader/animate_shader.v. The time since startup is in the
// globals binding, part of the mesh_view_bindings import (uniform block
// slot 1).

@vs vs
import pbr::render::mesh_vertex::mesh_vertex;

void main() {
    mesh_vertex();
}
@end

@fs fs
import pbr::render::{
    mesh_view_bindings::globals,
    forward_io::VertexOutput,
};

layout(location = 0) out vec4 frag_color;

vec3 oklab_to_linear_srgb(vec3 c) {
    float L = c.x;
    float a = c.y;
    float b = c.z;

    float l_ = L + 0.3963377774 * a + 0.2158037573 * b;
    float m_ = L - 0.1055613458 * a - 0.0638541728 * b;
    float s_ = L - 0.0894841775 * a - 1.2914855480 * b;

    float l = l_ * l_ * l_;
    float m = m_ * m_ * m_;
    float s = s_ * s_ * s_;

    return vec3(
        4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
        -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
        -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s);
}

void main() {
    float speed = 2.0;
    // The globals binding contains various global values like time
    // which is the time since startup in seconds
    float t_1 = sin(globals.time * speed) * 0.5 + 0.5;
    float t_2 = cos(globals.time * speed);

    float distance_to_center = distance(mesh.uv, vec2(0.5)) * 1.4;

    // blending is done in a perceptual color space: https://bottosson.github.io/posts/oklab/
    vec3 red = vec3(0.627955, 0.224863, 0.125846);
    vec3 green = vec3(0.86644, -0.233887, 0.179498);
    vec3 blue = vec3(0.701674, 0.274566, -0.169156);
    vec3 white = vec3(1.0, 0.0, 0.0);
    vec3 mixed = mix(mix(red, blue, t_1), mix(green, white, t_2), distance_to_center);

    frag_color = vec4(oklab_to_linear_srgb(mixed), 1.0);
}
@end

@program animate_shader vs fs
