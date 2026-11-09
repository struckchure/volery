// Vertex-coloured triangles: the T13 triangle and the four-quadrant
// readback pattern (T14). Positions are clip-space; no uniforms.
@vs triangle_vs
in vec2 position;
in vec4 color0;

out vec4 color;

void main() {
    gl_Position = vec4(position, 0.0, 1.0);
    color = color0;
}
@end

@fs triangle_fs
in vec4 color;
out vec4 frag_color;

void main() {
    frag_color = color;
}
@end

@program triangle triangle_vs triangle_fs
