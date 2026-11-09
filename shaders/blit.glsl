// Copies an offscreen image to the swapchain with one fullscreen triangle
// generated from gl_VertexIndex (no vertex buffer). Used after readback
// (T14), as Bevy's screenshot path draws the captured texture.
@vs blit_vs
out vec2 uv;

void main() {
    vec2 p = vec2(float((gl_VertexIndex << 1) & 2), float(gl_VertexIndex & 2));
    gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
    uv = vec2(p.x, 1.0 - p.y);
}
@end

@fs blit_fs
layout(binding=0) uniform texture2D tex;
layout(binding=0) uniform sampler smp;

in vec2 uv;
out vec4 frag_color;

void main() {
    frag_color = texture(sampler2D(tex, smp), uv);
}
@end

@program blit blit_vs blit_fs
