// Copies one layer and mip of an environment map array into one layer and
// mip of the view's reflection-probe array, resampling when the sizes
// differ (after bevy_pbr/src/light_probe/copy.wesl, Bevy 0.20.1, which
// copies cubemaps into its rgba16float arrays with a compute shader; sokol
// draws into array layers, so Volery copies with a fullscreen triangle on
// every backend). params: source layer, source mip, destination size.
@vs light_probe_copy_vs
void main() {
    vec2 p = vec2(float((gl_VertexIndex << 1) & 2), float(gl_VertexIndex & 2));
    gl_Position = vec4(p * 2.0 - 1.0, 0.0, 1.0);
}
@end
@fs light_probe_copy_fs
layout(binding = 0) uniform texture2DArray source_map;
layout(binding = 0) uniform sampler source_sampler;
layout(binding = 3) uniform LightProbeCopyParams {
    vec4 params;
} copy_params;
layout(location = 0) out vec4 frag_color;
void main() {
    // Texel rows match memory rows on every backend (gl_FragCoord and the
    // GL y flip agree), so no orientation change.
    vec2 uv = gl_FragCoord.xy / copy_params.params.zw;
    vec3 c = textureLod(sampler2DArray(source_map, source_sampler), vec3(uv, copy_params.params.x), copy_params.params.y).rgb;
    frag_color = vec4(c, 1.0);
}
@end
@program light_probe_copy light_probe_copy_vs light_probe_copy_fs
