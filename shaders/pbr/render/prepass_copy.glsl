// Actual depth copy: a distinct attachment, never an alias of source depth.
@vs prepass_copy_vs
void main() {
    vec2 p = vec2(float((gl_VertexIndex << 1) & 2), float(gl_VertexIndex & 2));
    gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
}
@end
@fs prepass_copy_fs
@image_sample_type depth_texture unfilterable_float
@sampler_type depth_sampler nonfiltering
layout(binding = 0) uniform texture2D depth_texture;
layout(binding = 0) uniform sampler depth_sampler;
void main() {
    // Same backend integer framebuffer coordinates on source and destination.
    gl_FragDepth = texelFetch(sampler2D(depth_texture, depth_sampler), ivec2(gl_FragCoord.xy), 0).r;
}
@end
@program prepass_copy prepass_copy_vs prepass_copy_fs
