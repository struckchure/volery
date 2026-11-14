// Raw-value numeric diagnostic, not a color-managed camera output.
@vs prepass_debug_vs
void main() {
    vec2 p = vec2(float((gl_VertexIndex << 1) & 2), float(gl_VertexIndex & 2));
    gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
}
@end
@fs prepass_debug_fs
@image_sample_type debug_texture unfilterable_float
@sampler_type debug_sampler nonfiltering
layout(binding = 0) uniform texture2D debug_texture;
layout(binding = 0) uniform sampler debug_sampler;
layout(binding = 3) uniform PrepassDebug {
    vec4 options; // x normal diagnostic
} debug;
layout(location = 0) out vec4 frag_color;
void main() {
    vec4 sampled = texelFetch(sampler2D(debug_texture, debug_sampler), ivec2(gl_FragCoord.xy), 0);
    vec3 color = vec3(sampled.r);
    if (debug.options.x > 0.5) color = sampled.a > 0.5 ? sampled.xyz * 0.5 + 0.5 : vec3(0.0);
    frag_color = vec4(color, 1.0);
}
@end
@program prepass_debug prepass_debug_vs prepass_debug_fs
