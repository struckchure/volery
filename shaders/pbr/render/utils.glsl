// Port of the parts of bevy_pbr/src/render/utils.wesl (Bevy 0.20.1) that
// Volery's shaders use.

// interleaved_gradient_noise is Jorge Jimenez's interleaved gradient noise,
// offset per frame (Bevy's): a cheap per-pixel jitter in [0, 1).
float interleaved_gradient_noise(vec2 pixel_coordinates, uint frame) {
    vec2 xy = pixel_coordinates + 5.588238 * float(frame % 64u);
    return fract(52.9829189 * fract(0.06711056 * xy.x + 0.00583715 * xy.y));
}

// Bevy's `porter_duff_over`: fg composited over bg (the "over" operator).
vec4 porter_duff_over(vec4 bg, vec4 fg) {
    return vec4(mix(bg.rgb * bg.a, fg.rgb, fg.a), bg.a + fg.a * (1.0 - bg.a));
}

// rand_f is Bevy's PCG hash step: advances `state` and returns a float in
// [0, 1].
float rand_f(inout uint state) {
    state = state * 747796405u + 2891336453u;
    uint word = ((state >> ((state >> 28u) + 4u)) ^ state) * 277803737u;
    return float((word >> 22u) ^ word) * uintBitsToFloat(0x2f800004u);
}
