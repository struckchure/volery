// Scissored output-stage clear. Unlike an attachment clear, this preserves
// other cameras' viewports. Input is linear; only non-sRGB outputs encode here.
@vs clear_vs
void main() {
    // Same canonical fullscreen triangle, without a UV interpolation contract:
    // a constant clear has no fragment input and shdc requires exact linkage.
    uint vertex_index = uint(gl_VertexIndex);
    vec2 uv = vec2(float(vertex_index >> 1u), float(vertex_index & 1u)) * 2.0;
    gl_Position = vec4(uv * vec2(2.0, -2.0) + vec2(-1.0, 1.0), 0.0, 1.0);
}
@end

@fs clear_fs
@if(OUTPUT_SRGB) import render::color_operations::linear_to_srgb;
layout(binding = 0) uniform ClearColor {
    vec4 clear_color;
};
layout(location = 0) out vec4 frag_color;
void main() {
    frag_color = clear_color;
    @if(OUTPUT_SRGB)
    frag_color.rgb = linear_to_srgb(frag_color.rgb);
}
@end
@program clear clear_vs clear_fs
