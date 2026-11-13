// Volery port of Bevy's assets/shaders/custom_phase_item.wesl, used by
// examples/shader_advanced/custom_phase_item.v. It demonstrates how to
// enqueue custom rendering logic in a render phase.

@vs vs
// The GPU-side vertex structure: the world-space position of the vertex
// and its colour.
layout(location = 0) in vec3 position;
layout(location = 1) in vec3 color;

// Information passed from the vertex shader to the fragment shader.
layout(location = 0) out vec3 vertex_color;

void main() {
    // Use an orthographic projection.
    gl_Position = vec4(position.xyz, 1.0);
    vertex_color = color;
}
@end

@fs fs
layout(location = 0) in vec3 vertex_color;

layout(location = 0) out vec4 frag_color;

void main() {
    frag_color = vec4(vertex_color, 1.0);
}
@end

@program custom_phase_item vs fs
