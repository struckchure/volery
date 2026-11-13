// Port of bevy_core_pipeline/src/fullscreen_vertex_shader.wesl (Bevy
// 0.20.1). WGSL passes `FullscreenVertexOutput` between stages; in GLSL it
// is an interface block, `fullscreen_out` in the vertex stage and
// `fullscreen` in the fragment stage. A program's `@vs` calls
// `fullscreen_vertex_shader()` from its `main`.
//
// Drawn with 3 vertices, this covers the target with one triangle; uv is
// (0, 0) at the top left and (1, 1) at the bottom right.

@if(VOLERY_VERTEX)
layout(location = 0) out FullscreenVertexOutput {
    vec2 uv;
} fullscreen_out;

@if(VOLERY_FRAGMENT)
layout(location = 0) in FullscreenVertexOutput {
    vec2 uv;
} fullscreen;

@if(VOLERY_VERTEX)
void fullscreen_vertex_shader() {
    uint vertex_index = uint(gl_VertexIndex);
    vec2 uv = vec2(float(vertex_index >> 1u), float(vertex_index & 1u)) * 2.0;
    gl_Position = vec4(uv * vec2(2.0, -2.0) + vec2(-1.0, 1.0), 0.0, 1.0);
    fullscreen_out.uv = uv;
}
