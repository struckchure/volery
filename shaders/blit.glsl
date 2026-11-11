// Copies an offscreen image to the swapchain with one fullscreen triangle
// generated from gl_VertexIndex (no vertex buffer). Used after readback
// (T14), as Bevy's screenshot path draws the captured texture.
//
// `bottom_left` is 1 when the backend stores image rows bottom-up (GL) and
// 0 when top-down (Metal, D3D11; sokol's `origin_top_left`), so the image
// appears the same way up everywhere.
@vs blit_vs
layout(binding=0) uniform blit_params {
    float bottom_left;
};

out vec2 uv;

void main() {
    vec2 p = vec2(float((gl_VertexIndex << 1) & 2), float(gl_VertexIndex & 2));
    gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
    uv = vec2(p.x, bottom_left > 0.5 ? p.y : 1.0 - p.y);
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
