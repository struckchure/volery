// Volery port of Bevy's assets/shaders/show_prepass.wesl, used by
// examples/shader/shader_prepass.v: shows the camera's prepass outputs
// (depth, normals or motion vectors) through `pbr::prepass::utils`.
// Single-sampled (the example's camera has MSAA off, as Bevy's).

@vs vs
import pbr::render::mesh_vertex::mesh_vertex;

void main() {
    mesh_vertex();
}
@end

@fs fs
import pbr::render::forward_io::VertexOutput;
import render::globals::Globals;
import pbr::prepass::utils::{prepass_depth, prepass_normal, prepass_motion_vector};

// Bevy's ShowPrepassSettings; sokol uniform blocks take ints, not u32s.
layout(binding = 3) uniform ShowPrepassSettings {
    int show_depth;
    int show_normals;
    int show_motion_vectors;
    int padding;
} settings;

layout(location = 0) out vec4 frag_color;

void main() {
    if (settings.show_depth == 1) {
        float depth = prepass_depth(gl_FragCoord);
        frag_color = vec4(depth, depth, depth, 1.0);
    } else if (settings.show_normals == 1) {
        vec3 normal = prepass_normal(gl_FragCoord);
        frag_color = vec4(normal, 1.0);
    } else if (settings.show_motion_vectors == 1) {
        vec2 motion_vector = prepass_motion_vector(gl_FragCoord);
        frag_color = vec4(motion_vector / globals.delta_time, 0.0, 1.0);
    } else {
        frag_color = vec4(0.0);
    }
}
@end
@program show_prepass vs fs
